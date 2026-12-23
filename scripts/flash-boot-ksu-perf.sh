#!/bin/bash
set -u
exec > >(tee -a ~/lineage-f14-work/logs/flash-boot-ksu-perf-20261223.log) 2>&1
IMG=~/lineage-f14-work/out-zips/boot-ksu-perf-20261223.img
SERIAL=<DEVICE_SERIAL>
echo "=== F14 Kernel Flash - KernelSU boot ==="
date
echo "--- device verify ---"
adb devices -l
MODEL=$(adb -s $SERIAL shell getprop ro.product.model | tr -d '\r')
echo "model=$MODEL serial=$SERIAL"
if [ "$MODEL" != "SM-E146B" ]; then echo "ABORT wrong model"; sleep 30; exit 1; fi
md5sum "$IMG"
echo "--- reboot to fastbootd (custom recovery) ---"
adb -s $SERIAL reboot fastboot
for i in $(seq 1 60); do
  if fastboot devices | grep -q .; then break; fi
  sleep 2
done
fastboot devices
echo "is-userspace: $(fastboot getvar is-userspace 2>&1 | tr '\n' ' ')"
echo "product: $(fastboot getvar product 2>&1 | tr '\n' ' ')"
echo "--- flash boot only, no wipe ---"
fastboot flash boot "$IMG"
RC=$?
echo "FLASH_RC=$RC"
if [ $RC -ne 0 ]; then
  echo "fastbootd flash failed, rebooting system for fallback check"
  fastboot reboot
  sleep 30
  exit $RC
fi
echo "--- reboot system ---"
fastboot reboot
echo "waiting for adb boot..."
adb wait-for-device
for i in $(seq 1 90); do
  BC=$(adb -s $SERIAL shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')
  echo "boot_completed=$BC"
  [ "$BC" = "1" ] && break
  sleep 5
done
echo "--- verify ---"
adb -s $SERIAL shell 'getprop ro.product.model; uname -a; getprop sys.boot_completed'
echo "--- network ---"
adb -s $SERIAL shell 'dumpsys telephony.registry 2>/dev/null | grep -m2 -E "mDataConnectionState|mServiceState" ; dumpsys connectivity 2>/dev/null | grep -m3 -E "NetworkAgentInfo|VALIDATED"'
echo "=== FLASH DONE ==="
date
sleep 60
