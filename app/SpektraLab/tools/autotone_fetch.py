#!/usr/bin/env python3
"""autotone_fetch.py -- the photographs AutoTone is trained on (tools/autotone_train.py), 96 x 96, as one array.

    v/bin/python tools/autotone_fetch.py imgs.npy

From Spawning/PD3M (Hugging Face): rows its own label calls CC0, from Wikimedia Commons and iNaturalist, whose caption
does not name a painting, a drawing, a document or a black-and-white picture; eight shards, 1,900 of the first and 350 of
the second each. Grey, near black and near white pictures are dropped. `imgs.json` beside the array names every picture's
address. The label is PD3M's; it was not checked again at the source. Some 20 GB pass through; nothing but the array is kept.
"""
import concurrent.futures as cf
import io
import json
import random
import re
import sys

import numpy as np
import pyarrow.parquet as pq
import requests
from PIL import Image

LIST = "https://datasets-server.huggingface.co/parquet?dataset=Spawning/PD3M"
NOT = re.compile(r"black and white|black-and-white|monochrome|sepia|painting|drawing|\bmap\b|illustration|poster|engraving|document|\btext\b|logo"
                 r"|coin|sketch|print|stamp|diagram|old photo|vintage|framed|statue on a white|white background|black background|microscop"
                 r"|cartoon|book|page", re.I)


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    web = requests.Session()
    web.mount("https://", requests.adapters.HTTPAdapter(pool_maxsize=64))
    shards = [f["url"] for f in web.get(LIST, timeout=60).json()["parquet_files"]]
    rows = []
    for k in (1, 5, 9, 13, 17, 21, 25, 29):
        table = pq.read_table(io.BytesIO(web.get(shards[k], timeout=300).content), columns=["id", "url", "caption", "license", "source"]).to_pylist()
        ok = [r for r in table if (r["license"] or "").endswith("zero/1.0/") and r["caption"] and not NOT.search(r["caption"])]
        random.seed(k)
        for source, most in (("Wikimedia Commons", 1900), ("iNaturalist", 350)):
            some = [r for r in ok if r["source"] == source]
            rows += random.sample(some, min(most, len(some)))

    def get(r):
        try:
            im = Image.open(io.BytesIO(web.get(r["url"], timeout=20).content))
            im.draft("RGB", (200, 200))
            a = np.asarray(im.convert("RGB").resize((96, 96), Image.BOX))
        except Exception:
            return None
        f = a.astype(np.float32)
        plain = (f.max(2) - f.min(2)).mean() < 8 or not 20 <= f.mean() <= 235
        return None if plain else (r, a)

    with cf.ThreadPoolExecutor(64) as pool:
        got = [x for x in pool.map(get, rows) if x]
    np.save(sys.argv[1], np.stack([a for _, a in got]))
    json.dump([{k: r[k] for k in ("id", "url", "source")} for r, _ in got], open("imgs.json", "w"))
    print(len(got), "of", len(rows))
    return 0


if __name__ == "__main__":
    sys.exit(main())
