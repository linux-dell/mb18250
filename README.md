# Linux on the Dell Pro Max 18 Plus (MB18250)

> Unofficial. Not affiliated with or endorsed by Dell or the Fedora Project.

> [!TIP]
> Dell supports this laptop with its OEM Ubuntu 24.04 LTS image, available from
> [Dell's official website](https://www.dell.com/support/product-details/en-au/product/dell-pro-max-mb18250-laptop/drivers). **If you use the official image, you likely do not
> need this repository.**

## Official support

| | | | |
|---|---|---|---|
| Ubuntu | Certified | Core Ultra 5 245HX, 128 GB, Intel graphics only | [202505-36751](https://ubuntu.com/certified/202505-36751) |
| | | Core Ultra 7 265HX, 32 GB, NVIDIA GPU (`10de:2d39`) | [202505-36752](https://ubuntu.com/certified/202505-36752) |
| | | Core Ultra 9 285HX, 64 GB, NVIDIA GPU (`10de:2c39`) | [202505-36753](https://ubuntu.com/certified/202505-36753) |
| | | Core Ultra 7 265HX, Intel graphics only | [202605-38796](https://ubuntu.com/certified/202605-38796) |
| RHEL | Certified | RHEL 9.6 – 9.x | [284327](https://catalog.redhat.com/hardware/system/detail/284327) |

## Test machine

**Ownership**: I currently have this device

| | |
|---|---|
| CPU | Intel Core Ultra 7 265HX |
| Memory | 128 GB DDR5, 6400 MT/s, one removable CAMM2 module, non-ECC |
| Storage | KIOXIA XG10d 512 GB (factory) + Crucial T500 4 TB (added), both PCIe 4.0 x4. Four M.2 slots: two on the CPU, PCIe 5.0 x4, both in use; two on the chipset, empty and untested |
| GPUs | Intel (drives the internal display) + NVIDIA RTX PRO 5000 Blackwell Laptop, 24 GB |
| Display | 18-inch LCD, 2560x1600, 120 Hz, non-touch |
| Camera | With IR, privacy light and physical shutter |
| Palm rest | Fingerprint reader, smart card and NFC reader (Broadcom ControlVault 3 Plus) |
| 5G modem | Dell DW5934e (Foxconn) |
| Battery | 6-cell, 96 Wh, Long Life Cycle (LCL) |
| Charger | 280 W USB-C |
| BIOS | 2.5.0 (2026-01-26), Secure Boot enabled |
| OS | Fedora Workstation 45, kernel 7.3.9, GNOME 51 on Wayland |
| NVIDIA driver | 620.85.02 (open kernel module) from RPM Fusion |

Last checked: 2026-12-21. Other configurations and versions may behave differently.

> [!NOTE]
> The tests use Fedora, but this repository prefers solutions that work on any
> distribution.

## OS installation

Fedora 45 Workstation only installs in AHCI/NVMe mode.

> [!TIP]
> See
> [firmware-setup](https://github.com/linux-dell/firmware-setup#storage-mode-satanvme-operation)
> for details, **especially if Windows is installed**.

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
| ➖ | Not supported / not applicable |

| Hardware | ID | Status | Notes |
|---|---|---|---|
| Intel graphics | `8086:7d67` | ✅ | `i915` |
| NVIDIA graphics | `10de:2c38` | ☑️ | Needs [NVIDIA's driver](#nvidia-fedoras-own-driver-is-slow), and [one setting so apps do not open slowly](#nvidia-apps-take-3-seconds-to-open) |
| Power modes | | ✅ | Balanced and Performance tested, Power Saver not |
| Internal display, 120 Hz with PSR2 | | ✅ | [No setup needed](docs/power.md#display-psr2) |
| Ambient light sensor | | ✅ | Automatic screen brightness in GNOME |
| Wi-Fi 7 (Intel BE200) | `8086:272b` | ✅ | `iwlwifi` |
| Bluetooth | | ✅ | |
| 5G modem (DW5934e) | `105b:e11d` | ❗ 🔄 | Needs an [unlock script](#5g-modem-locked). [Sometimes drops off until a restart](#5g-modem-drops-off-until-a-restart). [Slow shutdown](#5g-modem-shutting-down-takes-45-seconds) |
| Suspend (s2idle) | | ✳️ | [About 24% of the battery per day](#suspend-high-battery-drain) (about 1 W). [Wakes up by itself with the lid open; fix included](#suspend-wakes-up-by-itself-with-the-lid-open) |
| Webcam | `0bda:558c` | ✅ | Privacy light and physical shutter |
| IR camera | `0bda:558c` | ✅ | Also blocked by the shutter |
| Presence sensor | | ✅ | GNOME does not use it. Detects nobody while the camera shutter is closed |
| Speakers, microphone | | ✅ | |
| 3.5 mm jack | | ✳️ | Headphones and TRRS headsets work. TRS microphones need a manual setup. See [Audio](docs/audio.md#trs-microphone) |
| Keyboard, touchpad | | ✳️ | GNOME Calculator ignores the CE and ± keys. See [Keyboard](docs/keyboard.md#calculator-keys) |
| Battery status and charging | | ✅ | |
| Charging limits | | ✅ | GNOME's Preserve Battery Health works. A BIOS admin password blocks it. See [Charging limits](docs/power.md#charging-limits) |
| USB-A | | ✅ | |
| Thunderbolt, DisplayPort over USB-C | | ✅ | |
| HDMI | | ❓ | |
| SD card reader | `10ec:5264` | ✅ | Spring-loaded slot, the card sticks out about 1 mm |
| Ethernet (Intel I226-LM) | `8086:125b` | ❓ | Worked once, not retested with a cable. [Power saving change](docs/power.md#ethernet) |
| Smart card | `0a5c:5865` | ✳️ | [Its service wastes power; fix included](#smart-card-wastes-power) |
| NFC | `0a5c:5865` | ☑️ 🔄 | [Needs Broadcom's service](#nfc-does-not-see-cards) |
| **Fingerprint reader** | **`0a5c:5865`** | **⚠️** 🔄 | **Needs a [third-party driver](#fingerprint-reader-no-driver-in-fedora), which [updates the chip's firmware by itself](#fingerprint-reader-firmware-updates-by-itself)** |
| **NPU** | `8086:ad1d` | **⚠️ Privacy warning** | **[See below](#npu)** |

## AI capability

See [benchmark](docs/npu.md#inference).

## Known issues

### NVIDIA: Fedora's own driver is slow

**Problem:** Fedora's own driver (`nouveau`) runs the GPU, but is up to 2.5 times slower than
NVIDIA's driver in most tests, and has no CUDA.

**Solution:** install NVIDIA's driver from RPM Fusion. Details: [NVIDIA](docs/nvidia.md).

### NVIDIA: apps take 3 seconds to open

**Problem:** with NVIDIA's driver, apps that use Vulkan, including all GTK4 apps, take about
3 seconds to open while the NVIDIA GPU is asleep.

**Solution:** hide NVIDIA's Vulkan driver by default with one setting. Details:
[NVIDIA](docs/nvidia.md#apps-take-3-seconds-to-open).

### 5G modem: locked

**Problem:** the modem's radio is locked, and Fedora has no script to unlock it, so it cannot
connect.

**Solution:** install the unlock script from
[wwan-dw5934e](https://github.com/linux-dell/wwan-dw5934e). Details:
[5G modem](docs/wwan.md#not-working-out-of-the-box).

### 5G modem: drops off until a restart

**Problem:** the modem sometimes fails to wake up, and is gone until the next restart.

**Solution:** none yet. A workaround is being tested. Details:
[5G modem](docs/wwan.md#modem-disappears-until-the-next-boot).

### 5G modem: shutting down takes 45 seconds

**Problem:** shutting down often waits 45 seconds for ModemManager.

**Solution:** change one setting of the ModemManager service. Details:
[5G modem](docs/wwan.md#shutting-down-waits-45-seconds-for-modemmanager).

### Smart card: wastes power

**Problem:** GNOME keeps the smart card service running, which keeps the reader and the CPU
from going into deep idle states. This costs about 6 W when idle.

**Solution:** let the service start only when needed. Details:
[Power use](docs/power.md#smart-card-service).

### NFC: does not see cards

**Problem:** the reader lists cards but never sees one, because its radio stays off until
Broadcom's own NFC service turns it on, and Fedora does not include that service.

**Solution:** run Broadcom's service. It is closed source, and has only been run by hand so
far. Details: [NFC](docs/nfc.md).

### Fingerprint reader: no driver in Fedora

**Problem:** Fedora has no driver for it. The only driver that works is a third-party one.

**Solution:** install it from a COPR repository, with the scripts in this repository.
Details: [Fingerprint reader](docs/fingerprint.md).

### Fingerprint reader: firmware updates by itself

**Problem:** the driver updates the chip's firmware by itself whenever it starts, also after
a package update. An interrupted update, for example by shutting down, could damage the chip
for good.

**Solution:** the scripts block firmware updates until you start one on purpose. Details:
[Firmware guard](docs/fingerprint.md#firmware-guard).

### Fingerprint reader: blocked by SELinux

**Problem:** with SELinux enforcing, the driver is blocked from some of its files.

**Solution:** the scripts fix this without weakening the SELinux policy. Details:
[SELinux denials](docs/fingerprint.md#selinux-denials).

### NPU

**Problem:** OpenVINO lists the NPU but cannot compile models for it, because Fedora's
`intel-npu-driver` does not include the model compiler. Also, OpenVINO sends telemetry by
default.

**Solution:** use the compiler library from Intel's `linux-npu-driver` release of the same
version, and turn off OpenVINO's telemetry. Steps:
[npu-intel-3720](https://github.com/linux-dell/npu-intel-3720#setup). Results:
[NPU](docs/npu.md).

### Fans: start and stop when idle

The fans start and stop every few seconds when idle. This is not caused by Linux: it also
happens on Windows.

### Suspend: wakes up by itself with the lid open

**Problem:** asleep with the lid open, the touchpad wakes the laptop without being touched.
GNOME then keeps it awake for 15 minutes before it sleeps again, so on battery this repeats
all day.

**Solution:** stop the touchpad from waking the laptop with one udev rule. Opening the lid
and the keyboard still wake it. Details:
[Power use](docs/power.md#touchpad-wakes-the-laptop-with-the-lid-open).

### Suspend: high battery drain

**Problem:** asleep, the laptop uses about 1 W, so it loses about a quarter of its battery
every day. A Dell Pro Max 16 Premium on the same Fedora uses about 0.4 W.

**Solution:** none yet. Details: [Power use](docs/power.md#suspend).

## Guides

- [Power use](docs/power.md): cut idle power from about 21 W to 14 W, charging limits
- [NVIDIA](docs/nvidia.md): 3-second app startup, running apps on the NVIDIA GPU, driver updates, CUDA
- [5G modem](docs/wwan.md): unlocking it, modem disappearing, slow shutdown
- [Fingerprint reader](docs/fingerprint.md): third-party driver, firmware update, SELinux fix and update guard
- [NFC](docs/nfc.md): turning it on, and where to hold the card
- [Audio](docs/audio.md): 3.5 mm jack, TRS microphones
- [Keyboard](docs/keyboard.md): calculator keys
- [Flatpak password prompt after suspend](docs/flatpak-prompt.md)
- [NPU](docs/npu.md): setup, driver tests, and inference speed and power compared with the CPU and GPU
- [Optional tweaks](docs/tweaks.md): boot screen size

## Licence

[MIT](LICENSE)
