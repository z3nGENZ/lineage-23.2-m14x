#!/bin/bash
set -e
exec > >(tee -a ~/lineage-f14-work/logs/build-ims-module-20261223.log) 2>&1
echo "=== F14 IMS FIX MODULE BUILD $(date) ==="
SRC=~/lineage-f14-work/source
B=~/lineage-f14-work/notes/audiofix-backup-20261223-021954/ims-system_ext-blobs
STOCK=~/lineage-f14-work/ims-extract-20261223/system_out/system
WORK=~/lineage-f14-work/ims-module-v1
MOD=$WORK/module
BIN=$SRC/out/host/linux-x86/bin
KEY=$SRC/build/target/product/security/platform.pk8
CERT=$SRC/build/target/product/security/platform.x509.pem
FWRES=$SRC/out/target/product/m14x/system/framework/framework-res.apk
rm -rf "$WORK"; mkdir -p "$MOD/system/priv-app/imsservice/lib/arm64" "$MOD/system/framework" "$MOD/system/lib64" "$MOD/system/bin" "$MOD/system/etc/init" "$MOD/system/etc/permissions" "$MOD/system/overlay"

echo "[1/6] imsservice.apk platform resign (test-keys build match)"
$BIN/zipalign -p -f 4 "$B/priv-app/imsservice/imsservice.apk" "$WORK/aligned.apk"
$BIN/apksigner sign --key "$KEY" --cert "$CERT" --out "$MOD/system/priv-app/imsservice/imsservice.apk" "$WORK/aligned.apk"
$BIN/apksigner verify --print-certs "$MOD/system/priv-app/imsservice/imsservice.apk" | head -3

echo "[2/6] IMS pieces copy"
cp "$B/lib64/libsec-ims.so" "$MOD/system/priv-app/imsservice/lib/arm64/"
cp "$B/framework/imsmanager.jar" "$MOD/system/framework/"
cp "$B/lib64/libsec-ims.so" "$B/lib64/libaresdns.so" "$MOD/system/lib64/"
cp "$STOCK/lib64/libresampler_ims.so" "$MOD/system/lib64/" || echo "libresampler_ims nahi mila, skip"
cp "$B/bin/imsd" "$MOD/system/bin/imsd"; chmod 755 "$MOD/system/bin/imsd"
sed 's|/system_ext/bin/imsd|/system/bin/imsd|' "$B/etc/init/imsd.rc" > "$MOD/system/etc/init/imsd.rc"
cp "$B/etc/permissions/privapp-permissions-com.sec.imsservice.xml" "$MOD/system/etc/permissions/"
sed 's|/system_ext/framework/imsmanager.jar|/system/framework/imsmanager.jar|' "$B/etc/permissions/imsmanager_library.xml" > "$MOD/system/etc/permissions/imsmanager_library.xml"
cp "$STOCK/etc/permissions/android.hardware.telephony.ims.xml" "$MOD/system/etc/permissions/" || true
cp "$STOCK/etc/permissions/android.hardware.telephony.ims.singlereg.xml" "$MOD/system/etc/permissions/" || true

echo "[3/6] RRO overlays: Telephony IMS package + framework VoLTE"
mk_overlay() {
  name=$1; pkg=$2; target=$3; values=$4
  d=$WORK/ov-$name; mkdir -p "$d/res/values"
  cat > "$d/AndroidManifest.xml" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="$pkg">
    <overlay android:targetPackage="$target" android:isStatic="true" android:priority="999"/>
    <application android:label="$name" android:hasCode="false"/>
</manifest>
EOF
  printf '%s\n' "$values" > "$d/res/values/config.xml"
  $BIN/aapt2 compile --dir "$d/res" -o "$d/compiled.zip"
  $BIN/aapt2 link -o "$d/unsigned.apk" -I "$FWRES" --manifest "$d/AndroidManifest.xml" "$d/compiled.zip"
  $BIN/zipalign -p -f 4 "$d/unsigned.apk" "$d/aligned.apk"
  $BIN/apksigner sign --key "$KEY" --cert "$CERT" --out "$MOD/system/overlay/$name.apk" "$d/aligned.apk"
  echo "overlay $name ok"
}
mk_overlay F14ImsTelephonyOverlay com.keshav.f14.ims.phone.overlay com.android.phone '<?xml version="1.0" encoding="utf-8"?><resources><string name="config_ims_mmtel_package" translatable="false">com.sec.imsservice</string></resources>'
mk_overlay F14ImsFrameworkOverlay com.keshav.f14.ims.framework.overlay android '<?xml version="1.0" encoding="utf-8"?><resources><bool name="config_carrier_volte_available">true</bool><bool name="config_device_volte_available">true</bool><bool name="config_device_wfc_ims_available">true</bool><bool name="config_carrier_wfc_ims_available">true</bool></resources>'

echo "[4/6] module.prop + scripts"
cat > "$MOD/module.prop" <<'EOF'
id=f14-ims-fix
name=F14 IMS Fix
version=v1
versionCode=1
author=Keshav+Muse
description=Stock Samsung IMS (imsservice+imsmanager+libsec-ims+libaresdns+imsd) platform-signed + VoLTE overlays, call fix
EOF
cat > "$MOD/post-fs-data.sh" <<'EOF'
#!/system/bin/sh
chmod 755 /system/bin/imsd 2>/dev/null
chcon u:object_r:system_file:s0 /system/bin/imsd /system/lib64/libsec-ims.so /system/lib64/libaresdns.so 2>/dev/null
EOF
cat > "$MOD/service.sh" <<'EOF'
#!/system/bin/sh
while [ "$(getprop sys.boot_completed)" != "1" ]; do sleep 2; done
setprop persist.radio.is_vonr_enabled_1 true
chmod 755 /system/bin/imsd 2>/dev/null
if ! pidof imsd >/dev/null 2>&1; then
  start imsd 2>/dev/null
  sleep 3
  if ! pidof imsd >/dev/null 2>&1; then
    nohup /system/bin/imsd > /data/local/tmp/imsd.log 2>&1 &
  fi
fi
log -t f14-ims-fix "imsd pid=$(pidof imsd) ims_pkg=$(cmd phone ims get-ims-service -d 1 2>/dev/null)"
EOF
chmod 755 "$MOD/post-fs-data.sh" "$MOD/service.sh"

echo "[5/6] zip"
cd "$MOD" && zip -qr ~/lineage-f14-work/out-zips/f14-ims-fix-ksu-v1.zip . && cd ~
ls -lh ~/lineage-f14-work/out-zips/f14-ims-fix-ksu-v1.zip
md5sum ~/lineage-f14-work/out-zips/f14-ims-fix-ksu-v1.zip
unzip -l ~/lineage-f14-work/out-zips/f14-ims-fix-ksu-v1.zip

echo "[6/6] tree integration (next build permanent)"
cp ~/lineage-f14-work/source/device/samsung/s5e8535-common/proprietary-files.txt ~/lineage-f14-work/backups-proprietary-files-before-ims-20261223.txt
P=~/lineage-f14-work/source/vendor/samsung/s5e8535-common/proprietary/system_ext
mkdir -p "$P/priv-app/imsservice" "$P/framework" "$P/lib64" "$P/bin" "$P/etc/init" "$P/etc/permissions"
cp "$MOD/system/priv-app/imsservice/imsservice.apk" "$P/priv-app/imsservice/"
cp "$B/framework/imsmanager.jar" "$P/framework/"
cp "$B/lib64/libsec-ims.so" "$B/lib64/libaresdns.so" "$P/lib64/"
cp "$STOCK/lib64/libresampler_ims.so" "$P/lib64/" || true
cp "$B/bin/imsd" "$P/bin/"
cp "$B/etc/init/imsd.rc" "$P/etc/init/"
cp "$B/etc/permissions/"*.xml "$P/etc/permissions/"
grep -q "libaresdns" ~/lineage-f14-work/source/device/samsung/s5e8535-common/proprietary-files.txt || cat >> ~/lineage-f14-work/source/device/samsung/s5e8535-common/proprietary-files.txt <<'EOF'
system_ext/lib64/libaresdns.so
system_ext/lib64/libresampler_ims.so
system_ext/etc/init/imsd.rc
system_ext/etc/permissions/privapp-permissions-com.sec.imsservice.xml
system_ext/etc/permissions/imsmanager_library.xml
EOF
CFG=~/lineage-f14-work/source/device/samsung/s5e8535-common/overlay/frameworks/base/core/res/res/values/config.xml
cp "$CFG" ~/lineage-f14-work/backups-framework-config-before-ims-20261223.xml
sed -i 's|<!-- <bool name="config_carrier_volte_available">true</bool> -->|<bool name="config_carrier_volte_available">true</bool>|; s|<!-- <bool name="config_device_volte_available">true</bool> -->|<bool name="config_device_volte_available">true</bool>|' "$CFG"
grep -A0 "volte_available" "$CFG"
TOV=~/lineage-f14-work/source/device/samsung/s5e8535-common/overlay/packages/services/Telephony/res/values
mkdir -p "$TOV"
cat > "$TOV/config.xml" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="config_ims_mmtel_package" translatable="false">com.sec.imsservice</string>
</resources>
EOF
echo "=== IMS MODULE BUILD DONE ==="
