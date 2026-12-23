# Porting Map — Samsung Galaxy F14 5G (m14x)

One map for building **any** new ROM for this phone (LineageOS, a Pixel-style
ROM, or another custom OS) without rediscovering the same bugs one by one.
Every entry below was hit on a real `SM-E146B` in December 2026. "Verified"
means proven on the device; "unverified" means built or attempted but not yet
proven. Do not treat unverified items as fixed.

Companion files: [README.md](README.md) (status), [BUGS.md](BUGS.md) (bug log
with proof), [BUILD.md](BUILD.md) (exact build/flash commands),
[CHECKSUMS.md](CHECKSUMS.md), `manifests/m14x.xml`, `patches/`, `scripts/`.

---

## 1. Device identity and structure

| Item | Value |
|---|---|
| Model | Samsung Galaxy F14 5G, `SM-E146B`, codename `m14x` / `m14xins` |
| SoC | Exynos 1330, platform `s5e8535` |
| RAM / storage | 4 GB / 128 GB |
| Stock base used for blobs | INS firmware `E146BXXSEDZI1`, Android 15 |
| Bootloader | Unlocked. **Never lock it on a custom ROM.** |
| Recovery | Lineage recovery (not TWRP, not stock) |
| Current ROM line | LineageOS 23.2 / Android 16, `noenc`, software gatekeeper + software keymint, zygote64-only |
| Kernel | `5.15.211-android13-8` (Samsung `android13-5.15` base; there is no official Samsung Android 16 kernel for this device, and generic `android16-6.12` GKI does not fit KMI/vendor modules/DTB) |

### Partitions (what a new ROM must respect)

- Dynamic/logical partitions inside `super`: `system`, `vendor`, `product`,
  `system_ext`, `odm`, `vendor_dlkm`, `system_dlkm` (as built by the device
  tree; check the tree's fstab/`BoardConfig` before assuming sizes).
- **Stock firmware has NO `system_ext` partition.** Stock `super` contains
  `system`, `odm`, `product`, `system_dlkm`, `vendor`, `vendor_dlkm`.
  Samsung IMS blobs therefore live in stock **`system/`**
  (`system/priv-app/imsservice/...`), even though a Lineage build installs
  them into `system_ext/`. Extract from AP → `super.img` → `system.img`
  (EROFS). This one fact cost a full extraction cycle; do not look for a
  stock `system_ext.img`, it does not exist.
- `boot`, `vendor_boot`, `dtbo` are separate physical partitions. Keep
  rollback copies of all three before flashing a custom boot image.
- `vendor` and `boot` can be flashed from **fastbootd** (userspace fastboot,
  `getvar is-userspace` must say `yes`) without a data wipe, as tested.
- ROM zip + GApps go through **Lineage recovery sideload**, by hand:
  Apply update → Apply from ADB. ADB is unauthorized in recovery, so sideload
  and reboot cannot be driven remotely. MindTheGapps needs "Install anyway"
  after signature verification fails.
- vbmeta/verification: this build line runs with the unlocked bootloader and
  the tree's vbmeta setup; do not re-lock or restore stock verification on a
  custom build. If a new ROM changes vbmeta flags, re-verify boot from a
  cold start before trusting it. (Exact vbmeta flag state beyond "unlocked,
  boots custom images" is **unverified** in this map.)
- USB trap: `lsusb` shows `04e8:685d ... (Download mode)` even when the phone
  is booted, because Lineage's adb-only gadget reuses Samsung's VID:PID and
  the usb.ids label is stale. `heimdall detect` false-positives on the same
  VID:PID. Trust `adb devices` and the interface descriptor
  (`iInterface=ADB Interface`), never the lsusb label alone.

## 2. Source tree structure (where everything lives)

Local manifest: `manifests/m14x.xml` in this repo. Layout it produces:

| Path in source | Tree | Role |
|---|---|---|
| `device/samsung/m14x` | devhunter1 `android_device_samsung_m14x` (`lineage-23.2`) | Device config, overlays, fstab |
| `device/samsung/s5e8535-common` | devhunter1 `android_device_samsung_s5e8535-common` (`lineage-23.2`) | Shared platform config: BoardConfig, sepolicy, vintf, audio/IMS overlays |
| `vendor/samsung/m14x` | devhunter1 `android_vendor_samsung_m14x` | Device proprietary blobs |
| `vendor/samsung/s5e8535-common` | devhunter1 `android_vendor_samsung_s5e8535-common` (`lineage-24.0` branch) | Common proprietary blobs, `proprietary-files.txt` |
| `kernel/samsung/s5e8535` | devhunter1 `android_kernel_samsung_s5e8535` (`lineage-23.2`, base `906601a25962`) | Kernel 5.15.211 |
| `hardware/samsung` | devhunter1 `android_hardware_samsung` | Samsung HALs |
| `hardware/samsung_slsi*` | LineageOS + devhunter1 slsi trees (see manifest) | Exynos graphics/media/NFC/Wi-Fi HALs |
| `device/samsung_slsi/sepolicy` | devhunter1 | Platform sepolicy |

Local changes on top of those trees are in `patches/`:
`device_m14x.patch`, `device_s5e8535-common.patch` (audio 64-bit, IMS
overlays, sepolicy, vintf, fstab), `kernel_s5e8535.patch` (defconfig, MFC
watchdog). KernelSU is upstream, integrated in-kernel, not vendored here.

Build PC layout used here (reference): source, `out-zips/`, `gapps/`,
`logs/`, `notes/`, boot rollback backups, stock IMS extract — see BUILD.md.
Build host needs roughly 14 GiB RAM + a large swapfile (38 GB total swap
was used) and well over 100 GB disk for sync + first build.

**Build script trap (verified):** never pipe `lunch` through `tee`
(`lunch ... | tee log`). The pipe puts `lunch` in a subshell, its env vars
(`TARGET_RELEASE` etc.) never reach the main shell, and `mka bacon` fails
instantly with `No release config set for target`. Run `lunch` in the main
shell, log the build step instead.

## 3. Subsystem map — bug, cause, fix, what to integrate from day one

### 3.1 Boot / kernel / KernelSU
- Symptom chain on first builds: encryption/keymint-DAK loop → gatekeeper
  HAL → TEE session (see 3.2).
- KernelSU: integrated **in-kernel** (`drivers/kernelsu/`,
  `obj-$(CONFIG_KSU) += kernelsu/`, built `.config` verified
  `CONFIG_KSU=y`), not via `init_boot`. Root confirmed in KernelSU Manager
  on kernel `#43`. Verify `.config` before flashing; record boot image MD5.
- Kernel tweaks verified in that build: MGLRU
  (`CONFIG_LRU_GEN_ENABLED=y`), ZRAM default LZ4, TCP BBR default.
  Thermal protection left ON.
- Integrate from day one: in-kernel KernelSU if root is wanted, rollback
  copies of `boot`/`vendor_boot`/`dtbo` with MD5s, and a cache-clear module
  only if wanted (staged here, not installed — unverified).
- Verify: `uname -a`, `getprop sys.boot_completed`, KernelSU Manager root.

### 3.2 Encryption / keymint / gatekeeper / TEE — WORKAROUND, proper fix owed
- Symptom: bootloops at encryption/keymint, then gatekeeper, then TEE.
- Fix used: software gatekeeper + software keymint, `noenc` build line.
- Cost: fingerprint / lock-screen security not fully restored; do not trust
  the build with sensitive data. Real TEE fix is still owed.
- New ROM: decide on day one — either bring the real TEE/keymint path up
  properly, or consciously ship the same software workaround and label it.
  Do not discover this at first boot.

### 3.3 Zygote / 32-bit — zygote64-only
- Symptom: 32-bit graphics stack broke boot.
- Fix used: zygote64-only build. Cost: 32-bit-only apps do not run.
- New ROM: keep zygote64-only unless the 32-bit graphics stack is fixed and
  proven; document the app limitation in release notes.

### 3.4 RIL / mobile data — FIXED
- Symptom: booted, setup done, no signal/data, `rild` crash-looping.
- Cause: `libsec-ril.so` missing from vendor. First fix failed because
  Samsung `rild` ignores the `-l` library path flag.
- Fix: ship `libsec-ril.so` in vendor at its hardcoded path (rilfix2).
- Verified: Jio True5G NR_SA, data CONNECTED/VALIDATED, APN `jionet`.
- New ROM: check the blob is in the vendor image before first flash
  (`proprietary-files.txt` listing is not proof the blob was extracted).
- Verify: `dumpsys telephony.registry`, data state, real browsing on 5G.

### 3.5 IMS / VoLTE / VoNR / calls — BROKEN, fix in progress, UNVERIFIED
- Symptom: calls dial, never ring/connect, disconnect
  `Reason: 24, CONGESTION`; network falls back 5G → LTE during the attempt.
  The fallback is a symptom, not a network-mode setting (preferred mode
  already includes NR; airplane toggle restores NR_SA after a failed call).
- Log proof: `no ImsService available`, `isImsRegistered=false`, voice
  OUT_OF_SERVICE on NR, PS services only `[DATA,MMS]`,
  `persist.radio.is_vonr_enabled_1=false`.
- Cause: IMS entries existed in `proprietary-files.txt` but blobs were never
  extracted, so nothing entered the ROM.
- Full blob set a new ROM must integrate from day one (from stock `system/`):
  - `priv-app/imsservice/imsservice.apk` (`com.sec.imsservice`,
    `sharedUserId=android.uid.system` — must be signed to match the build's
    platform key)
  - `framework/imsmanager.jar`
  - `lib64/libsec-ims.so`
  - `lib64/libaresdns.so` (extra dependency found via `readelf`; easy to miss)
  - `libresampler_ims.so`
  - `bin/imsd` + `etc/init/imsd.rc`
  - `etc/permissions/privapp-permissions-com.sec.imsservice.xml`
  - `etc/permissions/imsmanager_library.xml`
  - Telephony overlay `config_ims_mmtel_package=com.sec.imsservice`
  - Framework overlay: VoLTE/VoWiFi available = true
  - VoNR property enablement, imsd sepolicy (domain, socket, binder/service
    access), and init loading of `imsd.rc` at boot
- What was tried: a KernelSU module (`f14-ims-fix` v1) with all of the above.
  Lessons, verified: (1) module `system/` overlay does not mount without a
  KernelSU metamodule (meta-overlayfs); (2) even after reinstalling after the
  metamodule, files mounted but the priv-app was not picked up by PMS scan
  and `imsd` had no init service/socket — module route is a dead end for IMS
  on this build. **Proper route: bake IMS into the ROM build** so the APK is
  scanned at boot and `imsd.rc` loads in init.
- Current state: a proper-build zip without imsd sepolicy was built and set
  aside as not-final; a final build with sepolicy was in progress at the
  time of writing. **IMS registration is unverified. Do not claim calls
  work until `isImsRegistered=true` and a real 5G call connects.**
- Verify: package `com.sec.imsservice` present, `imsd` process running,
  `cmd phone ims get-ims-service` non-empty, `isImsRegistered=true`,
  radio logcat free of `no ImsService available`, real outgoing + incoming
  call staying on NR/VoLTE.

### 3.6 Audio HAL / speaker / mic — FIXED (chain, all three links needed)
- Symptom: silent speaker, `AudioPolicyManager: 0x0`.
- Cause chain, in order:
  1. Audio service built 32-bit, stock is 64-bit → generic stub HAL loaded.
     Fix: `device/samsung/s5e8535-common/BoardConfigCommon.mk`:
     `$(call soong_config_set_bool,android_hardware_audio,run_64bit,true)`.
  2. `dlopen failed: cannot locate symbol "SecRilSetPTTjackState"` — shipped
     `libaudio-ril.so` was an 18,536 B shim missing `SecRilSetPTTjackState`,
     `SecRilSetPTTmode`, `SecRilSetIpcCmd`; stock is 32,096 B with all three.
  3. `get_audio_route` missing — AOSP `libaudioroute.so` shipped instead of
     Samsung's `vendor/lib64/vndk/` version. Stock `libtinyalsa.so` also
     needed.
- Fix used: vendor image with 64-bit audio service + `f14-speaker-fix`
  KernelSU module bind-mounting stock `libaudio-ril.so`, `libaudioroute.so`,
  `libtinyalsa.so`, restarting audioserver. A new ROM should bake the stock
  libs into vendor instead of relying on the module.
- Verified: `Loaded primary audio interface, handle 10`, Speaker output,
  sound audible by hand, bind-mounts persist after reboot. Microphone
  verified working in video recording by hand test (earlier zeros were from
  the same HAL failure).
- Verify: logcat HAL load line, `dumpsys media.audio_policy`, play sound,
  record video with voice and play it back.

### 3.7 Camera — VERIFIED by hand
- Was: 0 camera devices; Cam0 `setInput EINVAL` / SIGSEGV crash.
- Fix: vendor image iterations (audiofix3/4) brought enumeration to
  3 devices.
- Verified by hand: front + back photo and video, files save to gallery,
  video plays back, mic audio present in video. Quality described as decent.
- New ROM: keep the same vendor camera blobs/HAL config; re-run the same
  hand test (front/back, photo/video, gallery save + playback) after first
  boot — enumeration alone is not proof.

### 3.8 Face unlock / fingerprint
- Face unlock: missing, no HAL/service in build. Unverified/absent.
- Fingerprint: tied to the software gatekeeper/keymint workaround (3.2);
  not fully restored. A new ROM must either fix TEE properly or state both
  limitations up front.

### 3.9 GApps
- MindTheGapps 16.0.0 arm64, flashed **after** the ROM zip and **before
  first boot**, never inside the zip. "Install anyway" on signature failure.
- New ROM (incl. Pixel-style): same order unless GApps are baked in by that
  ROM's own design; if baked in, re-verify setup wizard + Play Store sign-in
  on a clean flash.

### 3.10 App integrity blocks (WhatsApp / Snapchat) — status only, no bypass
- Official WhatsApp registration was failing ("number not verified");
  Snapchat reports device blocked (support code SS06). These are
  integrity/device-trust blocks on an unlocked custom ROM.
- No Play Integrity spoofing, signature imitation, or bypass is used or
  provided in this project. Legitimate routes only: app support appeal, or
  stock firmware + locked bootloader (which the owner declined).
- New ROM: expect the same blocks; record exact error text on the new build
  instead of assuming. Do not promise these apps will register.

### 3.11 Stability / MFC watchdog
- One unexplained reboot traced to a video-codec (MFC) hang; watchdog reset
  the phone. Panic path disabled in kernel
  (`drivers/media/platform/exynos/mfc/*`, see kernel patch).
- Long-uptime stability still being confirmed. New ROM: keep the patch,
  monitor uptime and `last_kmsg`/pstore after any reboot.

### 3.12 Performance / overclock / thermals — NOT DONE, by design
- CPU/GPU frequency-voltage is controlled by ACPM firmware (fvmap); kernel
  DTS has no OPP table (`opp-hz` count = 0). A kernel "overclock" would be
  fake and unsafe. Real OC needs ACPM/ECT fvmap work and separate approval.
- Thermals: protection left ON in all builds. Keep it that way.
- Verified safe perf items: MGLRU, ZRAM LZ4, TCP BBR (3.1).

### 3.13 Recovery / flashing behaviour
- Lineage recovery, manual sideload, ADB unauthorized in recovery,
  MindTheGapps "Install anyway", fastbootd for vendor/boot, lsusb
  Download-mode false label (section 1). A new ROM must ship a recovery that
  can sideload its own zip, or document the exact alternative.

## 4. Artifact chain map (current phone state is a chain, not one zip)

Flash order as tested. Skipping a link reproduces an older broken state.

| # | Artifact | Target | MD5 | State |
|---|---|---|---|---|
| 1 | `lineage-23.2-20261222-UNOFFICIAL-m14x-noenc-swgk-zygote64-tee-swkeymint-audiofix.zip` | Recovery sideload | `24e5d64bab4ea658427806c853e405c4` | Base ROM, boots, 5G data |
| 2 | MindTheGapps 16.0.0 arm64 (separate download, not in repo) | Recovery sideload, after ROM, before first boot | — | Google services |
| 3 | `vendor-audiofix4.img` | Logical `vendor`, fastbootd | `747c61caccd0689d0105b32d36fe5413` | 64-bit audio service, camera 3 devices |
| 4 | `boot-ksu-perf-20261223.img` | `boot`, fastbootd | `28aca217e6debdfd4e7daa711264b216` | KernelSU in-kernel, root verified |
| 5 | `f14-speaker-fix-ksu-v1.zip` | KernelSU module | `cb9b5cb6dccc36c738aeb6c55f3ca731` | Speaker verified audible |
| 6 | `f14-ims-fix-ksu-v1.zip` | KernelSU module (needs meta-overlayfs first) | `dd1653fab83a87f0ad7d1ccd3fdbb8bf` | Experimental; IMS **not** registered |
| 7 | `cache-clear-24h-ksu-module.zip` | KernelSU module | — | Staged only, not installed |

Binaries are GitHub Release assets, not git content. Samsung/Google
proprietary binaries are never committed; extract from your own stock
firmware. A future proper IMS build is expected to collapse links 1+3+6
(and ideally 5) into the ROM zip itself — until that build is flashed and
verified, the chain above is the truth.

## 5. New ROM checklist — integrate from day one, in order

1. **Trees + manifest**: start from `manifests/m14x.xml`; apply `patches/`
   or port their changes into the new ROM's device/common trees.
2. **Blobs actually extracted**, not just listed: verify every
   `proprietary-files.txt` entry exists in the vendor output, especially
   `libsec-ril.so` (3.4) and the full IMS set (3.5) from stock `system/`.
3. **Boot decisions up front**: encryption/keymint/TEE route (3.2),
   zygote64-only (3.3), vbmeta/bootloader state (section 1).
4. **Audio**: 64-bit audio service flag + stock `libaudio-ril.so`,
   `libaudioroute.so`, `libtinyalsa.so` baked into vendor (3.6).
5. **IMS baked in**: priv-app + jar + libs + `imsd` + rc + permissions +
   overlays + VoNR prop + sepolicy, all in the build, never as a module (3.5).
6. **Kernel**: `android13-5.15` base, MFC watchdog patch, MGLRU/ZRAM-LZ4/
   BBR if wanted, KernelSU in-kernel if root is wanted, thermals ON, no
   fake overclock (3.1, 3.11, 3.12).
7. **Camera**: same vendor blobs/config that gave 3 devices (3.7).
8. **GApps order**: after ROM, before first boot, unless baked in (3.9).
9. **Recovery**: must sideload the ROM zip; document manual steps (3.13).
10. **Rollback ready before first flash**: stock firmware, `boot`/
    `vendor_boot`/`dtbo` backups with MD5s, data backup.
11. **First-boot verification, in this order**: boot_completed → 5G data →
    speaker sound → mic (video) → camera front/back photo+video + gallery →
    IMS registered + real call on 5G → Play Store/YouTube → WhatsApp exact
    error text → uptime watch. Log proof for each failure, fix from logs,
    one fix at a time, test via ADB before building a new image.
12. **Release honesty**: label WIP, list broken items (calls until proven,
    face unlock, fingerprint/TEE, 32-bit apps, WhatsApp/Snapchat blocks),
    never claim a fix that was only built, not verified on device.

### Pixel-style (or any other base) ROM — what carries over
- **Reuses as-is**: device/common/kernel trees, manifest structure, blob
  list + extraction paths, audio chain, IMS blob set + overlays + sepolicy
  needs, kernel patches, partition/flash/recovery facts, this checklist.
- **Must re-check on the new base**: framework overlay names/values
  (VoLTE/VoWiFi, `config_ims_mmtel_package`), priv-app signing vs the new
  platform key, sepolicy contexts vs the new base's policy, GApps baked-in
  vs separate, setup wizard + integrity behaviour, and every item in
  section 3 marked unverified. A different base does not fix IMS, TEE, or
  app blocks by itself.

## 6. Verified vs unverified (single source of truth)

**Verified on device:** boot + setup; Jio 5G data; speaker audible (persists
after reboot); mic in video; camera front/back photo+video, gallery save +
playback; KernelSU root; fastbootd vendor/boot flashing without wipe;
recovery sideload flow; module overlay needs metamodule; IMS module route
does not register IMS.

**Unverified / open:** IMS registration and voice calls (proper build in
progress); real TEE/keymint + fingerprint; face unlock; encryption;
32-bit apps (known broken by design); WhatsApp registration; Snapchat
device block; long-uptime stability; cache-clear module; exact vbmeta flag
state; CPU/GPU overclock (not attempted, ACPM-blocked).

Update this file whenever an item moves between the two lists, with the log
or hand-test proof that moved it.
