# Fingerprint reader

**Status: research only. Nothing here has been installed or tested on this machine.**

The reader is part of Broadcom ControlVault 3 Plus (USB `0a5c:5865`), the same chip that
handles smart cards and NFC. Fedora's `libfprint` does not support it. It needs a
`libfprint` build with TOD (vendor driver) support and Broadcom's closed-source driver.

## Most promising option

The COPR repository
[grahamwhiteuk/libfprint-tod](https://copr.fedorainfracloud.org/coprs/grahamwhiteuk/libfprint-tod/)
has Fedora 45 packages:

- `libfprint-tod`, which replaces Fedora's `libfprint`
- `libfprint-tod-selinux`
- `libfprint-2-tod1-broadcom-cv3plus`

The firmware files in the 6.4.372 package are identical to those in
[Broadcom's own download](https://packages.broadcom.com/artifactory/dell-controlvault-drivers/)
of the same version.

## Before you try it

**The driver updates the chip's firmware the first time it accesses the reader.** This is
done by the driver itself, not by the package installer. An interrupted update could
damage the chip, so for the first run:

- plug in the charger and do not suspend;
- stop `pcscd.socket` and `pcscd`, which use the same chip;
- keep `fprintd` from exiting on its idle timeout (`--no-timeout`), and remove that option
  afterwards, or the chip may stay awake and [use more power](power.md#smart-card-service).

If `authselect` has `with-fingerprint` enabled, login and `sudo` will accept a fingerprint
as soon as one is enrolled.

## Alternative

[artpej/libfprint-broadcom-cv3plus](https://github.com/artpej/libfprint-broadcom-cv3plus)
is an open-source driver. It has only been tested on Debian and needs firmware 6.4 or later.
