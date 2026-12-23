# Build & flash — point-wise steps and commands

Tested on: CachyOS Linux, ~14 GiB RAM + 24 GB swapfile (38 GB total swap).
A full Lineage sync + first build takes hours and well over 100 GB of disk.
Replace `<DEVICE_SERIAL>` with your own `adb devices` serial everywhere.
Only for `SM-E146B` (m14x). Back up stock firmware + data first.

## 1. Sync source

```bash
mkdir -p ~/lineage-f14-work/source && cd ~/lineage-f14-work/source
repo init -u https://github.com/LineageOS/android.git -b lineage-23.2 --git-lfs
mkdir -p .repo/local_manifests
cp /path/to/this/repo/manifests/m14x.xml .repo/local_manifests/
repo sync -c -j"$(nproc)" --force-sync --no-clone-bundle --no-tags
```

## 2. Apply local patches

```bash
cd ~/lineage-f14-work/source
git -C device/samsung/m14x apply /path/to/this/repo/patches/device_m14x.patch
git -C device/samsung/s5e8535-common apply /path/to/this/repo/patches/device_s5e8535-common.patch
git -C kernel/samsung/s5e8535 apply /path/to/this/repo/patches/kernel_s5e8535.patch
```

Notes:
- Vendor blobs are not in this repo. Extract them from your own stock
  `E146BXXSEDZI1` firmware per `proprietary-files.txt`, including the IMS set
  and `libaresdns.so` (stock has no `system_ext`; IMS is in `system`).
  Helper used here: `scripts/extract-libaresdns.sh`.
- KernelSU is upstream: add it in-kernel per KernelSU docs
  (`drivers/kernelsu/`, `obj-$(CONFIG_KSU) += kernelsu/`, `CONFIG_KSU=y`).
  The exact integration used here is in `scripts/build-kernel-ksu-perf.sh`.

## 3. Build the ROM zip

```bash
cd ~/lineage-f14-work/source
source build/envsetup.sh
lunch lineage_m14x-bp4a-userdebug
mka bacon
```

Output zip lands in `out/target/product/m14x/`.
Script used here: `scripts/run-build.sh`.

## 4. Build only the vendor image (audio fixes)

```bash
cd ~/lineage-f14-work/source
source build/envsetup.sh
lunch lineage_m14x-bp4a-userdebug
mka vendorimage
```

Scripts: `scripts/build-vendor-audiofix2.sh`, `scripts/build-vendor-audiofix4.sh`,
`scripts/fix-stock-fw-build.sh`.

## 5. Build only the KernelSU boot image

```bash
cd ~/lineage-f14-work/source
source build/envsetup.sh
lunch lineage_m14x-bp4a-userdebug
mka bootimage
```

Script: `scripts/build-kernel-ksu-perf.sh`.
Verify before flashing: built `.config` contains `CONFIG_KSU=y`, and record
the image MD5 (`md5sum boot.img`).

## 6. Flash the ROM zip (Lineage recovery, by hand)

1. Boot to Lineage recovery.
2. On the phone: Apply update → Apply from ADB.
3. From the PC:

```bash
adb -s <DEVICE_SERIAL> sideload lineage-23.2-...-m14x-....zip
```

4. For Google services, sideload MindTheGapps 16.0.0 arm64 **after** the ROM
   and **before first boot**; tap "Install anyway" when signature
   verification fails.
5. Reboot, complete setup, verify: `sys.boot_completed=1`, mobile data,
   speaker, mic, camera, and a real call (calls currently fail — see BUGS.md).

## 7. Flash vendor / boot images (fastbootd)

Verify the exact file MD5 and target partition first. No data wipe in these
steps as tested.

```bash
adb -s <DEVICE_SERIAL> reboot fastboot
fastboot devices
fastboot -s <DEVICE_SERIAL> getvar is-userspace   # must say yes (fastbootd)
fastboot -s <DEVICE_SERIAL> flash vendor vendor-audiofix4.img
fastboot -s <DEVICE_SERIAL> flash boot boot-ksu-perf-20261223.img
fastboot -s <DEVICE_SERIAL> reboot
```

Scripts: `scripts/flash-vendor-audiofix3.sh`, `scripts/flash-boot-ksu-perf.sh`
(they wait for the exact serial and refuse non-fastbootd mode).

## 8. Install KernelSU modules (speaker fix, IMS experiment)

```bash
adb -s <DEVICE_SERIAL> push f14-speaker-fix-ksu-v1.zip /sdcard/
# then install from KernelSU Manager, or with ksud as root, and reboot
```

- Speaker module: bind-mounts stock audio libs, restarts audioserver.
  Verify in logcat: `Loaded primary audio interface` and speaker output.
- IMS module additionally needs the meta-overlayfs metamodule installed
  first, otherwise its `system/` overlay never mounts. IMS registration is
  not verified yet — see BUGS.md #7. Module builder:
  `scripts/build-ims-module.sh`.

## 9. Verify after every flash/reboot

```bash
adb -s <DEVICE_SERIAL> shell getprop sys.boot_completed
adb -s <DEVICE_SERIAL> shell uname -a
adb -s <DEVICE_SERIAL> shell dumpsys telephony.registry | grep -iE 'ims|nr|voice|data'
adb -s <DEVICE_SERIAL> logcat -b radio -d | grep -iE 'ims|MmTel'
```

Then by hand: 5G data, speaker sound, microphone recording, camera photo,
real voice call, Play Store / YouTube, WhatsApp registration error text.

## Folders on the build PC (reference layout)

- `~/lineage-f14-work/source/` — Lineage source tree
- `~/lineage-f14-work/out-zips/` — built zips/images (see README table)
- `~/lineage-f14-work/gapps/` — MindTheGapps zip (flashed separately)
- `~/lineage-f14-work/logs/` — build/flash/logcat logs
- `~/lineage-f14-work/notes/` — per-fix backups of changed files
- `~/lineage-f14-work/backups-boot-kernel-20261223/` — pre-KernelSU
  boot/vendor_boot/dtbo rollback images with MD5SUMS
- `~/lineage-f14-work/ims-extract-20261223/` — stock system extract used
  for IMS blobs
