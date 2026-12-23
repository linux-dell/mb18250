# Power use

Measured on battery at the desktop with `turbostat` (whole system):

| State | Power |
|---|---|
| Before any change | 21.1 W |
| Ethernet power saving on | 20.0 W |
| Ethernet power saving on, `pcscd` stopped | 13.7 W |

Stopping `pcscd` alone was not measured.

When measuring, avoid `nvidia-smi` and `lspci`. They can wake the NVIDIA GPU, and the
machine then draws about 42 W. This check does not wake it (the PCI address may differ):

```
cat /sys/bus/pci/devices/0000:30:00.0/power/runtime_status
```

## Smart card service

**Problem:** while `pcscd` runs, the Broadcom 58200 chip (USB `0a5c:5865`) never
suspends, and the CPU package gets no deeper than PC2. With it stopped, the package
reached PC8 about 21% of the time.

`pcscd` should start on demand and exit after about a minute. By default, GNOME's smart card
service (`gsd-smartcard`) keeps it running. With that turned off it still stayed running,
because GNOME Shell and GNOME Software load the OpenSC module through p11-kit. To see what
is using it:

```
sudo ss -xp | grep pcscd
```

**Fix:** let only `pkcs11-tool` load OpenSC through p11-kit, then log out and back in.

```
printf 'module: opensc-pkcs11.so\nenable-in: pkcs11-tool\n' | sudo tee /etc/pkcs11/modules/opensc.module
```

GNOME's own smart card service was also turned off. That was not enough by itself:

```
systemctl --user mask org.gnome.SettingsDaemon.Smartcard.target
```

**Result:** after logging in again, `pcscd` is inactive and the chip is suspended.
Smart cards can still be read with `opensc-tool` and `pkcs11-tool`.

**Side effect:** browsers and other apps can no longer use smart card certificates. To
allow one, add its program name to `enable-in`, separated by commas.

Leave `pcscd.socket` enabled, or smart cards stop working entirely.

**Undo**, then log out and back in:

```
sudo rm /etc/pkcs11/modules/opensc.module
systemctl --user unmask org.gnome.SettingsDaemon.Smartcard.target
```

## Ethernet

> [!IMPORTANT]
> On this laptop the Ethernet adapter has dropped off once with this change in place
> (details below). The cause is unknown, and the change is not necessarily to blame, but
> think carefully before using the code in this section.

**Problem:** by default the Intel I226-LM never goes to sleep, even with no cable plugged
in, because its runtime power management is off (`power/control` is `on`). This costs about
1 W.

**Fix:** create `/etc/udev/rules.d/80-igc-powersave.rules`, then reboot:

```
ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x8086", ATTR{device}=="0x125b", ATTR{power/control}="auto"
```

**Result:** with no cable, the adapter is suspended after a reboot. To check (the PCI address
may differ), this should print `suspended`:

```
cat /sys/bus/pci/devices/0000:85:00.0/power/runtime_status
```

**Not tested with a cable since this change.** Ethernet worked with the
default setting. If it misbehaves, suspect this rule first. When the adapter wakes, kernel
7.3.9 logs a warning (`RTNL: assertion failed`, from `__igc_resume`). No crash has followed
so far.

**Dropped off once.** On 20 December 2026, about 26 seconds after boot, the adapter failed
to wake from power saving and disappeared:

```
pcieport 0000:80:1d.0: Data Link Layer Link Active not set in 100 msec
```

A normal reboot did not bring it back: the adapter was not detected at all. A full shutdown
did. In the logs, which go back to April 2026, this is the only such error on this port,
across about 40 boots before the rule was added and six fine boots after. Whether the rule is
to blame is not known. Without it the adapter never uses runtime power saving, but the 5G
modem fails in the same way on a different port (see [5G modem](wwan.md)). The rule is
being kept while this is watched. To check after a boot or resume:

```
journalctl -k -b | grep '80:1d.0: Data Link'
```

**Undo** (the PCI address may differ):

```
sudo rm /etc/udev/rules.d/80-igc-powersave.rules
echo on | sudo tee /sys/bus/pci/devices/0000:85:00.0/power/control
```

## Suspend

The only suspend mode available is `s2idle`. Measured with the lid closed on battery, and
compared with a Dell Pro Max 16 Premium (MA16250), also on Fedora 45:

| | This laptop | Dell Pro Max 16 Premium |
|---|---|---|
| Time asleep | 21.6 hours | 117 hours |
| Average power | **0.94 W** | **0.39 W** |
| Battery loss per day | **about 24%** | **about 10%** |
| Full battery lasts | about 4 days | about 10 days |
| Time in the deepest idle state (S0ix) | 99.9% | nearly all |
| Battery | 6-cell, 96 Wh, Long Life Cycle (LCL) | 6-cell, 96 Wh, Long Life Cycle (LCL) |
| Battery capacity reported by Linux | 94.9 Wh (100% health) | 92.7 Wh (98% health) |
| CPU | Core Ultra 7 265HX | Core Ultra 7 265H |
| NVIDIA GPU | RTX PRO 5000 | none |
| 5G modem | yes | none |
| Memory | 128 GB DDR5, 6400 MT/s, removable CAMM2 module | 32 GB LPDDR5X, 8400 MT/s, soldered |

1 W may sound low, but this laptop loses **about a quarter of its battery every day** while
asleep, more than twice as much as the 16-inch model. The hardware is quite different, so
some gap is expected. Each figure comes from a single test.

The cause is unknown. Other tests rule out some suspects:

| Test | Average power | Smart card chip | 5G modem |
|---|---|---|---|
| 2 hours | 1.07 W | awake | working |
| 3.1 hours | 0.97 W | suspended | crashed |
| 21.6 hours | 0.94 W | suspended | connected |
| 12.2 hours | 0.96 W | suspended | connected, D3cold off |

In the last test the modem was kept out of D3cold (`d3cold_allowed` set to `0`), which is
being tried against
[the modem dropping off](wwan.md#being-tested-keeping-the-modem-out-of-d3cold). That was
the only change from the 21.6-hour test, and the difference is within measurement error.

Neither the smart card chip nor the 5G modem makes much difference. Things not ruled out are
the NVIDIA GPU (the driver's S0ix power management is off by default), Ethernet and the
128 GB of memory.

## Touchpad wakes the laptop with the lid open

**Problem:** asleep with the lid open, the laptop wakes up by itself, without anyone touching
it. The wake comes from the touchpad's interrupt (`VEN_0488:00`). It happened after 22 to
33 minutes, and sometimes a few seconds after going to sleep. GNOME then keeps the laptop
awake for 15 minutes before it suspends again, so on battery this repeats all day: in one
case the battery went from 80% to 55% in about 7 hours. Why the touchpad sends an interrupt
is not known.

With the lid closed this did not happen: the laptop slept for 9 hours 41 minutes without
waking.

**Fix:** stop the touchpad from waking the laptop. Create
`/etc/udev/rules.d/80-touchpad-no-wakeup.rules`, then reboot:

```
ACTION=="add|bind", SUBSYSTEM=="i2c", KERNEL=="i2c-VEN_0488:00", TEST=="power/wakeup", ATTR{power/wakeup}="disabled"
```

**Result:** with touchpad wakeup turned off by hand, the laptop slept with the lid open for
15 hours 22 minutes without waking. To check after a reboot, this should print `disabled`:

```
cat /sys/bus/i2c/devices/i2c-VEN_0488:00/power/wakeup
```

**Side effect:** touching the touchpad no longer wakes the laptop. The keyboard and opening
the lid still do.

**Undo:** delete the file and reboot.

## Display (PSR2)

PSR2 (Panel Self Refresh) lets the panel show a still image from its own memory, so the
GPU can idle. It works out of the box on the internal display, with default `i915`
settings. To check, run this and leave the mouse and keyboard alone for a few seconds:

```
sudo sh -c 'sleep 5; cat /sys/kernel/debug/dri/0000:00:02.0/eDP-1/i915_psr_status /sys/kernel/debug/dri/0000:00:02.0/eDP-1/i915_psr_sink_status'
```

The important lines, from this machine:

```
PSR mode: PSR2 enabled
Source PSR/PanelReplay status: DEEP_SLEEP [0x80000100]
PSR2 selective fetch: enabled
Sink PSR status: 0x2 [active, display from RFB]
```

`DEEP_SLEEP` is the GPU side idling, and `display from RFB` is the panel using its own
memory. The state stayed the same in five checks, one second apart.

The panel also reports support for Panel Replay, a newer alternative, but the driver
uses PSR2. Why was not investigated.

### Refresh rate

The panel really does run at 120 Hz on this laptop with PSR2 on. In slow-motion footage of
the [UFO Test](https://testufo.com/), the 120 fps row moves twice for each move of the
60 fps row, as it should. Exact frame timing was not measured.

This is worth checking on other machines, because the reported refresh rate can be wrong.
On a Dell XPS 14 9440 (Core Ultra 7 155H, Fedora 40, kernel 6.10.10), the desktop, apps and
`vbltest` all reported 120 Hz, but in 960 fps footage of the same test both rows moved
together, so the panel was updating at only 60 Hz:

| `i915.enable_psr` | Real refresh rate on the XPS 14 |
|---|---|
| not set (default), or `2` | 60 Hz |
| `1` (PSR1 only) | 120 Hz |
| `0` (PSR off) | 120 Hz |

If you see this, adding `i915.enable_psr=1` to the kernel command line is a workaround. It
is not needed on this laptop.

Upstream report, with video:
[drm/i915 #11921](https://gitlab.freedesktop.org/drm/i915/kernel/-/work_items/11921). It was
closed in November 2025 because the reporter no longer had the machine, not because a fix
was confirmed.

## Charging limits

GNOME's Preserve Battery Health works. It uses the start and stop levels stored in the
BIOS: on the test machine, a start level of 70% and a stop level of 80%. To choose other levels,
change them in the BIOS setup (Custom charging). Choosing Maximize Charge in GNOME probably
switches the BIOS charging mode to Standard (from upower's source code, not checked here).

With a BIOS admin password set, Linux cannot change the limits, and GNOME goes back to
Maximize Charge after every reboot. See
[firmware-setup](https://github.com/linux-dell/firmware-setup#admin-password-and-battery-charge-limits).

Tested on the test machine:

- A change applies at once, without a reboot. With 50% and 55%, charging stopped at 55%
  about a minute after reaching it.
- Plugged in between the levels (78% with 70/80), it does not charge.
- Plugged in at 96%, 97%, 98% and 99% with 70/80, it does not charge, and the kernel
  reports the real level. GNOME says "Fully charged", with the real percentage.
- Whether charging starts again below the start level has not been tested.

To check that the limit is in effect, plug in while the battery is above the stop level:
`/sys/class/power_supply/BAT0/status` should read `Not charging`. A Dell Pro Max 16 Premium
at first ignored its limits until they were changed once from Linux; see
[its notes](https://github.com/linux-dell/ma16250#charging-limits). On this machine the
limits were first tested after such a change, so it is not known whether it does the same.

Dell accepts start levels from 50% to 95% and stop levels from 55% to 100%, at least 5
apart. Other values are changed without an error, and GNOME then switches back to Maximize
Charge by itself.

GNOME's "time to full" counts to 100%, not to the stop level.

## Open questions

- The CPU package does not reach PC10 when idle.
- Suspend uses more power than expected.
