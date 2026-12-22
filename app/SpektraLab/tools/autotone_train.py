#!/usr/bin/env python3
"""autotone_train.py -- train Resources/AutoTone.mlpackage, the model behind Auto's exposure and white balance.

    python3 -m venv v && v/bin/pip install torch==2.7.0 coremltools==9.0 numpy pillow requests pyarrow
    v/bin/python tools/autotone_fetch.py imgs.npy            # CC0 photographs, 96 x 96, from Spawning/PD3M
    v/bin/python tools/autotone_train.py imgs.npy AutoTone.mlpackage

**What it learns.** Nobody labels anything. A published photograph is taken as rendered the way its photographer wanted
it; the script spoils a copy (exposure, a colour cast, the contrast a camera's tone curve added) and the net is asked how it
was spoiled. So it answers "how far is this from how photographs are usually published", not "what is physically neutral":
a sunset keeps its warmth as far as published sunsets do.

**Its answer** is six numbers: the correction in stops for exposure, for red against green and for blue against green,
and for each the log of its variance, which is how sure it is. `AutoRules` damps each correction by that.

**Its input** is the scene in linear light, clipped at 1 and encoded with sRGB's curve, 64 x 64, RGB, squashed to a square
(where a thing lies hardly matters; how much of the picture it is does).

**The photographs** are CC0 by PD3M's own label (Wikimedia Commons and iNaturalist). None is in this repository and none
can be read back out of 0.1 M weights. The weights are this repository's own work, under its licence.
"""
import argparse
import json
import math
import time

import numpy as np
import torch
import torch.nn as nn
import torch.nn.functional as F

SIDE = 64
torch.manual_seed(7)
np.random.seed(7)


def lin(v):
    return torch.where(v <= 0.04045, v / 12.92, ((v + 0.055) / 1.055) ** 2.4)


def enc(v):
    v = v.clamp(0, 1)
    return torch.where(v <= 0.0031308, v * 12.92, 1.055 * v.clamp(min=1e-8) ** (1 / 2.4) - 0.055)


def spoil(x, g, crop=True):
    """x: uint8 N,3,96,96. The spoiled 0...1 encoded input and the correction (ev, red, blue) in stops that undoes it."""
    n = x.shape[0]
    x = x.float() / 255
    if crop:
        if torch.rand(1, generator=g) < 0.5:
            x = x.flip(3)
        s = int(torch.randint(72, 97, (1,), generator=g))
        a, b = (int(torch.randint(0, 97 - s, (1,), generator=g)) for _ in range(2))
        x = x[:, :, a:a + s, b:b + s]
    x = F.interpolate(x, (SIDE, SIDE), mode="area")
    y = lin(x)

    def normal(s):
        return torch.randn(n, generator=g) * s
    # The camera's tone curve taken back out: a contrast about mid grey between a RAW's flat one and the file's own.
    gamma = 0.6 + 0.45 * torch.rand(n, generator=g)
    y = 0.18 * (y.clamp(min=1e-5) / 0.18) ** gamma[:, None, None, None]
    ev = normal(1.2).clamp(-3.5, 3.5)
    warm, tint = normal(0.45).clamp(-1.4, 1.4), normal(0.15).clamp(-0.5, 0.5)   # along the daylight curve, and across it
    red, blue = warm + tint, -warm + tint
    # Exposure is held apart from the cast: the gains keep the luminance of a grey.
    gains = torch.stack([2 ** red, torch.ones(n), 2 ** blue], 1)
    gains = gains / (gains * torch.tensor([0.2126, 0.7152, 0.0722])).sum(1, keepdim=True)
    y = y * (gains * (2 ** ev)[:, None])[:, :, None, None]
    y = y + torch.randn(y.shape, generator=g) * (0.002 + 0.01 * y.clamp(min=0).sqrt()) * torch.rand(n, generator=g)[:, None, None, None]
    out = (enc(y) * 255).round() / 255
    return out, torch.stack([-ev, -red, -blue], 1)


class AutoTone(nn.Module):
    def __init__(self, w=(24, 40, 64, 96)):
        super().__init__()
        layers, c = [], 3
        for k in w:
            layers += [nn.Conv2d(c, k, 3, 2, 1, bias=False), nn.BatchNorm2d(k), nn.ReLU(),
                       nn.Conv2d(k, k, 3, 1, 1, groups=k, bias=False), nn.BatchNorm2d(k), nn.Conv2d(k, k, 1), nn.ReLU()]
            c = k
        self.f = nn.Sequential(*layers)
        self.h = nn.Sequential(nn.Linear(2 * c, 96), nn.ReLU(), nn.Dropout(0.1), nn.Linear(96, 6))

    def forward(self, image):
        z = self.f(image * 2 - 1)
        return self.h(torch.cat([z.mean((2, 3)), z.amax((2, 3))], 1))


def nll(o, t):
    m, s = o[:, :3], o[:, 3:].clamp(-7, 4)
    return (((m - t) ** 2) * torch.exp(-s) + s).mean()


def angle(red, blue):
    """The angular error left, in degrees, by a cast of (red, blue) stops: the colour-constancy papers' measure."""
    v = torch.stack([2 ** red, torch.ones_like(red), 2 ** blue], 1)
    return torch.rad2deg(torch.acos((v.sum(1) / (v.norm(dim=1) * math.sqrt(3))).clamp(-1, 1)))


def classical(x):
    """The corrections of grey world, shades of grey (p = 6), and a log-mean meter on 18 %."""
    y = lin(x)
    grey = y.mean((2, 3))
    shades = (y ** 6).mean((2, 3)) ** (1 / 6)
    lum = (y * torch.tensor([0.2126, 0.7152, 0.0722])[None, :, None, None]).sum(1).clamp(min=1e-4)
    ev = math.log2(0.18) - torch.log2(lum).mean((1, 2))

    def cast(v):
        return torch.log2(v[:, 1] / v[:, 0]), torch.log2(v[:, 1] / v[:, 2])
    return cast(grey), cast(shades), ev


def report(net, held):
    g = torch.Generator().manual_seed(99)
    net.eval()
    x, t = spoil(held, g, crop=False)
    with torch.no_grad():
        o = net(x)
    gw, sg, meter = classical(x)
    r = {}

    def row(name, e):
        r[name] = {"mean": round(float(e.mean()), 3), "median": round(float(e.median()), 3), "p90": round(float(e.quantile(0.9)), 3)}
    row("cast left, uncorrected (deg)", angle(-t[:, 1], -t[:, 2]))
    row("cast left, grey world (deg)", angle(gw[0] - t[:, 1], gw[1] - t[:, 2]))
    row("cast left, shades of grey (deg)", angle(sg[0] - t[:, 1], sg[1] - t[:, 2]))
    left = angle(o[:, 1] - t[:, 1], o[:, 2] - t[:, 2])
    row("cast left, AutoTone (deg)", left)
    row("exposure off, uncorrected (EV)", t[:, 0].abs())
    row("exposure off, log-mean meter (EV)", (meter - t[:, 0]).abs())
    row("exposure off, AutoTone (EV)", (o[:, 0] - t[:, 0]).abs())
    s = o[:, 4:].mean(1)
    sure = s < s.median()
    row("cast left, AutoTone, the surer half (deg)", left[sure])
    row("cast left, AutoTone, the other half (deg)", left[~sure])
    # Does a picture that needs nothing get left alone?
    clean = F.interpolate(held.float() / 255, (SIDE, SIDE), mode="area")
    with torch.no_grad():
        c = net(clean)
    row("asked of an unspoiled photograph (EV)", c[:, 0].abs())
    row("asked of an unspoiled photograph (deg)", angle(c[:, 1], c[:, 2]))
    z = ((o[:, :3] - t) / torch.exp(o[:, 3:] / 2))
    r["spread of error over the spread it claims (1 is honest)"] = [round(float(v), 2) for v in z.std(0)]
    return r


def convert(net, target):
    import coremltools as ct
    net.eval()
    m = ct.convert(torch.jit.trace(net, torch.zeros(1, 3, SIDE, SIDE)),
                   inputs=[ct.ImageType(name="scene", shape=(1, 3, SIDE, SIDE), color_layout=ct.colorlayout.RGB, scale=1 / 255)],
                   outputs=[ct.TensorType(name="correction")],
                   minimum_deployment_target=ct.target.macOS14, compute_precision=ct.precision.FLOAT16)
    m.author = "SpektraLab / Silverbath contributors"
    m.license = "GPL-3.0-or-later. Trained on CC0 photographs (Spawning/PD3M)."
    m.short_description = ("The correction a photograph wants, in stops: exposure, red against green, blue against green, "
                           "then the log variance of each. Input: the scene in linear light, sRGB encoded, 64 x 64.")
    m.save(target)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("images")
    p.add_argument("target")
    p.add_argument("--epochs", type=int, default=40)
    a = p.parse_args()
    data = torch.from_numpy(np.load(a.images)).permute(0, 3, 1, 2)
    data = data[torch.from_numpy(np.random.permutation(len(data)))]
    held, data = data[:1500], data[1500:]
    net = AutoTone()
    print("weights", sum(v.numel() for v in net.parameters()), "photographs", len(data), "held out", len(held), flush=True)
    g = torch.Generator().manual_seed(1)
    batch = 128
    steps = a.epochs * (len(data) // batch)
    opt = torch.optim.AdamW(net.parameters(), 3e-3, weight_decay=0.02)
    plan = torch.optim.lr_scheduler.OneCycleLR(opt, 6e-3, total_steps=steps)
    began = time.time()
    for e in range(a.epochs):
        net.train()
        order = torch.randperm(len(data), generator=g)
        total = 0.0
        for i in range(len(data) // batch):
            x, t = spoil(data[order[i * batch:(i + 1) * batch]], g)
            loss = nll(net(x), t)
            opt.zero_grad()
            loss.backward()
            opt.step()
            plan.step()
            total += float(loss.detach())
        if e % 5 == 4:
            print(e + 1, round(total / (len(data) // batch), 3), f"{time.time() - began:.0f} s", flush=True)
    r = report(net, held)
    print(json.dumps(r, indent=1))
    torch.save(net.state_dict(), "autotone.pt")
    # The picture `tools/auto_analyzer_selftest.swift` draws, so that the Core ML package is held to these numbers on a Mac.
    y, x = np.mgrid[0:SIDE, 0:SIDE]
    pic = np.stack([(x * 3 + y) % 256, (x + y * 2) % 256, (x * y // 16) % 256]).astype(np.float32) / 255
    with torch.no_grad():
        print("reference", [round(float(v), 4) for v in net(torch.from_numpy(pic[None]))[0]])
    convert(net, a.target)


if __name__ == "__main__":
    main()
