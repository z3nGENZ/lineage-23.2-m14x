#!/bin/bash
# Sirf vendor image, pura zip nahi. Flash nahi.
cd ~/lineage-f14-work/source || exit 1
export USE_CCACHE=1
export CCACHE_EXEC=/usr/bin/ccache
export CCACHE_DIR="$HOME/.cache/ccache"
mkdir -p "$CCACHE_DIR" ~/lineage-f14-work/logs
ccache -M 50G >/dev/null 2>&1
source build/envsetup.sh
echo "=== VENDOR BUILD START $(date) lunch lineage_m14x-bp4a-userdebug ==="
lunch lineage_m14x-bp4a-userdebug || { echo "LUNCH_FAILED"; exit 2; }
set -o pipefail
mka vendorimage 2>&1 | tee ~/lineage-f14-work/logs/build-vendor-audiofix2.log
rc=$?
echo "VENDOR_BUILD_DONE_EXIT=$rc $(date)"
if [ $rc -eq 0 ]; then
  ls -lh out/target/product/m14x/vendor.img
  md5sum out/target/product/m14x/vendor.img
  stat -c 'vendor.img size=%s bytes mtime=%y' out/target/product/m14x/vendor.img
fi
exit $rc
