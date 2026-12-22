#!/usr/bin/env python3
"""sface_to_coreml.py -- Resources/SFace.mlpackage from OpenCV Zoo's SFace (Yaoyao Zhong, Apache-2.0).

    python3 -m venv v && v/bin/pip install torch==2.7.1 torchvision==0.22.1 coremltools==9.0 onnx2torch==1.5.15 onnxruntime
    v/bin/python tools/sface_to_coreml.py face_recognition_sface_2021dec.onnx SFace.mlpackage

The model: https://github.com/opencv/opencv_zoo/tree/main/models/face_recognition_sface, its file's SHA-256 below.
What is added: the output is divided by its length, so two faces' cosine is their dot product. What is asked of the
input: **RGB**. OpenCV reads BGR and swaps; measured 2026-12-22 against `cv2.FaceRecognizerSF` on one aligned face,
RGB gives its vector (cosine 1.0000) and BGR does not (0.932).

PyTorch is held to ONNX here (cosine 1.0 on four inputs, 4e-7 at most between values). The Core ML package's own
arithmetic can only be run on a Mac: `tools/cull_model_check.swift`.
"""
import hashlib
import sys

import coremltools as ct
import numpy as np
import onnx
import onnx2torch
import onnxruntime as ort
import torch

SHA256 = "0ba9fbfa01b5270c96627c4ef784da859931e02f04419c829e83484087c34e79"


class Unit(torch.nn.Module):
    def __init__(self, net):
        super().__init__()
        self.net = net

    def forward(self, face):
        f = self.net(face)
        return f / torch.clamp(torch.linalg.vector_norm(f, dim=1, keepdim=True), min=1e-6)


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__)
        return 2
    source, target = sys.argv[1:]
    found = hashlib.sha256(open(source, "rb").read()).hexdigest()
    if found != SHA256:
        print(f"not the file this was written for: {found}")
        return 1
    session = ort.InferenceSession(source)
    net = Unit(onnx2torch.convert(onnx.load(source)).eval()).eval()
    x = np.random.default_rng(1).uniform(0, 255, (4, 3, 112, 112)).astype(np.float32)
    for one in x:
        a = session.run(None, {session.get_inputs()[0].name: one[None]})[0][0]
        a = a / np.linalg.norm(a)
        b = net(torch.from_numpy(one[None])).detach().numpy()[0]
        if a @ b < 0.9999:
            print(f"PyTorch does not agree with ONNX: cosine {a @ b}")
            return 1
    made = ct.convert(
        torch.jit.trace(net, torch.from_numpy(x[:1])),
        inputs=[ct.ImageType(name="face", shape=(1, 3, 112, 112), color_layout=ct.colorlayout.RGB, scale=1.0)],
        outputs=[ct.TensorType(name="embedding")],
        minimum_deployment_target=ct.target.macOS14, compute_precision=ct.precision.FLOAT16)
    made.author = "Yaoyao Zhong (SFace), OpenCV Zoo"
    made.license = "Apache-2.0"
    made.short_description = ("SFace face embedding: 112x112 aligned RGB face, 128 floats, L2 normalised. "
                              "Converted from face_recognition_sface_2021dec.onnx.")
    made.save(target)
    return 0


if __name__ == "__main__":
    sys.exit(main())
