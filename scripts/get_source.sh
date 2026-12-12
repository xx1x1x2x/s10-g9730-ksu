#!/usr/bin/env bash
# Fetches and unpacks the Samsung Open Source release for SM-G973U (msm-4.14, Android 12).
# Order of preference:
#   1. source/*.zip already in the repo (upload as a GitHub Release asset + download step)
#   2. SOURCE_ZIP_URL env var (direct link)
#   3. Samsung OSS download flow (may be blocked from datacenter IPs)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ZIP="$ROOT/source/SM-G973U_NA_12_Opensource.zip"
mkdir -p "$ROOT/source" "$ROOT/work"

UA="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36"

if [ ! -s "$ZIP" ] && [ -n "${SOURCE_ZIP_URL:-}" ]; then
  echo "[*] Downloading source zip from SOURCE_ZIP_URL"
  curl -L --retry 3 -A "$UA" "$SOURCE_ZIP_URL" -o "$ZIP"
fi

if [ ! -s "$ZIP" ]; then
  echo "[*] Downloading source zip from opensource.samsung.com (SM-G973U, uploadId=12325, attachId=36410)"
  CJ="$ROOT/source/cookies.txt"
  curl -sS -c "$CJ" -A "$UA" "https://opensource.samsung.com/uploadSearch?searchValue=SM-G973U" -o "$ROOT/source/p1.html"
  TOK="$(grep -o 'name="_csrf" value="[^"]*"' "$ROOT/source/p1.html" | head -1 | sed 's/.*value="//;s/"$//')"
  [ -n "$TOK" ] || { echo "cannot find csrf token"; exit 1; }

  curl -sS -b "$CJ" -c "$CJ" -A "$UA" \
    -H "X-CSRF-TOKEN: $TOK" \
    -H "Referer: https://opensource.samsung.com/uploadSearch?searchValue=SM-G973U" \
    -H "X-Requested-With: XMLHttpRequest" \
    --data "uploadId=12325" \
    "https://opensource.samsung.com/downSrcMPop" -o "$ROOT/source/p2.html"

  TOK2="$(grep -o 'name="_csrf" value="[^"]*"' "$ROOT/source/p2.html" | head -1 | sed 's/.*value="//;s/"$//')"
  DTOK="$(grep -o 'id="token" name="token" value="[^"]*"' "$ROOT/source/p2.html" | head -1 | sed 's/.*value="//;s/"$//')"
  [ -n "$DTOK" ] || { echo "cannot find download token"; exit 1; }

  curl -sS -b "$CJ" -A "$UA" \
    -H "Referer: https://opensource.samsung.com/uploadSearch?searchValue=SM-G973U" \
    --data-urlencode "_csrf=$TOK2" \
    --data-urlencode "uploadId=12325" \
    --data-urlencode "attachIds=36410" \
    --data-urlencode "downloadPurpose=SSC" \
    --data-urlencode "token=$DTOK" \
    "https://opensource.samsung.com/downSrcCode" -o "$ZIP"
fi

SIZE="$(stat -c %s "$ZIP")"
echo "[*] source zip: $SIZE bytes"
if [ "$SIZE" -lt 100000000 ]; then
  echo "[-] zip too small, probably an error page:"; head -c 400 "$ZIP"; echo; exit 1
fi

echo "[*] unzipping"
unzip -q -o "$ZIP" -d "$ROOT/work/raw"

# Samsung archives are a zip with a tarball (or the tree) inside.
find "$ROOT/work/raw" -maxdepth 3 -type f \( -name '*.tar.gz' -o -name '*.tgz' -o -name '*.tar.xz' -o -name '*.tar' \) -print0 |
  while IFS= read -r -d '' t; do
    echo "[*] extracting $t"
    tar -xf "$t" -C "$ROOT/work/raw"
  done

# Locate the kernel tree: a Makefile with "VERSION = 4" plus arch/ and drivers/.
KSRC=""
while IFS= read -r mk; do
  d="$(dirname "$mk")"
  if [ -d "$d/arch/arm64" ] && [ -d "$d/drivers" ]; then KSRC="$d"; break; fi
done < <(find "$ROOT/work/raw" -name Makefile -maxdepth 4 | xargs grep -l '^VERSION = 4' 2>/dev/null)

[ -n "$KSRC" ] || { echo "kernel source tree not found"; find "$ROOT/work/raw" -maxdepth 3 | head -50; exit 1; }

rm -rf "$ROOT/work/kernel"
mv "$KSRC" "$ROOT/work/kernel"
echo "[*] kernel source: $ROOT/work/kernel"
grep -E '^(VERSION|PATCHLEVEL|SUBLEVEL|EXTRAVERSION) =' "$ROOT/work/kernel/Makefile"
