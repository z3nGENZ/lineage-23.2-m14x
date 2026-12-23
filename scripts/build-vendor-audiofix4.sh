#!/bin/bash
cd ~/lineage-f14-work/source || exit 1
export USE_CCACHE=1 CCACHE_EXEC=/usr/bin/ccache CCACHE_DIR="$HOME/.cache/ccache"
echo "=== SPEAKER FIX audiofix4: audio service 64bit $(date) ==="
grep -n run_64bit device/samsung/s5e8535-common/BoardConfigCommon.mk
source build/envsetup.sh
lunch lineage_m14x-bp4a-userdebug || exit 2
set -o pipefail
mka vendorimage 2>&1 | tee ~/lineage-f14-work/logs/build-vendor-audiofix4.log
rc=$?
echo "VENDOR_BUILD_DONE_EXIT=$rc $(date)"
if [ $rc -eq 0 ]; then
  file out/target/product/m14x/vendor/bin/hw/android.hardware.audio.service
  ls -l out/target/product/m14x/vendor/lib64/hw/audio.primary.s5e8535.so
  cp -v out/target/product/m14x/vendor.img ~/lineage-f14-work/out-zips/vendor-audiofix4.img
  ls -lh ~/lineage-f14-work/out-zips/vendor-audiofix4.img
  md5sum ~/lineage-f14-work/out-zips/vendor-audiofix4.img
  stat -c "size=%s mtime=%y" ~/lineage-f14-work/out-zips/vendor-audiofix4.img
fi
exit $rc
