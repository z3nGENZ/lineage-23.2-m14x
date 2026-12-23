#!/bin/bash
set -u
export PATH=$HOME/lineage-f14-work/source/out/host/linux-x86/bin:$PATH
IMG=$HOME/lineage-f14-work/out-zips/vendor-audiofix3.img
LOG=$HOME/lineage-f14-work/logs/flash-vendor-audiofix3.log
SERIAL=<DEVICE_SERIAL>
mkdir -p $(dirname $LOG)
exec > >(tee -a $LOG) 2>&1
echo "=== vendor-audiofix3 flash $(date) ==="
echo "Image: $IMG"
ls -l $IMG || exit 1
MD5=$(md5sum $IMG | cut -d" " -f1); echo "MD5: $MD5"
[ "$MD5" = "61b1e084e27fca8e4e616383dc2b32d0" ] || { echo "MD5 MISMATCH STOP"; exit 1; }
IMGSIZE=$(stat -c%s $IMG); echo "Image size: $IMGSIZE"
echo "Waiting for phone: exit Download Mode (VolDown+Power), boot system, USB connected, Allow USB debugging if asked."
echo "No data format. Flash only logical vendor in fastbootd."
# wait adb device or fastboot device with exact serial, up to 30 min
MODE=""
for i in $(seq 1 360); do
  if fastboot devices 2>/dev/null | grep -q "^$SERIAL"; then MODE=fastboot; break; fi
  if adb devices 2>/dev/null | grep -q "^$SERIAL[[:space:]]*device$"; then MODE=adb; break; fi
  if [ $((i % 12)) -eq 0 ]; then echo "$(date +%H:%M:%S) waiting... usb: $(lsusb | grep -i 04e8) adb: $(adb devices | tail -n +2 | tr "\n" ";")"; fi
  sleep 5
done
[ -n "$MODE" ] || { echo "TIMEOUT waiting phone STOP"; exit 1; }
echo "Phone found mode=$MODE serial=$SERIAL"
if [ "$MODE" = adb ]; then
  MODEL=$(adb -s $SERIAL shell getprop ro.product.model | tr -d "\r"); echo "Model: $MODEL"
  DEV=$(adb -s $SERIAL shell getprop ro.product.device | tr -d "\r"); echo "Device: $DEV"
  case "$MODEL $DEV" in *SM-E146B*|*m14x*) ;; *) echo "MODEL MISMATCH STOP"; exit 1;; esac
  echo "Rebooting to fastbootd (adb reboot fastboot)..."
  adb -s $SERIAL reboot fastboot
  MODE=""
  for i in $(seq 1 60); do
    if fastboot devices 2>/dev/null | grep -q "^$SERIAL"; then MODE=fastboot; break; fi
    sleep 3
  done
  [ "$MODE" = fastboot ] || { echo "fastbootd nahi aaya STOP"; exit 1; }
fi
echo "fastboot devices:"; fastboot devices
USERSPACE=$(fastboot -s $SERIAL getvar is-userspace 2>&1 | grep -o "is-userspace:.*" ); echo "$USERSPACE"
echo "$USERSPACE" | grep -qi "yes" || { echo "NOT fastbootd userspace STOP"; exit 1; }
fastboot -s $SERIAL getvar partition-size:vendor 2>&1
fastboot -s $SERIAL getvar partition-type:vendor 2>&1
fastboot -s $SERIAL getvar current-slot 2>&1 || true
PSIZE_HEX=$(fastboot -s $SERIAL getvar partition-size:vendor 2>&1 | sed -n "s/.*partition-size:vendor: *//p" | tr -d "\r ")
echo "partition-size raw: $PSIZE_HEX"
PSIZE=$(python3 -c "import sys; v=sys.argv[1].strip(); print(int(v,16) if v.lower().startswith(chr(48)+chr(120)) else int(v))" "$PSIZE_HEX" 2>/dev/null || echo 0)
echo "vendor partition size bytes: $PSIZE image: $IMGSIZE"
if [ "$PSIZE" -lt "$IMGSIZE" ]; then
  echo "Resizing logical vendor to $IMGSIZE"
  fastboot -s $SERIAL resize-logical-partition vendor $IMGSIZE || { echo "RESIZE FAIL STOP"; exit 1; }
fi
echo "FLASHING vendor (no wipe, no data format)..."
fastboot -s $SERIAL flash vendor $IMG
RC=$?; echo "flash rc=$RC"
[ $RC -eq 0 ] || { echo "FLASH FAIL STOP - phone fastbootd me hi hai"; exit 1; }
echo "Flash OK. Rebooting system..."
fastboot -s $SERIAL reboot
echo "Waiting boot adb..."
for i in $(seq 1 120); do
  if adb devices 2>/dev/null | grep -q "^$SERIAL[[:space:]]*device$"; then
    BC=$(adb -s $SERIAL shell getprop sys.boot_completed 2>/dev/null | tr -d "\r")
    echo "$(date +%H:%M:%S) adb up boot_completed=$BC"
    [ "$BC" = "1" ] && break
  fi
  sleep 5
done
echo "=== POST BOOT CHECKS ==="
adb -s $SERIAL shell getprop ro.product.model; adb -s $SERIAL shell getprop sys.boot_completed; adb -s $SERIAL shell uptime
echo "-- audio/camera services --"
adb -s $SERIAL shell service list | grep -iE "audio|camera" || true
echo "-- camera devices --"
adb -s $SERIAL shell dumpsys media.camera 2>/dev/null | head -60
echo "-- audio dumpsys head --"
adb -s $SERIAL shell dumpsys audio 2>/dev/null | head -80
echo "-- network --"
adb -s $SERIAL shell getprop gsm.network.type; adb -s $SERIAL shell getprop gsm.operator.alpha; adb -s $SERIAL shell dumpsys connectivity 2>/dev/null | grep -iE "NetworkAgentInfo|VALIDATED|WIFI|CELLULAR" | head -20
echo "-- HAL log errors --"
adb -s $SERIAL logcat -d 2>/dev/null | grep -iE "secaudio|camera.provider|audio.*hal|avc: denied" | tail -40
echo "=== DONE $(date) - ab speaker/mic/camera haath se test karo ==="
