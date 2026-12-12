#!/usr/bin/env python3
"""
Repack Samsung G9730 (beyond1qlte) boot.img with a new uncompressed ARM64 kernel Image.

Verified stock layout (G9730ZHU8HXE1):
    [0x0000 .. 0x1000)              ANDROID! header page v1 (ramdisk=0)
    [0x1000 .. 0x1000+kernel_size)  kernel blob:
        0x00  "UNCOMPRESSED_IMG"
        0x10  u32 size_of_Image (LE)
        0x14  Image (uncompressed arm64)
        ...   DTB1 + DTB2 + DTB3
    [0x1000+kernel_size .. end)     "SEANDROIDENFORCE", embedded vbmeta, 64 MiB AVB footer

Strategy: overlay the new blob in place, keep every other byte of the stock image
(SEANDROIDENFORCE / vbmeta / AVB footer stay at their original offsets).
The new Image only has to fit into the old kernel_size.

Usage:
    python repack_boot.py --stock boot_stock.img --image arch/arm64/boot/Image --out boot_ksu.img
"""
import argparse
import struct
import sys

MAGIC = b"ANDROID!"
WRAP = b"UNCOMPRESSED_IMG"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--stock", required=True)
    ap.add_argument("--image", required=True)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()

    stock = bytearray(open(args.stock, "rb").read())
    if bytes(stock[:8]) != MAGIC:
        sys.exit("stock is not an ANDROID! image")

    kernel_size, kernel_addr = struct.unpack_from("<II", stock, 8)
    ramdisk_size = struct.unpack_from("<I", stock, 16)[0]
    page = struct.unpack_from("<I", stock, 36)[0]
    hv = struct.unpack_from("<I", stock, 40)[0]
    print(f"stock: page={page} hv={hv} kernel_size={kernel_size:,} ramdisk={ramdisk_size}")

    blob = bytes(stock[page:page + kernel_size])
    if blob[:16] != WRAP:
        sys.exit("kernel blob does not start with UNCOMPRESSED_IMG - aborting")

    old_img_len = struct.unpack_from("<I", blob, 16)[0]
    old_img = blob[20:20 + old_img_len]
    dtb_tail = blob[20 + old_img_len:]

    new_img = open(args.image, "rb").read()
    if new_img[0x38:0x3C] != b"ARMd":
        sys.exit("not an arm64 Image (no ARMd magic at 0x38)")

    new_blob = WRAP + struct.pack("<I", len(new_img)) + new_img + dtb_tail
    if len(new_blob) > kernel_size:
        sys.exit(f"new blob {len(new_blob):,} > stock kernel_size {kernel_size:,}; "
                 f"rebuild with a smaller config (DEBUG_INFO off) or extend the repacker")

    out = stock
    struct.pack_into("<I", out, 8, len(new_blob))
    out[page:page + len(new_blob)] = new_blob
    out[page + len(new_blob):page + kernel_size] = b"\x00" * (kernel_size - len(new_blob))

    open(args.out, "wb").write(out)
    print(f"old Image: {len(old_img):,}")
    print(f"new Image: {len(new_img):,}")
    print(f"dtb tail : {len(dtb_tail):,} (stock, kept)")
    print(f"blob     : {len(new_blob):,} / {kernel_size:,}")
    print(f"written  : {args.out} ({len(out):,} bytes)")


if __name__ == "__main__":
    main()
