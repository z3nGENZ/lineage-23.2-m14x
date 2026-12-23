#!/bin/bash
set -e
cd ~/lineage-f14-work
echo "=== STOCK FW FIX Wednesday 23 December 2026 10:34:58 AM IST ==="
mkdir -p backups-fw-before-stock-20261223 logs
for f in mfc_fw.bin os.checked.bin pablo_icpufw.bin calliope_sram.bin; do cp -v source/vendor/samsung/m14x/proprietary/vendor/firmware/$f backups-fw-before-stock-20261223/; cp -v stock-extract-audiofix/vendor_out/firmware/$f source/vendor/samsung/m14x/proprietary/vendor/firmware/$f; done
cp -v source/vendor/samsung/s5e8535-common/proprietary/vendor/firmware/calliope_dram.bin backups-fw-before-stock-20261223/
cp -v stock-extract-audiofix/vendor_out/firmware/calliope_dram.bin source/vendor/samsung/s5e8535-common/proprietary/vendor/firmware/calliope_dram.bin
md5sum stock-extract-audiofix/vendor_out/firmware/{mfc_fw,calliope_dram,os.checked,pablo_icpufw,calliope_sram}.bin source/vendor/samsung/m14x/proprietary/vendor/firmware/{mfc_fw,os.checked,pablo_icpufw,calliope_sram}.bin source/vendor/samsung/s5e8535-common/proprietary/vendor/firmware/calliope_dram.bin
cd source
export USE_CCACHE=1 CCACHE_EXEC=/usr/bin/ccache CCACHE_DIR="$HOME/.cache/ccache"
source build/envsetup.sh
lunch lineage_m14x-bp4a-userdebug
set -o pipefail
mka vendorimage 2>&1 | tee ~/lineage-f14-work/logs/build-vendor-audiofix3.log
rc=$?
echo "VENDOR_BUILD_DONE_EXIT=$rc Wednesday 23 December 2026 10:34:58 AM IST"
if [ $rc -eq 0 ]; then cp -v out/target/product/m14x/vendor.img ~/lineage-f14-work/out-zips/vendor-audiofix3.img; ls -lh ~/lineage-f14-work/out-zips/vendor-audiofix3.img; md5sum ~/lineage-f14-work/out-zips/vendor-audiofix3.img; stat -c "size=%s mtime=%y" ~/lineage-f14-work/out-zips/vendor-audiofix3.img; md5sum out/target/product/m14x/vendor/firmware/{mfc_fw,calliope_dram,os.checked,pablo_icpufw,calliope_sram}.bin; fi
exit $rc
