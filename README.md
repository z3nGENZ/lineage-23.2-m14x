# LineageOS 23.2 for Samsung Galaxy F14 5G (m14x) — Unofficial WIP

Unofficial LineageOS 23.2 / Android 16 bring-up for the Samsung Galaxy F14 5G
(`SM-E146B`, codename `m14x`, Exynos 1330 / s5e8535), built and tested on a real
device in December 2026.

> **Status: WORK IN PROGRESS — not a daily-driver release yet.**
> It boots, setup completes, and 5G mobile data works, but voice calls / VoLTE /
> VoNR do not work yet (IMS is not registering), and several other bugs below are
> still open. Flash at your own risk, only on `SM-E146B`, with a full stock
> firmware backup ready. Never lock the bootloader on this build.

This is a device-specific LineageOS build, **not a GSI**.

## Point-wise status

### Working (verified on device)
- Boots LineageOS 23.2 / Android 16, setup wizard completes.
- Jio True5G: NR_SA registration, 5G signal, mobile data `CONNECTED` / `VALIDATED`
  (APN `jionet`), after the `libsec-ril.so` fix (rilfix2).
- MindTheGapps 16.0.0 arm64, flashed separately after the ROM, before first boot
  (GApps are **not** inside the ROM zip).
- Speaker output: audible after the Samsung audio HAL fix chain (64-bit audio
  service + stock `libaudio-ril.so` / `libaudioroute.so` / `libtinyalsa.so`
  bind-mount module). `AudioPolicyManager` loads, primary HAL handle 10,
  output device `SPEAKER`.
- Camera HAL enumerates 3 camera devices after vendor-audiofix3/4.
  Hand-verified: front + back photo and video, gallery save + playback,
  microphone audio present in video.
- Custom kernel `5.15.211-android13-8 #43` with KernelSU built into the kernel
  (not init_boot), root confirmed in KernelSU Manager.
- Kernel tweaks: MGLRU (`CONFIG_LRU_GEN_ENABLED=y`), ZRAM default LZ4,
  TCP BBR default. Thermal protection left ON.

### Broken / not working yet
- **Voice calls**: do not connect. No IMS service registers
  (`isImsRegistered=false`, `no ImsService available`), so no VoLTE/VoNR.
  A call attempt falls back NR → LTE and still fails.
- **IMS fix module** (`f14-ims-fix` v1): built and installed, but its files do
  not mount without a KernelSU metamodule (meta-overlayfs). Registration is
  **not** verified yet.
- **Face unlock**: missing.
- **Fingerprint / lock-screen security**: software gatekeeper + software
  keymint are used; the real TEE path is not restored yet.
- **Encryption**: this build line is `noenc` — do not trust it with sensitive
  data.
- **32-bit apps**: do not run (zygote64-only build).
- **WhatsApp**: official registration was failing; exact current error still
  needs to be recorded. No spoofing/bypass is used or provided.
- **CPU/GPU overclock**: NOT applied. On s5e8535 the frequency/voltage tables
  live in ACPM firmware (fvmap); the kernel DTS has no OPP table, so a kernel
  overclock would be fake and unsafe.
- One unexplained reboot was traced to a video-codec (MFC) watchdog hang; the
  panic path was disabled, long-uptime stability is still being confirmed.

Full list with causes: [BUGS.md](BUGS.md)

## Porting map — building a new ROM for this phone

**🌐 Live website: https://z3ngenz.github.io/lineage-23.2-m14x/** —
open the F14 Porting Map in your browser (timeline, partition map, flash
chain, verified vs broken). Source: [`docs/index.html`](docs/index.html).

[PORTING-MAP.md](PORTING-MAP.md) is the full map: device/partition structure,
source tree layout, every subsystem bug with root cause and fix, what to
integrate from day one in a new ROM (Lineage, Pixel-style, or any other base),
the artifact chain and flash order, and verified vs unverified status.
Read it before starting a new build so the same bugs do not come back.

## Artifacts (what was actually built)

The current phone state is a **chain** of artifacts, not one zip. Flashing only
the ROM zip reproduces the older state (broken speaker, no KernelSU kernel).

| # | Artifact | Size | MD5 | State |
|---|----------|------|-----|-------|
| 1 | `lineage-23.2-20261222-UNOFFICIAL-m14x-noenc-swgk-zygote64-tee-swkeymint-audiofix.zip` | ~1.2 GB | `24e5d64bab4ea658427806c853e405c4` | Base ROM, boots, 5G data |
| 2 | `vendor-audiofix4.img` | 176,340,992 B | `747c61caccd0689d0105b32d36fe5413` | Logical `vendor` in fastbootd; 64-bit audio service |
| 3 | `boot-ksu-perf-20261223.img` | 64 MB | `28aca217e6debdfd4e7daa711264b216` | `boot` partition; KernelSU in-kernel |
| 4 | `f14-speaker-fix-ksu-v1.zip` | 45 KB | `cb9b5cb6dccc36c738aeb6c55f3ca731` | KernelSU module; speaker verified audible |
| 5 | `f14-ims-fix-ksu-v1.zip` | 12 MB | `dd1653fab83a87f0ad7d1ccd3fdbb8bf` | Experimental; needs meta-overlayfs; IMS not yet registered |
| 6 | `cache-clear-24h-ksu-module.zip` | 520 B | — | Staged only, not installed |

Binary artifacts (ROM zip / images / modules) are distributed as GitHub
**Release** assets, not committed to git. If a release asset is missing, it has
not been uploaded yet — build from source using [BUILD.md](BUILD.md).
Samsung/Google proprietary binaries are not committed to this repository;
extract blobs from your own stock firmware (see `proprietary-files.txt` in the
device tree and `scripts/extract-libaresdns.sh`).

## Repo layout (files & folders)

- `README.md` — this file: status, artifacts, warnings.
- `docs/index.html` — F14 Porting Map website, live at
  https://z3ngenz.github.io/lineage-23.2-m14x/
- `PORTING-MAP.md` — full porting map for building any new ROM for m14x:
  structure, subsystem fixes, day-one checklist, verified vs unverified.
- `BUGS.md` — point-wise bug list: symptom, log proof, root cause, fix, state.
- `BUILD.md` — point-wise build + flash steps and exact commands.
- `manifests/m14x.xml` — local manifest used for the source sync.
- `patches/device_m14x.patch` — local changes in `device/samsung/m14x`.
- `patches/device_s5e8535-common.patch` — local changes in
  `device/samsung/s5e8535-common` (audio, IMS overlay, sepolicy, vintf, fstab).
- `patches/kernel_s5e8535.patch` — tracked local kernel changes
  (defconfig, MFC watchdog). KernelSU itself is upstream and not vendored here.
- `scripts/` — the exact build/flash/module scripts used on the build PC,
  with device serials and local paths replaced by placeholders.

## Source trees used

- Device: `devhunter1/android_device_samsung_m14x` (`lineage-23.2`)
- Common: `devhunter1/android_device_samsung_s5e8535-common` (`lineage-23.2`)
- Vendor: `devhunter1/android_vendor_samsung_m14x`,
  `devhunter1/android_vendor_samsung_s5e8535-common` (`lineage-24.0`)
- Kernel: `devhunter1/android_kernel_samsung_s5e8535` (`lineage-23.2`,
  base commit `906601a25962`, version 5.15.211)
- Hardware: `devhunter1/android_hardware_samsung` + LineageOS
  `hardware/samsung_slsi*` trees (see `manifests/m14x.xml`)
- Stock firmware blobs: `SM-E146B` INS `E146BXXSEDZI1` (Android 15)

## Credits

- LineageOS project and the devhunter1 m14x/s5e8535 trees this is built on.
- KernelSU (in-kernel integration).
- MindTheGapps (flashed separately by the user).

## License / disclaimer

Scripts and patches in this repo are provided as-is for research and
development. LineageOS, Android, Samsung, and Google components remain under
their own licenses. This is not affiliated with Samsung, Google, or LineageOS.
You are responsible for your device; keep a stock firmware rollback ready.
