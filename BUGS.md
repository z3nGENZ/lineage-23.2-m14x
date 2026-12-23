# Bugs — point-wise, with log proof and root cause

Device: Samsung Galaxy F14 5G `SM-E146B` (m14x, Exynos 1330), LineageOS 23.2 /
Android 16, kernel `5.15.211-android13-8`. Order is roughly the order they were
hit. "Fixed" means verified on the real device, not just built.

## 1. Encryption / keymint bootloop — worked around, proper fix owed
- Symptom: first builds looped at encryption / keymint-DAK, then gatekeeper HAL,
  then TEE session.
- Fix used: software gatekeeper + software keymint, `noenc` build line.
- Cost: fingerprint / lock-screen security is not fully restored; real TEE fix
  still owed. Do not store sensitive data on this build.

## 2. 32-bit graphics / apps — zygote64-only
- Symptom: 32-bit graphics stack broke boot.
- Fix used: zygote64-only build.
- Cost: 32-bit-only apps will not run.

## 3. No network at all — missing `libsec-ril.so` — FIXED (rilfix2)
- Symptom: booted, setup done, but no signal/data; `rild` crash-looping.
- Cause: `libsec-ril.so` missing from vendor. First rilfix did not take effect
  because Samsung `rild` ignores the `-l` library path flag.
- Fix: ship `libsec-ril.so` in vendor at its hardcoded path (rilfix2 zip,
  MD5 `45d617b877744db453f2f9a78242c514`).
- Verified: Jio True5G NR_SA, data CONNECTED, APN `jionet`.

## 4. Speaker silent — Samsung audio HAL never loaded — FIXED (chain)
- Symptom: no speaker output; `AudioPolicyManager: 0x0`.
- Cause chain, found one log line at a time:
  1. Built audio service was 32-bit, stock is 64-bit, so it loaded the generic
     stub `/vendor/lib/hw/audio.primary.default.so`.
     Fix: `device/samsung/s5e8535-common/BoardConfigCommon.mk` —
     `$(call soong_config_set_bool,android_hardware_audio,run_64bit,true)`
     (vendor-audiofix4).
  2. Then: `dlopen failed: cannot locate symbol "SecRilSetPTTjackState"
     referenced by "/vendor/lib64/hw/audio.primary.s5e8535.so"`.
     The shipped `libaudio-ril.so` was an 18,536 B shim missing
     `SecRilSetPTTjackState`, `SecRilSetPTTmode`, `SecRilSetIpcCmd`;
     stock is 32,096 B with all three.
  3. Next missing symbol: `get_audio_route` — AOSP `libaudioroute.so` was
     shipped instead of Samsung's `vendor/lib64/vndk/` version.
- Fix: `f14-speaker-fix` KernelSU module bind-mounts stock `libaudio-ril.so`,
  `libaudioroute.so`, `libtinyalsa.so` and restarts audioserver.
- Verified: `Loaded primary audio interface, handle 10`, speaker output
  `0x2 SPEAKER`, frames written rising; sound confirmed audible by hand.
  Bind-mounts also present after a reboot; re-confirm by ear after each flash.

## 5. Microphone — UNVERIFIED after speaker fix
- Earlier the mic returned zeros, probably from the same HAL failure.
- Needs a hand/log test now that the primary HAL loads.

## 6. Camera — devices enumerate, capture UNVERIFIED
- Was: 0 camera devices. After vendor-audiofix3/4: 3 devices.
- Earlier crash: Cam0 `setInput EINVAL` / SIGSEGV.
- Needs: real photo capture test by hand.

## 7. Voice calls / VoLTE / VoNR — BROKEN, IMS missing
- Symptom: call dials, never rings/connects, disconnects with
  `DisconnectCause ERROR / Network busy / Reason: 24, CONGESTION`;
  network falls back 5G → LTE during the attempt and stays unregistered.
- Log proof:
  - `registerMmTelCapabilityCallback: registration failed, no ImsService available`
  - `ImsManagerIM [1]: ImsService not up yet - timeout waiting for connection`
  - `isImsRegistered =false`, `getImsRegistrationTechnology =-1`
  - Voice `OUT_OF_SERVICE` on NR, PS services only `[DATA,MMS]`, no VOICE
  - `persist.radio.is_vonr_enabled_1=false`
- Cause: Samsung IMS stack was listed in `proprietary-files.txt` but the blobs
  were never extracted, so they never entered the ROM. Missing on device:
  - `priv-app/imsservice/imsservice.apk` (`com.sec.imsservice`)
  - `framework/imsmanager.jar`
  - `lib64/libsec-ims.so`
  - `bin/imsd` (+ `etc/init/imsd.rc`)
  - `etc/permissions/privapp-permissions-com.sec.imsservice.xml`
  - `etc/permissions/imsmanager_library.xml`
  - Extra dependency found by `readelf`: `libaresdns.so` (also missing),
    plus `libresampler_ims.so`.
- Note: stock `E146BXXSEDZI1` has **no `system_ext` partition**; IMS lives in
  the `system` partition (`system/priv-app/imsservice/...`). Extract from
  AP → `super.img` → `system.img` (EROFS). See `scripts/extract-libaresdns.sh`.
- Fix attempt: `f14-ims-fix` v1 KernelSU module (APK re-signed with the build's
  platform test key because of `sharedUserId=android.uid.system`, Telephony
  overlay `config_ims_mmtel_package=com.sec.imsservice`, framework overlay
  VoLTE/VoWiFi available=true, `service.sh` sets VoNR prop and starts `imsd`).
- Current blocker: module `system/` overlay does not mount without a KernelSU
  metamodule (meta-overlayfs). IMS is still **not registered** as of
  2026-12-23. Next: install meta-overlayfs, reboot, verify
  `com.sec.imsservice` package, `imsd` process, `isImsRegistered=true`,
  then a real call on 5G. SELinux denials, if any, fix from `avc` logs.
- The 5G → LTE drop during calls is a symptom of missing IMS, not a network
  setting. Preferred network mode already includes NR. Airplane-mode toggle
  brings NR_SA back after a failed call.

## 8. Face unlock — MISSING
- No face unlock HAL/service in the build yet.

## 9. WhatsApp registration — FAILING, exact error TBD
- Official WhatsApp registration does not complete on this build.
- No Play Integrity spoofing / signature imitation is used or provided.
- Next: record the exact error on the current build.

## 10. Unexplained reboot — codec watchdog, monitoring
- One reboot traced to a video-codec MFC hang whose watchdog reset the phone.
- Panic path disabled in kernel (`drivers/media/platform/exynos/mfc/*`,
  see `patches/kernel_s5e8535.patch`). Long-uptime confirmation pending.

## 11. CPU/GPU overclock — NOT DONE, by design
- Exynos s5e8535 CPU/GPU frequency-voltage is controlled by ACPM firmware
  (fvmap); kernel DTS has no OPP table (`opp-hz` count = 0).
- A kernel-side "overclock" would be fake; wrong voltage risks heat/brick.
- Real OC would need ACPM/ECT fvmap work. Thermal protection stays ON.

## 12. Recovery behaviour to know before flashing
- Recovery is Lineage recovery (not TWRP/stock).
- Sideload needs manual: Apply update → Apply from ADB.
- MindTheGapps needs "Install anyway" after signature verification fails.
- ADB is unauthorized in recovery; you cannot drive sideload/reboot remotely.
- `lsusb` labels this phone `04e8:685d ... (Download mode)` even when booted:
  that is a stale usb.ids label for Samsung's VID:PID, which Lineage's
  adb-only USB gadget reuses. Check the interface descriptor
  (`iInterface=ADB Interface`) and `adb devices`, not the lsusb label.
  `heimdall detect` also false-positives on the VID:PID alone.
