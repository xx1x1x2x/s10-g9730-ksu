#!/usr/bin/env bash
# Fetches and unpacks the Samsung Open Source release for SM-G973U (msm-4.14, Android 12).
# Preference:
#   1. source/SM-G973U_NA_12_Opensource.zip already present
#   2. SOURCE_ZIP_URL (release asset / direct link)
#   3. Samsung OSS download flow (often blocked from datacenter IPs by Cloudflare)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ZIP="$ROOT/source/SM-G973U_NA_12_Opensource.zip"
mkdir -p "$ROOT/source" "$ROOT/work"

UA="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36"

check_zip() {
  local size
  size="$(stat -c %s "$ZIP" 2>/dev/null || echo 0)"
  echo "[*] source zip: $size bytes"
  if [ "$size" -lt 100000000 ]; then
    echo "[-] zip too small / missing. first bytes:"
    head -c 300 "$ZIP" 2>/dev/null || true
    echo
    exit 1
  fi
}

if [ ! -s "$ZIP" ] && [ -n "${SOURCE_ZIP_URL:-}" ]; then
  echo "[*] downloading source zip from SOURCE_ZIP_URL"
  curl -fL --retry 3 --retry-delay 5 -A "$UA" "$SOURCE_ZIP_URL" -o "$ZIP"
fi

if [ ! -s "$ZIP" ]; then
  echo "[*] downloading from opensource.samsung.com (SM-G973U uploadId=12325 attachId=36410)"
  CJ="$ROOT/source/cookies.txt"
  curl -fsS -c "$CJ" -A "$UA" "https://opensource.samsung.com/uploadSearch?searchValue=SM-G973U" -o "$ROOT/source/p1.html" \
    || { echo "[-] cannot reach opensource.samsung.com (blocked IP?)"; exit 1; }
  TOK="$(grep -o 'name="_csrf" value="[^"]*"' "$ROOT/source/p1.html" | head -1 | sed 's/.*value="//;s/"$//' || true)"
  if [ -z "$TOK" ]; then
    echo "[-] no csrf token in search page (Cloudflare block?). Page head:"
    head -c 500 "$ROOT/source/p1.html"; echo
    exit 1
  fi

  curl -fsS -b "$CJ" -c "$CJ" -A "$UA" \
    -H "X-CSRF-TOKEN: $TOK" \
    -H "Referer: https://opensource.samsung.com/uploadSearch?searchValue=SM-G973U" \
    -H "X-Requested-With: XMLHttpRequest" \
    --data "uploadId=12325" \
    "https://opensource.samsung.com/downSrcMPop" -o "$ROOT/source/p2.html" \
    || { echo "[-] downSrcMPop failed"; exit 1; }

  TOK2="$(grep -o 'name="_csrf" value="[^"]*"' "$ROOT/source/p2.html" | head -1 | sed 's/.*value="//;s/"$//' || true)"
  DTOK="$(grep -o 'id="token" name="token" value="[^"]*"' "$ROOT/source/p2.html" | head -1 | sed 's/.*value="//;s/"$//' || true)"
  if [ -z "$DTOK" ]; then echo "[-] no download token"; head -c 500 "$ROOT/source/p2.html"; exit 1; fi

  curl -fsS -b "$CJ" -A "$UA" \
    -H "Referer: https://opensource.samsung.com/uploadSearch?searchValue=SM-G973U" \
    --data-urlencode "_csrf=$TOK2" \
    --data-urlencode "uploadId=12325" \
    --data-urlencode "attachIds=36410" \
    --data-urlencode "downloadPurpose=SSC" \
    --data-urlencode "token=$DTOK" \
    "https://opensource.samsung.com/downSrcCode" -o "$ZIP" \
    || { echo "[-] downSrcCode failed"; exit 1; }
fi

check_zip

echo "[*] unzipping $ZIP"
unzip -q -o "$ZIP" -d "$ROOT/work/raw"

find "$ROOT/work/raw" -maxdepth 3 -type f \( -name '*.tar.gz' -o -name '*.tgz' -o -name '*.tar.xz' -o -name '*.tar' \) -print0 |
  while IFS= read -r -d '' t; do
    echo "[*] extracting $(basename "$t")"
    tar -xf "$t" -C "$ROOT/work/raw"
  done

KSRC=""
while IFS= read -r mk; do
  d="$(dirname "$mk")"
  if [ -d "$d/arch/arm64" ] && [ -d "$d/drivers" ]; then KSRC="$d"; break; fi
done < <(find "$ROOT/work/raw" -maxdepth 5 -name Makefile -print0 | xargs -0 grep -l '^VERSION = 4' 2>/dev/null || true)

[ -n "$KSRC" ] || { echo "[-] kernel source tree not found"; find "$ROOT/work/raw" -maxdepth 3 | head -40; exit 1; }

rm -rf "$ROOT/work/kernel"
mv "$KSRC" "$ROOT/work/kernel"
echo "[*] kernel source: $ROOT/work/kernel"
grep -E '^(VERSION|PATCHLEVEL|SUBLEVEL|EXTRAVERSION) =' "$ROOT/work/kernel/Makefile"
