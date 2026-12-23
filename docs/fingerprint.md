# Fingerprint reader

**Status: works with a third-party driver.** Enrolling, verifying, `sudo`, the lock screen,
unlocking after suspend and after a reboot all work. Read [the risks](#before-you-start)
before you install it: the driver flashes the chip's firmware by itself.

The reader is part of Broadcom ControlVault 3 Plus (USB `0a5c:5865`), the same chip that
handles smart cards and [NFC](nfc.md). Fedora's `libfprint` does not support it. It needs a
`libfprint` build with TOD (vendor driver) support and Broadcom's closed-source driver.

## What was tested

| | |
|---|---|
| Driver | `libfprint-2-tod1-broadcom-cv3plus` 6.4.372 from the COPR repository below |
| Firmware | 6.3.40.0 (as shipped) updated to 6.4.62.0 by the driver, in about 40 seconds |
| Sensor | type 18, Goodix `GF5288_GM188WNC_APP_21003` (already current, not updated) |

| Use | Result |
|---|---|
| Enrol, verify the same finger, reject another finger | ✅ |
| `sudo` | ✅ |
| Lock screen | ✅ |
| Unlock right after suspend | ✅ (tested once) |
| After a reboot | ✅ |
| First login after boot | ➖ Not possible: since GNOME 51, GDM accepts a fingerprint [only to re-authenticate](https://download.gnome.org/sources/gdm/51/gdm-51.0.news) |
| Smart card and NFC after the firmware update | ❓ Not tested |

## The driver

The COPR repository
[grahamwhiteuk/libfprint-tod](https://copr.fedorainfracloud.org/coprs/grahamwhiteuk/libfprint-tod/)
has Fedora 45 packages:

- `libfprint-tod`, which replaces Fedora's `libfprint`
- `libfprint-tod-selinux`
- `libfprint-2-tod1-broadcom-cv3plus`

The firmware files in the 6.4.372 package are identical to those in
[Broadcom's own download](https://packages.broadcom.com/artifactory/dell-controlvault-drivers/)
and in Dell's Ubuntu package of the same version
(`6.4.372-6.4.062.0-0ubuntu1~24.04.1~oem4`, from Dell's online archive for its preinstalled
Ubuntu). The driver library is identical to Dell's, and comes from the same build as
Broadcom's. Unlike Dell's package, the COPR package does not update the firmware when it is
installed.

> [!NOTE]
> Last checked on 2026-12-24.

The repository's maintainer notes that support for this chip is experimental and that they
have no such device to test on.

The open-source driver
[artpej/libfprint-broadcom-cv3plus](https://github.com/artpej/libfprint-broadcom-cv3plus)
was not tried. It needs firmware 6.4 or later and cannot update the firmware itself.

## Before you start

**The driver updates the chip's firmware as soon as `fprintd` starts**, before `fprintd` is
ready to answer. Not when it is installed, and not when a finger is scanned. When `authselect`
has `with-fingerprint` enabled, as on this machine, `sudo`, the lock screen and other password
prompts start `fprintd`. So right after the packages are installed, any
`sudo` could start a firmware update. An interrupted update could damage the chip for good.
Example: `sudo poweroff` starts the update; `fprintd` is not ready, so `sudo` asks for the
password instead; the computer then shuts down in the middle of the update.

The same applies whenever a driver update brings new firmware, for example through
`dnf upgrade` or GNOME Software.

The scripts in [`scripts/fingerprint`](../scripts/fingerprint) handle this. They:

- keep `fprintd` from starting while the packages are installed;
- run the driver in its own service, with no time limits, while sleep, shutdown and closing
  the lid are blocked, and with `pcscd` (smart cards, the same chip) stopped;
- refuse to start the driver on battery or with less than 40% charge;
- block future surprise updates (see [Firmware guard](#firmware-guard)).

Run them as your normal user in a terminal on the desktop. They call `sudo` themselves and
ask before each risky step.

## Installation

```
bash scripts/fingerprint/fp.sh check      # read-only checks
bash scripts/fingerprint/fp.sh install    # mask fprintd, then install the packages
bash scripts/fingerprint/fp.sh test       # start the driver by hand: it updates the firmware;
                                          # then enrol and verify a finger
bash scripts/fingerprint/fp.sh finish     # back to the normal fprintd service, verify again
bash scripts/fingerprint/fp-avc.sh apply  # SELinux fix, see below
bash scripts/fingerprint/fp-guard.sh apply
bash scripts/fingerprint/fp-guard.sh test # simulate a driver update: nothing must flash
```

`dnf copr enable` asks how to handle packages from this repository that replace packages from
another vendor. The answer does not matter here: none of the three packages has the same name
as a Fedora package (`libfprint` is swapped out on purpose). Read each `dnf` transaction before
you accept it. `install` stops if the repository offers a different driver version than the
one tested.

The scripts enrol the right index finger. To use another one, start them with, for example,
`FINGER=left-index-finger`.

`fp.sh rollback` deletes the enrolled prints and restores Fedora's `libfprint`. It cannot undo
the firmware update.

### First enrolment can hang after the update

While the firmware is updated, the chip leaves the USB bus and comes back several times. The
`fprintd` process that did the update then listed **three** readers instead of one, and the
first enrolment never started. After that process was restarted, there was one reader and
everything worked. If enrolment does not start after an update, stop the driver
(`sudo systemctl stop fp-manual`, never `kill -9`) and run `fp.sh test` again: the firmware is
current by then, so nothing is updated again.

## SELinux denials

With the confined, normal service, every start of `fprintd` was denied by SELinux: the driver
tries to create `/run/bcm_fw_status.txt` and `/run/bcm_cert_cache.dat`, and Fedora's policy
does not let `fprintd` create files in `/run`. `libfprint-tod-selinux` does not cover this.
Fingerprints still worked. The denials stayed after a reboot.

`fp-avc.sh apply` is a temporary fix until the package handles it:

- a `tmpfiles.d` rule creates the two files at boot, labelled `fprintd_var_lib_t`, a type
  `fprintd` may already write;
- a drop-in lets the service write to just these two files (it runs with
  `ProtectSystem=strict`).

No SELinux allow rule is added. Do not use the `audit2allow` command that SELinux suggests: it
would let `fprintd` create any file in `/run`. The SELinux alert also names `/dev/shm` as the
denied directory, but the denial is for `/run`. With the fix, no denials appeared, and the
driver writes its certificate cache.

**Side effect:** while `bcm_fw_status.txt` exists, the driver skips its firmware check. Before
the fix, the driver could not read the file, so it checked the firmware at every start. With
the fix, it no longer checks or updates the firmware by itself, also after a reboot. This was
seen in the logs; it is not documented by Broadcom. `fp-guard.sh flash` removes the file
before it runs the driver, so that the check runs. `fp-avc.sh remove` undoes the fix.

## Firmware guard

Because the file above is not a documented way to stop updates, `fp-guard.sh` adds a guard
that does not depend on it. Before `fprintd` starts, it compares the installed driver
packages (name, version and header digest of `libfprint-2-tod1-broadcom-cv3plus` and
`libfprint-tod`) with the ones whose firmware was last confirmed. If they differ, `fprintd`
is not started:

- `sudo`, the lock screen and other prompts ask for the password straight away;
- the journal of `fprintd.service` says why;
- the firmware is not touched.

This works however the packages were updated: `dnf`, GNOME Software or an offline update.
Without the driver package, the guard lets `fprintd` start.

After a driver update, connect the charger and run:

```
bash scripts/fingerprint/fp-guard.sh flash
```

It runs the driver twice in the protected service. The first run updates the firmware if
needed. The second run must report that the firmware and the sensor firmware match the
package; only then are the new packages recorded, and fingerprints work again.

`fp-guard.sh apply` refuses to install the guard unless the driver's last firmware check
found everything current. `fp-guard.sh status` shows the state and `fp-guard.sh remove` takes
the guard out.

## To do

- Test smart cards and NFC with the new firmware.
- Report the SELinux denials and the update risk to the COPR repository.
