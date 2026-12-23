#!/bin/bash
cd ~/lineage-f14-work/source || exit 1
export USE_CCACHE=1
export CCACHE_EXEC=/usr/bin/ccache
export CCACHE_DIR="$HOME/.cache/ccache"
mkdir -p "$CCACHE_DIR"
ccache -M 50G >/dev/null 2>&1
source build/envsetup.sh
echo "=== BUILD START $(date) lunch lineage_m14x-bp4a-userdebug CCACHE_DIR=$CCACHE_DIR ==="
lunch lineage_m14x-bp4a-userdebug || { echo "LUNCH_FAILED_EXIT=$?"; echo "BUILD_DONE_EXIT=2"; exit 2; }
mka bacon
echo "BUILD_DONE_EXIT=$?"
