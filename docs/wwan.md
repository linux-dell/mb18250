# 5G modem (DW5934e)

Foxconn DW5934e, Snapdragon X72, PCI ID `105b:e11d`. It needs extra software to work at all,
and it sometimes drops off until the next reboot.

## Not working out of the box

**Problem:** the modem ships with its radio locked (FCC lock), and Fedora has no unlock
script for it. `mmcli -L` and GNOME may show the modem, but it cannot connect. With only
Foxconn's unlock tool installed, SELinux can also block unlocking after a resume.

**Fix:** follow [linux-dell/wwan-dw5934e](https://github.com/linux-dell/wwan-dw5934e). By
default its installer adds a short open-source unlock script, which ModemManager runs
whenever the modem is locked. No closed-source software, boot service or SELinux policy is
needed. It can also install Foxconn's tool instead, the way Dell's Ubuntu image does.

**Status:** works on this laptop with the open-source script. Unlocking was tested at boot
after a full power off and after a modem reset, with SELinux enforcing and no denials. An
unlock after a real resume has not been seen yet, because the modem stayed unlocked every
time.

On Fedora 45 Live, the current version of the script was online at the first attempt after
a cold boot (2 of 2) and after a modem reset (10 of 10). On the installed system it was
online about 3 seconds after the unlock (tested once, after a full power off). To update
from an older version, run `sudo ./install.sh --force`.

**Slot 2 shown as active and empty?** That is only a display error. The SIM card in slot 1
is in use and works, see
[Connect](https://github.com/linux-dell/wwan-dw5934e#connect).

## Modem disappears until the next boot

**Problem:** the modem sometimes fails to wake up, and the kernel cannot reset it:

```
mhi mhi0: Resuming from non M3 state (SYS ERROR)
mhi-pci-generic 0000:82:00.0: failed to resume device: -22
mhi-pci-generic 0000:82:00.0: reset failed
```

Seen five times between July and December 2026. `mmcli -L` then finds no modem, while
`nmcli radio wwan` still says `enabled`, so do not rely on that to check it.

**Workaround:** reboot, or turn the computer off and on. The modem came back each time.
Reloading the driver, or removing the PCI device and rescanning, did not bring it back.

**Cause:** unknown. The log shows the failure happening while the modem resumes from
runtime power saving, but not why it fails.

The fifth time was on Fedora 45 Live (kernel 7.2.11) with default power saving, without the
rule below. The modem was connected and idle, and the laptop had not been suspended since
it was turned on. ModemManager reads the modem's statistics every 30 seconds, which wakes
it. The modem woke up normally many times, until once the PCIe link did not come back:

```
pcieport 0000:80:1c.1: Data Link Layer Link Active not set in 100 msec
```

### Being tested: keeping the modem out of D3cold

Keeping the modem out of D3cold, its deepest power saving state, might prevent this.
Since 21 December 2026 this laptop has a udev rule for it. Whether it helps **is not proven
yet**: on the installed system the failures were between two days and several months apart,
so it needs a long time without one. On Fedora Live, without the rule, one happened within
an hour of turning the laptop on.

`/etc/udev/rules.d/80-wwan-no-d3cold.rules`:

```
ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x105b", ATTR{device}=="0xe11d", ATTR{d3cold_allowed}="0"
```

The modem still uses runtime power saving, but only D3hot, so its power is no longer cut.
Unlike `power/control` (see below), the driver leaves this setting alone, so the rule
works: after a reboot, `cat /sys/bus/pci/devices/0000:82:00.0/d3cold_allowed` prints `0`.
To undo it, delete the file and reboot.

Cost in power, measured on battery with the modem connected but idle:

| Setting | Laptop awake | Suspended |
|---|---|---|
| Default | 8.70 W | 0.94 W (21.6 hours) |
| D3cold off (this rule) | 8.36 W | 0.96 W (12.2 hours, see [Power](power.md)) |
| Runtime power saving off | 8.55 W | not measured |

The differences are within the variation between runs. A 12-minute suspend with the rule
spent 98.9% of the time in S0ix, and the modem reconnected afterwards.

If the modem still drops off with the rule, the next step is to turn runtime power saving
off completely. Until the next reboot, once the modem is connected (the PCI address may
differ):

```
echo on | sudo tee /sys/bus/pci/devices/0000:82:00.0/power/control
```

A udev rule that sets `power/control` to `on` when the PCI device is added does **not**
work. The `mhi_pci_generic` driver sets it back to `auto` once the modem is ready. After a
failure the driver itself sets it to `on`, which can make such a rule look effective.

## Shutting down waits 45 seconds for ModemManager

**Problem:** 5 of the last 6 shutdowns waited 45 seconds, until systemd killed
ModemManager.

**Cause:** a bug in ModemManager 1.24.2, fixed in its development version. Its helper
`mbim-proxy` is stopped too early.

**Fix:** add `KillMode=mixed` to the service, see
[Known issues](https://github.com/linux-dell/wwan-dw5934e#known-issues) in
wwan-dw5934e. ModemManager then stopped in less than 0.1 seconds in a real shutdown.

## Repeated DMAR errors in the kernel log

While the modem is idle, for example connected but with Wi-Fi in use, the kernel log can
fill up with this:

```
DMAR: [INTR-REMAP] Request device [0000:00:1c.1] fault index 0x1c [fault reason 0x26] Blocked an interrupt request due to source-id verification failure
```

Seen on Fedora 43 and still present on Fedora 45 (kernel 7.3.9), several times a minute at
worst. It is probably related to the modem going in and out of runtime power saving.
Whether it has anything to do with the modem disappearing is unknown.

Turning runtime power saving off, with the `power/control` command above, was the
workaround noted on Fedora 43. Whether it still stops the errors on Fedora 45 has not been
tested. The D3cold rule does not stop them: they still appear with it.
