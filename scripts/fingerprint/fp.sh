#!/bin/bash
# Install and test Broadcom's fingerprint driver for 0a5c:5865 (Fedora 45).
#   bash fp.sh check      read-only checks, no root needed
#   bash fp.sh install    replace libfprint and install the driver (nothing is flashed yet)
#   bash fp.sh test       start the driver by hand (it may flash the chip), enrol and verify
#   bash fp.sh finish     go back to the normal fprintd service and test it
#   bash fp.sh rollback   delete the prints and restore Fedora's libfprint
# Run it as your normal user in a terminal on the desktop. It calls sudo itself.
set -u
COPR=grahamwhiteuk/libfprint-tod
DRV=libfprint-2-tod1-broadcom-cv3plus
WANT=6.4.372_6.4.062.0-1.fc45
UNIT=fp-manual
FINGER=${FINGER:-right-index-finger}
HERE=$(dirname "$(readlink -f "$0")")

say() { printf '\n== %s\n' "$*"; }
die() { printf '\nSTOPPED: %s\n' "$*" >&2; exit 1; }
yes_or_stop() { local a; read -rp "$1 Type yes to continue: " a; [ "$a" = yes ] || die "you did not type yes"; }
usb_line() { lsusb -d 0a5c:5865; }
masked() { [ "$(systemctl is-enabled fprintd.service 2>/dev/null)" = masked ]; }
running() { systemctl is-active --quiet $UNIT; }

power_ok() {
  local cap; cap=$(cat /sys/class/power_supply/BAT0/capacity 2>/dev/null || echo 0)
  [ "$(cat /sys/class/power_supply/AC/online 2>/dev/null)" = 1 ] || { echo "AC power: not connected"; return 1; }
  [ "$cap" -ge 40 ] || { echo "battery: $cap%, charge it to 40% first"; return 1; }
  echo "AC power: connected, battery: $cap%"
}

check() {
  say "Checks"
  [ "$(id -u)" != 0 ] || die "run this as your normal user, not with sudo"
  . /etc/os-release
  [ "$ID:$VERSION_ID" = fedora:45 ] || die "this script is for Fedora 45"
  usb_line || die "0a5c:5865 not found"
  power_ok || die "fix the power first"
  rpm -q fprintd fprintd-pam
  rpm -qa 'libfprint*'
  masked && echo "fprintd.service: masked" || echo "fprintd.service: not masked"
}

do_install() {
  check
  masked || [ ! -e /etc/systemd/system/fprintd.service ] || die "/etc/systemd/system/fprintd.service exists already"
  say "Enable the COPR repository $COPR"
  sudo dnf copr enable "$COPR" || die "COPR was not enabled"
  local got
  got=$(dnf -q repoquery --available --arch=x86_64 --latest-limit=1 --qf '%{version}-%{release}\n' $DRV | tail -1)
  [ "$got" = "$WANT" ] || die "driver version is '$got', expected '$WANT'"

  say "Mask fprintd, so that sudo or the lock screen cannot start a flash"
  sudo systemctl stop fprintd.service
  sudo systemctl mask fprintd.service || die "could not mask fprintd"

  say "Install. Read each transaction before you accept it"
  if ! rpm -q libfprint-tod >/dev/null; then
    sudo dnf swap libfprint libfprint-tod
  fi
  rpm -q libfprint-tod >/dev/null && sudo dnf install $DRV libfprint-tod-selinux
  if ! rpm -q $DRV >/dev/null; then
    sudo systemctl unmask fprintd.service
    die "the driver was not installed; fprintd is unmasked again"
  fi
  sudo udevadm control --reload
  sudo udevadm trigger --subsystem-match=usb --attr-match=idVendor=0a5c
  rpm -q libfprint-tod libfprint-tod-selinux $DRV || die "a package is missing"
  say "Installed. Nothing was flashed yet. Next: bash $0 test"
}

# Wait until the service has logged nothing for 45 s.
wait_quiet() {
  local last now idle=0
  last=$(journalctl -q -u $UNIT -n1 -o cat --show-cursor 2>/dev/null | tail -1)
  printf 'Waiting for the driver to go quiet (at least 45 s), do not switch off '
  while [ $idle -lt 45 ]; do
    sleep 5; printf .
    running || { echo; return 1; }
    now=$(journalctl -q -u $UNIT -n1 -o cat --show-cursor 2>/dev/null | tail -1)
    if [ "$now" = "$last" ]; then idle=$((idle + 5)); else idle=0; last=$now; fi
  done
  echo
}

do_test() {
  check
  rpm -q $DRV >/dev/null || die "run install first"
  masked || die "fprintd is not masked; run install first"
  if ! running; then
    echo
    echo "The driver may now flash new firmware into the chip. A failed flash can break the"
    echo "fingerprint reader for good. Keep AC connected; do not suspend, close the lid,"
    echo "restart or switch off until the script says so."
    yes_or_stop "Start the driver?"
    sudo systemctl stop pcscd.socket pcscd.service
    sudo systemctl reset-failed $UNIT 2>/dev/null
    # Its own unit: no time limits, and closing the terminal or Ctrl+C does not stop it.
    sudo systemd-run --unit=$UNIT -p TimeoutStartSec=infinity -p TimeoutStopSec=infinity \
      -E G_MESSAGES_DEBUG=all \
      systemd-inhibit --what=sleep:shutdown:idle:handle-lid-switch --mode=block \
        --who="fingerprint test" --why="Firmware may be flashing" /usr/libexec/fprintd -t \
      || die "the driver did not start"
  fi
  sleep 3
  wait_quiet || die "the driver exited; see: journalctl -u $UNIT"
  usb_line || echo "0a5c:5865 is not on the USB bus right now"
  fprintd-list "$USER"

  local a
  while :; do
    say "Enrol $FINGER. Touch the reader again and again until it says enroll-completed"
    if fprintd-enroll -f $FINGER "$USER"; then
      fprintd-list "$USER" | grep -q $FINGER && break
    fi
    echo "Enrolment failed. A flash can also cause this, because the client gives up waiting."
    wait_quiet || die "the driver exited; see: journalctl -u $UNIT"
    read -rp "Press Enter to try again, or type q to stop: " a
    [ "$a" = q ] && die "the driver is still running and fprintd is still masked. Leave it so and send me the log"
  done
  say "Verify with the SAME finger (expected: verify-match)"
  fprintd-verify -f $FINGER "$USER"
  say "Verify with ANOTHER finger (expected: verify-no-match)"
  fprintd-verify -f $FINGER "$USER"
  say "Done. If both results are right: bash $0 finish"
}

do_finish() {
  check
  local since; since=$(date '+%F %T')
  if running; then
    wait_quiet
    yes_or_stop "Stop the driver that was started by hand?"
    sudo systemctl stop $UNIT
  fi
  say "Back to the normal service"
  sudo systemctl unmask fprintd.service || die "could not unmask fprintd"
  sudo systemctl start pcscd.socket
  fprintd-list "$USER"
  say "Verify with the enrolled finger (expected: verify-match)"
  fprintd-verify -f $FINGER "$USER"
  say "SELinux denials since the start of this step (expected: none)"
  # Two words on purpose: date and time.
  # shellcheck disable=SC2046
  sudo ausearch -m avc,user_avc -ts $(date -d "$since" '+%x %T') 2>&1 | grep -iE 'fprint|no matches'
  say "Smart card service and service log"
  systemctl is-active pcscd.socket
  journalctl -q -u fprintd.service --since "$since" -p warning -o cat
  say "Finished. It is safe to suspend and restart again. Next: bash $HERE/fp-avc.sh apply"
}

do_rollback() {
  [ "$(id -u)" != 0 ] || die "run this as your normal user, not with sudo"
  [ ! -e /etc/systemd/system/fprintd.service.d/firmware-guard.conf ] || die "first run: bash $HERE/fp-guard.sh remove"
  [ ! -e /etc/tmpfiles.d/fprintd-broadcom.conf ] || die "first run: bash $HERE/fp-avc.sh remove"
  usb_line || echo "0a5c:5865 is not on the USB bus; going on without it"
  echo "This deletes your enrolled prints and restores Fedora's libfprint."
  echo "It does not undo a firmware update."
  yes_or_stop "Roll back?"
  if running; then wait_quiet; fi
  fprintd-delete "$USER" || yes_or_stop "The prints could not be deleted and may stay in the chip."
  running && sudo systemctl stop $UNIT
  sudo systemctl stop fprintd.service
  rpm -q $DRV >/dev/null && { sudo dnf remove $DRV || die "driver not removed"; }
  rpm -q libfprint-tod >/dev/null && { sudo dnf swap libfprint-tod libfprint || die "libfprint not restored"; }
  rpm -q libfprint-tod-selinux >/dev/null && sudo dnf remove libfprint-tod-selinux
  sudo dnf copr remove "$COPR"
  sudo systemctl unmask fprintd.service
  sudo systemctl start pcscd.socket
  rpm -qa 'libfprint*' 'fprintd*'
}

case "${1:-}" in
  check) check ;;
  install) do_install ;;
  test) do_test ;;
  finish) do_finish ;;
  rollback) do_rollback ;;
  *) sed -n '2,8p' "$0" ;;
esac
