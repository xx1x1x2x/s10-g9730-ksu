import io, os, struct, sys, tarfile, time
import lz4.frame

AP = r"D:\Samsung s10 snap\AP_G9730ZHU8HXE1_G9730ZHU8HXE1_MQB80517314_REV00_user_low_ship_MULTI_CERT_meta_OS12.tar.md5"
OUT = r"D:\S10-KSU\stock"
os.makedirs(OUT, exist_ok=True)

def find_entry(path, target):
    with open(path, "rb") as f:
        while True:
            hdr = f.read(512)
            if len(hdr) < 512:
                return None
            name = hdr[:100].split(b"\x00")[0].decode("utf-8", "replace").strip()
            if not name:
                return None
            size_s = hdr[124:136].split(b"\x00")[0].decode().strip()
            try:
                size = int(size_s, 8) if size_s else 0
            except ValueError:
                size = 0
            if name == target:
                return f.tell(), size
            f.seek((size + 511) // 512 * 512, 1)

t0 = time.time()
pos = find_entry(AP, "vendor.img.ext4.lz4")
print("entry at", pos, flush=True)
if not pos:
    sys.exit("not found")
off, size = pos
out = os.path.join(OUT, "vendor.img")
with open(AP, "rb") as f, open(out, "wb") as o:
    f.seek(off)
    remaining = size
    dec = lz4.frame.LZ4FrameDecompressor()
    while remaining:
        chunk = f.read(min(8 << 20, remaining))
        if not chunk:
            break
        remaining -= len(chunk)
        o.write(dec.decompress(chunk))
print(f"done {out} {os.path.getsize(out):,} bytes in {time.time()-t0:.1f}s", flush=True)
