# NFC

**Status: works with Broadcom's NFC service.** Tested by running the service by hand. A permanent
installation and its effect on power use have not been tested.

The test was done with the chip's original firmware, 6.3.40.0. The [fingerprint driver](fingerprint.md)
updates it to 6.4.62.0; NFC has not been tested since.

The NFC reader is part of Broadcom ControlVault 3 Plus (USB `0a5c:5865`), the same chip that
handles the [fingerprint reader](fingerprint.md) and smart cards.

## Where to hold the card

The NFC area has no marking. It is **on the right side of the touchpad itself, halfway
between top and bottom**. Its centre is about 32 mm in from the touchpad's right edge, which
is about a quarter of the width. The touchpad is about 133 x 90 mm.

![Touchpad with the NFC area marked on the right side, halfway between top and bottom](images/nfc-location.svg)

The position of the centre is to scale. The size of the circle is not.

## Problem

`pcsc_scan` lists the reader, but never sees a card:

```
0: Broadcom Corp 58200 [Contacted SmartCard] (0123456789ABCD) 00 00
1: Broadcom Corp 58200 [Contactless SmartCard] (0123456789ABCD) 01 00
```

Reader 1 is the NFC reader. Without the fix below, none of these caused any reaction: Mifare
Classic 1K, Mifare Ultralight and a bank card (ISO 14443-4).

## Cause

The reader's radio field is off until Broadcom's own NFC service turns it on, and Fedora does
not include that service. The maintainer of the Linux smart card software found this on a
Dell Latitude 7350 with the same chip, and got the reader working by installing the service:
[Enabling contactless Broadcom readers](https://blog.apdu.fr/posts/2026/07/enabling-contactless-broadcom-readers/).

## Fix

Broadcom publishes the service in its
[driver downloads](https://packages.broadcom.com/artifactory/dell-controlvault-drivers/).
Its settings include this exact model. Before you use it:

- It is closed source and runs as root.
- Broadcom only supports it on Ubuntu 24.04.
- It keeps the chip awake while it runs, even when no card is being read. With the smart card
  service, an awake chip [cost several watts](power.md#smart-card-service). The cost with
  this service has not been measured, so it may be better to run it only when needed.

To try it without installing anything:

```
mkdir brcm-nfc && cd brcm-nfc
curl -LO https://packages.broadcom.com/artifactory/dell-controlvault-drivers/brcm_linux_nfc_6.4.23.tgz
tar -xzf brcm_linux_nfc_6.4.23.tgz
sudo ./usr/lib/broadcom-nfc/bcmnfcd.bin -f -d -c ./usr/lib/broadcom-nfc/ -m "Dell Pro Max 18 Plus MB18250"
```

Leave it running, start `pcsc_scan` in another terminal and hold a card to the touchpad.
Reader 1 should change to `Card inserted` and show an `ATR` line. Press Ctrl+C in both
terminals to stop.

The package also has an `install.sh` that sets the service up permanently. It has not been
tried on this laptop.

## `pcsc_scan` says "Access denied"

By default, only someone logged in at the laptop itself may use smart card readers. Over SSH,
use `sudo pcsc_scan`.
