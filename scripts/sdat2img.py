#!/usr/bin/env python3
"""sdat2img for LineageOS block OTA (transfer list v4) + brotli new.dat.

Usage:
    python3 sdat2img.py --zip rom.zip --out outdir [--name system]
"""
import argparse
import os
import sys
import time

import brotli


def parse_transfer(path_lines):
    ver, total = int(path_lines[0]), int(path_lines[1])
    ranges = []
    for line in path_lines[4:]:
        p = line.split()
        if not p:
            continue
        cmd = p[0]
        nums = list(map(int, p[1].split(",")))
        cnt, vals = nums[0], nums[1:1 + nums[0]]
        pairs = [(vals[i], vals[i + 1]) for i in range(0, len(vals), 2)]
        if cmd == "new":
            ranges.extend(pairs)
    return ver, total, ranges


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--zip", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--name", default="system")
    args = ap.parse_args()

    import zipfile
    os.makedirs(args.out, exist_ok=True)
    t0 = time.time()
    z = zipfile.ZipFile(args.zip)
    name = args.name

    ver, total, ranges = parse_transfer(z.read(f"{name}.transfer.list").decode().splitlines())
    print(f"transfer v{ver} total_blocks={total} ({total*4096/1e9:.3f} GB) ranges={len(ranges)} "
          f"blocks={sum(b-a for a,b in ranges)}", flush=True)

    for n in ("boot.img", "dtbo.img", "vbmeta.img"):
        try:
            data = z.read(n)
        except KeyError:
            continue
        with open(os.path.join(args.out, n), "wb") as f:
            f.write(data)
        print("extracted", n, len(data), flush=True)

    dat = os.path.join(args.out, f"{name}.new.dat")
    print("decompressing", flush=True)
    with z.open(f"{name}.new.dat.br") as f, open(dat, "wb") as o:
        d = brotli.Decompressor()
        while True:
            chunk = f.read(4 << 20)
            if not chunk:
                break
            o.write(d.process(chunk))
    z.close()

    img = os.path.join(args.out, f"{name}.img")
    size = total * 4096
    print("building", img, size, flush=True)
    with open(img, "wb") as o:
        o.truncate(size)
    with open(dat, "rb") as f, open(img, "r+b") as o:
        for i, (start, end) in enumerate(ranges):
            o.seek(start * 4096)
            remaining = (end - start) * 4096
            while remaining > 0:
                buf = f.read(min(4 << 20, remaining))
                if not buf:
                    sys.exit("unexpected EOF in new.dat")
                o.write(buf)
                remaining -= len(buf)
    os.remove(dat)
    print("done", os.path.getsize(img), "in", round(time.time() - t0, 1), "s", flush=True)


if __name__ == "__main__":
    main()
