#!/bin/bash
# F14 (SM-E146B m14x) LineageOS kernel: KernelSU in-kernel + safe perf tuning
# NO FLASH in this script. Rollback boot backup stays untouched.
set -o pipefail
exec > >(tee -a "$HOME/lineage-f14-work/logs/build-kernel-ksu-perf-20261223.log") 2>&1
echo "=================================================="
echo "F14 KERNEL BUILD START $(date)"
echo "KernelSU in-kernel + RAM/cache perf, NO FLASH"
echo "=================================================="
set -x
cd "$HOME/lineage-f14-work/source/kernel/samsung/s5e8535" || exit 1
pwd
grep -E "^(VERSION|PATCHLEVEL|SUBLEVEL) " Makefile
git log -1 --oneline
git status --short
# --- backup configs before touching ---
mkdir -p "$HOME/lineage-f14-work/backups-kernelsu-20261223"
cp -n drivers/Kconfig drivers/Makefile arch/arm64/configs/m14x_defconfig \
  "$HOME/lineage-f14-work/backups-kernelsu-20261223/" || true
ls -lh "$HOME/lineage-f14-work/backups-kernelsu-20261223/"
ls -lh "$HOME/lineage-f14-work/backups-boot-kernel-20261223/boot-current-lineage-20261223.img"
# --- CPU/GPU overclock reality check (visible) ---
set +x
echo "--------------------------------------------------"
echo "CPU/GPU OVERCLOCK CHECK:"
echo "Exynos s5e8535 DVFS freq/voltage ACPM firmware fvmap se control hota hai,"
echo "kernel source DTS me CPU/GPU OPP table nahi hai (check neeche)."
echo "Isliye fake overclock nahi dala - galat voltage = heat/bootloop/brick risk."
echo "Thermal protection ON rakha hai, disable nahi kiya."
echo "--------------------------------------------------"
set -x
grep -c "opp-hz" arch/arm64/boot/dts/exynos/s5e8535.dts || true
grep -E "CONFIG_(KPROBES|OVERLAY_FS|MODULES|NAMESPACES)=" arch/arm64/configs/m14x_defconfig
# --- KernelSU latest (main) into kernel source ---
if [ ! -d drivers/kernelsu ]; then
  curl -LSs "https://raw.githubusercontent.com/tiann/KernelSU/main/kernel/setup.sh" | bash -s main
fi
ls drivers/kernelsu | head -20
grep -n kernelsu drivers/Kconfig drivers/Makefile
# --- defconfig: KernelSU + RAM/cache/network perf ---
CFG=arch/arm64/configs/m14x_defconfig
python3 - "$CFG" <<'PY'
import re,sys
p=sys.argv[1]; s=open(p).read()
def setcfg(k,v):
    global s
    if re.search(rf'^{k}=',s,re.M): s=re.sub(rf'^{k}=.*',f'{k}={v}',s,flags=re.M)
    elif re.search(rf'^# {k} is not set',s,re.M): s=re.sub(rf'^# {k} is not set',f'{k}={v}',s,flags=re.M)
    else: s+=f'\n{k}={v}\n'
setcfg('CONFIG_KSU','y')
setcfg('CONFIG_LRU_GEN_ENABLED','y')          # MGLRU on: RAM reclaim fast
setcfg('CONFIG_ZRAM_DEF_COMP_LZ4','y')        # ZRAM fast compression
setcfg('CONFIG_ZRAM_DEF_COMP_LZORLE','n')
s=s.replace('CONFIG_ZRAM_DEF_COMP_LZORLE=n','# CONFIG_ZRAM_DEF_COMP_LZORLE is not set')
setcfg('CONFIG_ZRAM_DEF_COMP','"lz4"')
setcfg('CONFIG_TCP_CONG_ADVANCED','y')
setcfg('CONFIG_TCP_CONG_BBR','y')             # network fast
setcfg('CONFIG_TCP_CONG_CUBIC','y')
setcfg('CONFIG_DEFAULT_BBR','y')
setcfg('CONFIG_DEFAULT_TCP_CONG','"bbr"')
setcfg('CONFIG_NET_SCH_FQ','y')
open(p,'w').write(s)
print("defconfig updated")
PY
grep -E "CONFIG_(KSU|LRU_GEN_ENABLED|ZRAM_DEF_COMP|TCP_CONG_BBR|DEFAULT_TCP_CONG)=" "$CFG"
git status --short | head -30
git diff --stat | tail -5
# --- cache clear every 24h: KernelSU module (staged only, not installed) ---
MOD="$HOME/lineage-f14-work/cache-clear-24h-module"
mkdir -p "$MOD" "$HOME/lineage-f14-work/out-zips"
cat > "$MOD/module.prop" <<'EOF'
id=cache-clear-24h
name=Cache Clear 24h
version=v1
versionCode=1
author=Keshav
description=Har 24 ghante page cache clear (sync + drop_caches)
EOF
cat > "$MOD/service.sh" <<'EOF'
#!/system/bin/sh
while true; do
  sleep 86400
  sync
  echo 3 > /proc/sys/vm/drop_caches
done
EOF
chmod +x "$MOD/service.sh"
(cd "$MOD" && zip -qr "$HOME/lineage-f14-work/out-zips/cache-clear-24h-ksu-module.zip" .)
ls -lh "$HOME/lineage-f14-work/out-zips/cache-clear-24h-ksu-module.zip"
# --- build bootimage via Lineage build system (correct toolchain) ---
cd "$HOME/lineage-f14-work/source" || exit 1
export USE_CCACHE=1 CCACHE_EXEC=/usr/bin/ccache CCACHE_DIR="$HOME/.cache/ccache"
mkdir -p "$CCACHE_DIR"; ccache -M 50G >/dev/null 2>&1 || true
source build/envsetup.sh
lunch lineage_m14x-bp4a-userdebug || { echo "LUNCH_FAILED"; exit 2; }
echo "=== mka bootimage START $(date) ==="
mka bootimage
RC=$?
echo "=== mka bootimage DONE rc=$RC $(date) ==="
if [ $RC -eq 0 ]; then
  ls -lh out/target/product/m14x/boot.img out/target/product/m14x/kernel
  grep -E "CONFIG_(KSU|LRU_GEN_ENABLED)=" out/target/product/m14x/obj/KERNEL_OBJ/.config
  cp out/target/product/m14x/boot.img "$HOME/lineage-f14-work/out-zips/boot-ksu-perf-20261223.img"
  md5sum "$HOME/lineage-f14-work/out-zips/boot-ksu-perf-20261223.img" \
         "$HOME/lineage-f14-work/backups-boot-kernel-20261223/boot-current-lineage-20261223.img"
  echo "BOOT_IMAGE_READY_NO_FLASH: ~/lineage-f14-work/out-zips/boot-ksu-perf-20261223.img"
  echo "Flash Keshav ki alag haan ke baad hi hoga."
fi
echo "F14 KERNEL BUILD END rc=$RC $(date)"
