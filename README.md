# Linux on the Dell Pro Max 18 Plus (MB18250)

Notes from running Fedora on one MB18250: what works, what needed fixing, and how to
undo each fix.

> Unofficial. Not affiliated with or endorsed by Dell or the Fedora Project.

> [!TIP]
> Dell officially supports this laptop with its OEM version of Ubuntu 24.04 LTS. If you do
> not mind which distribution you use, that is the easiest choice. This repository is for
> everyone else.

## Installation

> [!IMPORTANT]
> Before installing Fedora 45, set the storage mode in the BIOS setup to **AHCI/NVMe**. With
> **RAID On** (Intel RST with VMD), the installer does not see any SSD.

The setting is called **SATA/NVMe Operation**. You may need to turn on
**Advanced Setup** in the top left of the BIOS setup to see this option.

**If Windows is already installed** with RAID On, it may fail to boot after switching to
AHCI/NVMe, with `INACCESSIBLE_BOOT_DEVICE` (0x7B). This was not tested, because this laptop
has no Windows. If it happens, switching back should make it boot again. **Always have your
BitLocker recovery key ready before touching storage / firmware / booting settings.**

With AHCI/NVMe, nothing else special is needed. Fedora Workstation installed normally and
booted straight away, with no workarounds. The rest of this repository is about what comes
after.

### Why RAID On does not work

The Fedora 45 Workstation image has kernel 7.2.11, which cannot set up this laptop's VMD
controller (`8086:ad0b`), so the SSDs behind it never appear:

```
vmd 0000:00:0e.0: Unknown Bus Offset Setting (3)
```

Newer kernels can. This laptop's own Fedora was installed with AHCI/NVMe. Now on Fedora 45
with kernel 7.3.9, it also boots after switching to RAID On, without rebuilding the
initramfs. Even so, AHCI/NVMe is the safer choice: with RAID On, the Fedora 45 image cannot
be used to repair the system, and older kernels in the boot menu may not find the SSDs
either.

The power figures in this repository were all measured with AHCI/NVMe.

## Test machine

**Ownership**: I currently have this device

| | |
|---|---|
| CPU | Intel Core Ultra 7 265HX |
| Memory | 128 GB DDR5, 6400 MT/s, one removable CAMM2 module, non-ECC |
| GPUs | Intel (drives the internal display) + NVIDIA RTX PRO 5000 Blackwell Laptop, 24 GB |
| Display | 18-inch LCD, 2560x1600, 120 Hz, non-touch, with IR camera |
| Palm rest | Fingerprint reader, smart card, NFC (ControlVault 3 Plus) |
| Battery | 6-cell, 96 Wh, Long Life Cycle (LCL) |
| Charger | 280 W USB-C |
| BIOS | 2.5.0 (2026-01-26), Secure Boot enabled |
| OS | Fedora Workstation 45, kernel 7.3.9, GNOME 51 on Wayland |
| NVIDIA driver | 620.85.02 (open kernel module) from RPM Fusion |

Last checked: 2026-12-21. Other configurations and versions may behave differently.

## Hardware status

As of Fedora 45.

| | Meaning |
|---|---|
| ✅ | Works out of the box |
| ✳️ | Works, but worth a look, for example something to optimise |
| ☑️ | Works after extra steps, such as installing a driver or running a script |
| ❗ | Works, but with a problem that affects use |
| **⚠️** | **Needs action from the user to avoid a problem** |
| 🔄 | Work in progress by us |
| ❌ | Does not work, or no solution found yet |
| ❓ | Unknown or not tested |

| Hardware | ID | Status | Notes |
|---|---|---|---|
| Intel graphics | `8086:7d67` | ✅ Works | `i915` |
| Internal display, 120 Hz with PSR2 | | ✅ Works | [No setup needed](docs/power.md#display-psr2) |
| NVIDIA graphics | `10de:2c38` | ☑️ Works with the RPM Fusion driver | [Driver, and a fix for slow app startup](docs/nvidia.md). Basic rendering also works [without it](docs/nvidia.md#without-the-nvidia-driver) |
| Wi-Fi 7 (Intel BE200) | `8086:272b` | ✅ Works | `iwlwifi` |
| Ethernet (Intel I226-LM) | `8086:125b` | ❓ Worked with default settings, not retested with a cable since; dropped off once | [Power saving change](docs/power.md#ethernet) |
| 5G modem (DW5934e) | `105b:e11d` | ❗ Works with extra software, but sometimes drops off until a reboot | [Setup and known problem](docs/wwan.md) |
| Smart card | `0a5c:5865` | ✳️ Works | [By default its service keeps the CPU out of deep idle states and wastes power; fix included](docs/power.md#smart-card-service) |
| NFC | `0a5c:5865` | ☑️ Works with Broadcom's service | [Setup, and where to hold the card](docs/nfc.md). Only run by hand so far, not installed |
| **Fingerprint reader** | **`0a5c:5865`** | **⚠️ Works with a third-party driver, which updates the chip's firmware by itself** | **[Install it with the scripts, not as the repository describes; SELinux fix and update guard included](docs/fingerprint.md)** |
| Suspend (s2idle) | | ✳️ Works, with high drain | [Loses about 24% of the battery per day](docs/power.md#suspend) (about 1 W) |
| Webcam | `0bda:558c` | ✅ Works | Privacy light and physical shutter |
| IR camera | `0bda:558c` | ✅ Works | Also blocked by the shutter |
| Speakers, microphone | | ✅ Works | |
| 3.5 mm jack | | ✅ Works | Tested with headphones, not with a headset microphone |
| Bluetooth | | ✅ Works | |
| Keyboard, touchpad | | ✅ Works | |
| Thunderbolt, DisplayPort over USB-C | | ✅ Works | |
| Battery status and charging | | ✅ Works | Charge limits can be set |
| Ambient light sensor | | ✅ Works | Did not work on Fedora 43 |
| Presence sensor | | ✅ Works | GNOME does not use it. Detects nobody while the camera shutter is closed |
| SD card reader | `10ec:5264` | ✅ Works | Spring-loaded slot, the card sticks out about 1 mm |
| HDMI | | ❓ Not tested | |
| NPU | `8086:ad1d` | ❓ Not tested | `intel_vpu` loads its firmware |

## Guides

- [Power use](docs/power.md): cut idle power from about 21 W to 14 W
- [NVIDIA](docs/nvidia.md): 3-second app startup, running apps on the NVIDIA GPU, driver updates, CUDA
- [5G modem](docs/wwan.md): unlocking it, modem disappearing, slow shutdown
- [Fingerprint reader](docs/fingerprint.md): third-party driver, firmware update, SELinux fix and update guard
- [NFC](docs/nfc.md): turning it on, and where to hold the card
- [Flatpak password prompt after suspend](docs/flatpak-prompt.md)

## Optional tweaks

Not fixes, just preferences:

- [Boot screen size](docs/tweaks.md#boot-screen-size-plymouth): very small by default, very
  large at 2x, nothing in between

## Licence

[MIT](LICENSE)
