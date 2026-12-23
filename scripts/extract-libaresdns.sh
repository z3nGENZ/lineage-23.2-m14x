#!/usr/bin/env bash
set -uo pipefail
WORK="$HOME/lineage-f14-work/ims-extract-20261223"
LOG="$HOME/lineage-f14-work/logs/extract-libaresdns-20261223.log"
ZIP="/mnt/ventoy/F14-Workspace/stock-firmware/SAMFW.COM_SM-E146B_INS_E146BXXSEDZI1_fac.zip"
AP="AP_E146BXXSEDZI1_E146BXXSEDZI1_MQB114932710_REV00_user_low_ship_MULTI_CERT_meta_OS15.tar.md5"
BIN="$HOME/lineage-f14-work/source/out/host/linux-x86/bin"
BLOBS="$HOME/lineage-f14-work/notes/audiofix-backup-20261223-021954/ims-system_ext-blobs"
mkdir -p "$WORK/lpout" "$HOME/lineage-f14-work/logs"
exec > >(tee -a "$LOG") 2>&1
echo "=== libaresdns extract $(date '+%F %T %Z') ==="
echo "Ventoy mount:"; findmnt /mnt/ventoy || { echo "VENTOY_NOT_MOUNTED"; exit 2; }
df -h /mnt/ventoy "$HOME" | cat
[ -f "$ZIP" ] || { echo "ZIP_MISSING $ZIP"; exit 2; }
ls -lh "$ZIP"

if [ ! -s "$WORK/AP.tar.md5" ]; then
  echo "[1/6] AP tar nikaal raha hu zip se (7.04 GB)..."
  unzip -p "$ZIP" "$AP" > "$WORK/AP.tar.md5.part" || { echo "UNZIP_FAIL"; exit 3; }
  mv "$WORK/AP.tar.md5.part" "$WORK/AP.tar.md5"
else echo "[1/6] AP tar pehle se hai, skip"; fi
ls -lh "$WORK/AP.tar.md5"
echo "AP size bytes: $(stat -c%s "$WORK/AP.tar.md5") expected 7047536763"

echo "[2/6] AP tar list:"
tar -tf "$WORK/AP.tar.md5" 2>/dev/null | tee "$WORK/ap-list.txt"
SUPER_MEMBER=$(grep -E '^super\.img(\.lz4)?$' "$WORK/ap-list.txt" | head -n1)
[ -n "$SUPER_MEMBER" ] || { echo "SUPER_MEMBER_NOT_FOUND"; exit 4; }
echo "super member: $SUPER_MEMBER"
if [ ! -s "$WORK/$SUPER_MEMBER" ]; then
  echo "[3/6] $SUPER_MEMBER extract..."
  tar -xf "$WORK/AP.tar.md5" -C "$WORK" "$SUPER_MEMBER" 2>/dev/null || { echo "TAR_EXTRACT_FAIL"; exit 5; }
else echo "[3/6] super pehle se hai, skip"; fi
ls -lh "$WORK/$SUPER_MEMBER"

if [[ "$SUPER_MEMBER" == *.lz4 ]]; then
  if [ ! -s "$WORK/super.img" ]; then
    echo "[4/6] lz4 decompress super..."
    lz4 -df "$WORK/$SUPER_MEMBER" "$WORK/super.img" || { echo "LZ4_FAIL"; exit 6; }
  else echo "[4/6] super.img pehle se hai, skip"; fi
else
  [ -f "$WORK/super.img" ] || cp "$WORK/$SUPER_MEMBER" "$WORK/super.img"
fi
ls -lh "$WORK/super.img"; file "$WORK/super.img"

SUPER_RAW="$WORK/super.img"
if file "$WORK/super.img" | grep -qi sparse; then
  if [ ! -s "$WORK/super.raw.img" ]; then
    echo "sparse hai, simg2img..."
    "$BIN/simg2img" "$WORK/super.img" "$WORK/super.raw.img" || { echo "SIMG2IMG_FAIL"; exit 7; }
  fi
  SUPER_RAW="$WORK/super.raw.img"; ls -lh "$SUPER_RAW"
fi

if [ ! -s "$WORK/lpout/system.img" ]; then
  echo "[5/6] lpunpack system (system_ext iske andar hai)..."
  "$BIN/lpunpack" -p system "$SUPER_RAW" "$WORK/lpout" || { echo "LPUNPACK_FAIL"; exit 8; }
else echo "[5/6] system_ext.img pehle se hai, skip"; fi
ls -lh "$WORK/lpout/"; file "$WORK/lpout/system.img"

echo "[6/6] system se libaresdns.so nikaal raha hu..."
rm -rf "$WORK/system_out"; mkdir -p "$WORK/system_out"
if file "$WORK/lpout/system.img" | grep -qi erofs; then
  "$BIN/fsck.erofs" --extract="$WORK/system_out" "$WORK/lpout/system.img" || { echo "EROFS_EXTRACT_FAIL"; exit 9; }
else
  echo "erofs nahi hai, debugfs try..."
  for p in /lib64/libaresdns.so /lib/libaresdns.so; do
    debugfs -R "dump $p $WORK/libaresdns.so" "$WORK/lpout/system.img" 2>/dev/null && [ -s "$WORK/libaresdns.so" ] && break
  done
fi
echo "--- libaresdns search ---"
find "$WORK/system_out" -name "libaresdns.so" -exec ls -lh {} \; 2>/dev/null
SRC=$(find "$WORK/system_out" -name "libaresdns.so" | head -n1)
if [ -z "$SRC" ] && [ -s "$WORK/libaresdns.so" ]; then SRC="$WORK/libaresdns.so"; fi
[ -n "$SRC" ] || { echo "LIBARESDNS_NOT_FOUND_IN_SYSTEM"; echo "lib64 list:"; ls "$WORK/system_out/lib64" 2>/dev/null | head -n 100; exit 10; }
echo "found: $SRC"
mkdir -p "$BLOBS/lib64"
cp -v "$SRC" "$WORK/libaresdns.so"
cp -v "$SRC" "$BLOBS/lib64/libaresdns.so"
echo "--- verify ---"
ls -lh "$WORK/libaresdns.so" "$BLOBS/lib64/libaresdns.so"
file "$BLOBS/lib64/libaresdns.so"
md5sum "$WORK/libaresdns.so" "$BLOBS/lib64/libaresdns.so"
echo "DT_NEEDED of libaresdns:"; readelf -d "$BLOBS/lib64/libaresdns.so" 2>/dev/null | grep NEEDED || true
echo "SONAME:"; readelf -d "$BLOBS/lib64/libaresdns.so" 2>/dev/null | grep SONAME || true
echo "--- cleanup bade intermediates (AP tar, super) ---"
rm -f "$WORK/AP.tar.md5" "$WORK/super.img.lz4" "$WORK/super.img" "$WORK/super.raw.img"
df -h "$HOME" | cat
echo "=== DONE libaresdns extract OK $(date '+%F %T %Z') ==="
