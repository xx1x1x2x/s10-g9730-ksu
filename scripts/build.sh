#!/usr/bin/env bash
# Builds an uncompressed arm64 Image for SM-G9730 (beyond1qlte) with KernelSU.
# Expects: work/kernel/ (unpacked Samsung source), config/g9730_defconfig, stock/boot_stock.img
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KSRC="$ROOT/work/kernel"
FLAVOR="${FLAVOR:-minimal}"
KSU_TAG="${KSU_TAG:-v0.9.5}"
LOCALVERSION="${LOCALVERSION:--23725627-abG9730ZHU8HXE1}"
OUT="$ROOT/out"
LOG="$OUT/build.log"

mkdir -p "$OUT"
exec > >(tee -a "$LOG") 2>&1
echo "=== build start $(date -u) flavor=$FLAVOR ksu=$KSU_TAG localversion=$LOCALVERSION"

[ -d "$KSRC" ] || { echo "no kernel source at $KSRC"; exit 1; }
cd "$KSRC"

CLANG="${CLANG:-$(command -v clang-10 || command -v clang || true)}"
[ -n "$CLANG" ] || { echo "no clang found"; exit 1; }
echo "using clang: $CLANG"
"$CLANG" --version | head -2

# Out-of-tree build like Samsung's build_kernel.sh: kbuild only adds -I$(src)
# (needed by the 74 trace headers with TRACE_INCLUDE_PATH ".") when O= is used.
OBJ="$KSRC/out"
rm -rf "$OBJ"

BUILD_LD=()
if [ "${USE_LLD:-0}" = "1" ]; then
  LLD="$(command -v ld.lld-10 || command -v ld.lld || true)"
  if [ -n "$LLD" ]; then echo "using lld: $LLD"; BUILD_LD=(LD="$LLD"); fi
else
  echo "using GNU ld: $(aarch64-linux-gnu-ld --version | head -1)"
fi

MAKE_ARGS=(ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- CLANG_TRIPLE=aarch64-linux-gnu-
           CC="$CLANG" LOCALVERSION="$LOCALVERSION" O="$OBJ" "${BUILD_LD[@]}")
kmake() { make "${MAKE_ARGS[@]}" "$@"; }

# ---------------------------------------------------------------- defconfig
# The stock .config was produced by Samsung's clang build. Drop toolchain-derived
# symbols so kconfig recomputes them for the compiler we actually use.
grep -v -E '^CONFIG_(CC_IS_|GCC_VERSION|CLANG_VERSION|LD_VERSION|AS_VERSION|CC_HAS_|CLANG_HAS_)' \
     "$ROOT/config/g9730_defconfig" > arch/arm64/configs/ksu_g9730_defconfig

echo "--- beyond1q defconfigs shipped in this source ---"
find arch/arm64/configs -name '*beyond1q*' 2>/dev/null || true

kmake ksu_g9730_defconfig

# ---------------------------------------------------------------- KernelSU
if [ ! -d "$KSRC/KernelSU" ]; then
  git clone --branch "$KSU_TAG" https://github.com/tiann/KernelSU "$KSRC/KernelSU"
fi
rm -rf drivers/kernelsu
ln -s "$KSRC/KernelSU/kernel" drivers/kernelsu
grep -q 'kernelsu' drivers/Makefile || echo 'obj-$(CONFIG_KSU) += kernelsu/' >> drivers/Makefile
if ! grep -q 'drivers/kernelsu/Kconfig' drivers/Kconfig; then
  python3 - <<'PY'
p = 'drivers/Kconfig'
s = open(p).read()
i = s.rfind('endmenu')
s = s[:i] + 'source "drivers/kernelsu/Kconfig"\n' + s[i:]
open(p, 'w').write(s)
PY
fi

# ---------------------------------------------------------------- options
cfg() { ./scripts/config --file "$OBJ/.config" "$@"; }

cfg -e KSU -d KSU_DEBUG
cfg -e KPROBES -e KPROBE_EVENTS -e KRETPROBES
cfg -e EXT4_FS -e OVERLAY_FS
cfg -d LOCALVERSION_AUTO
# No PIE: both bfd 2.34 and lld 10 reject the absolute relocations in
# __ksymtab/__kcrctab that MODVERSIONS generates for a relocatable (PIE) vmlinux.
# Cost: no KASLR. MODVERSIONS stays on, so stock vendor modules keep matching.
cfg -d RELOCATABLE -d RANDOMIZE_BASE
cfg -d MODULE_SIG_FORCE          # keep stock signed modules loadable, allow unsigned
cfg -d DEBUG_INFO                # faster build, smaller Image

if [ "$FLAVOR" = "noknox" ]; then
  cfg -d SECURITY_DEFEX
  cfg -d PROCA -d PROCA_S_OS
  cfg -d RKP_KDP -d RKP_NS_PROT -d RKP_DMAP_PROT
  cfg -d RKP_CFP -d RKP_CFP_JOPP -d RKP_CFP_ROPP -d RKP_CFP_ROPP_SYSREGKEY
  # NOTE: CONFIG_KNOX_NCM must stay enabled - net/ipv4/udp.c and nf_conntrack
  # call check_ncm_flag()/knox_collect_conntrack_data() unconditionally.
fi

kmake olddefconfig

echo "--- applying kernel source fixes ---"
python3 "$ROOT/scripts/patch_kernel.py" "$KSRC"

echo "--- config changes made by olddefconfig (dropped/added symbols) ---"
if [ -f "$OBJ/.config.old" ]; then scripts/diffconfig "$OBJ/.config.old" "$OBJ/.config" | head -120 || true; fi

echo "--- resulting config ---"
grep -E '^CONFIG_(KSU|KPROBES|KRETPROBES|KPROBE_EVENTS|OVERLAY_FS|EXT4_FS)=' "$OBJ/.config" || true
grep -E '^# CONFIG_(MODULE_SIG_FORCE|SECURITY_DEFEX|PROCA|DEBUG_INFO) is not set' "$OBJ/.config" || true

# ---------------------------------------------------------------- build
kmake -j"$(nproc)" Image

echo "--- kernelrelease ---"
RELEASE="$(make -s "${MAKE_ARGS[@]}" kernelrelease)"
echo "$RELEASE"
echo "$RELEASE" > "$OUT/kernelrelease.txt"

IMG="$OBJ/arch/arm64/boot/Image"
[ -f "$IMG" ] || { echo "no Image built"; exit 1; }
echo "Image: $(stat -c %s "$IMG") bytes"
od -An -tx1 -j 0x38 -N 4 "$IMG"
echo "=== build done $(date -u)"
