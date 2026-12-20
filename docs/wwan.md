# 5G modem (DW5934e)

Foxconn DW5934e, Snapdragon X72, PCI ID `105b:e11d`. It needs extra software to work at all,
and it sometimes drops off until the next reboot.

## Not working out of the box

**Problem:** the modem ships with its radio locked (FCC lock), and Fedora has no unlock
script for it. `mmcli -L` and GNOME may show the modem, but it cannot connect. With only
Foxconn's unlock tool installed, SELinux can also block unlocking after a resume.

**Fix:** follow [linux-dell/wwan-dw5934e](https://github.com/linux-dell/wwan-dw5934e). Its
installer adds Foxconn's unlock tool (closed source, runs as root) and an SELinux policy.

**Status:** works on this laptop. Unlocking was tested at boot and after a modem reset. An
unlock after a real resume has not been seen yet, because the modem stayed unlocked every
time.

## Modem disappears until the next boot

**Problem:** the modem sometimes fails to wake up, and the kernel cannot reset it:

```
mhi mhi0: Resuming from non M3 state (SYS ERROR)
mhi-pci-generic 0000:82:00.0: failed to resume device: -22
mhi-pci-generic 0000:82:00.0: reset failed
```

Seen four times between July and December 2026. `mmcli -L` then finds no modem, while
`nmcli radio wwan` still says `enabled`, so do not rely on that to check it.

**Workaround:** reboot. The modem came back after a reboot each time. Reloading the driver,
or removing the PCI device and rescanning, did not bring it back.

**Cause:** unknown. The log shows the failure happening while the modem resumes from
runtime power saving, but not why it fails.

Limiting the modem's power saving might prevent it. That is being tested and **is not
proven yet**. To turn runtime power saving off until the next reboot, once the modem is
connected (the PCI address may differ):

```
echo on | sudo tee /sys/bus/pci/devices/0000:82:00.0/power/control
```

With the modem connected but idle and the laptop awake, this made no measurable difference
to power use (8.55 W, against 8.70 W by default, which is within the variation between
runs). The effect during suspend was not measured.

A udev rule that sets `power/control` to `on` when the PCI device is added does **not**
work. The `mhi_pci_generic` driver sets it back to `auto` once the modem is ready. After a
failure the driver itself sets it to `on`, which can make such a rule look effective.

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
tested.
