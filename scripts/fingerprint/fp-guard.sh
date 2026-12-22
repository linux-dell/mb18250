#!/bin/bash
# Firmware guard for Broadcom's fingerprint driver (0a5c:5865, COPR libfprint-tod).
# The driver flashes the chip as soon as fprintd starts. After a package update, the
# next sudo or lock screen would start that flash, and a shutdown could cut it off.
# The guard lets fprintd start only while the driver packages are the ones whose
# firmware was last flashed on purpose with this script.
#   bash fp-guard.sh apply     install the guard (only if the chip is up to date)
#   bash fp-guard.sh status    show the guard's state
#   bash fp-guard.sh test      simulate a driver update and check that nothing flashes
#   bash fp-guard.sh flash     flash on purpose after a driver update (AC needed)
#   bash fp-guard.sh remove    undo everything
# Run it as your normal user in a terminal on the desktop. It calls sudo itself.
set -u
DRV=libfprint-2-tod1-broadcom-cv3plus
GUARD=/usr/local/sbin/fprintd-fw-guard
DROP=/etc/systemd/system/fprintd.service.d/firmware-guard.conf
STATE_DIR=/var/lib/fprintd-fw-guard
APPROVED=$STATE_DIR/approved
UNIT=fp-manual
FINGER=${FINGER:-right-index-finger}
SELF=$(readlink -f "$0")
# The driver skips its firmware check while it can read this file (seen, not documented).
MARKER=/run/bcm_fw_status.txt
TMPF=/etc/tmpfiles.d/fprintd-broadcom.conf

say() { printf '\n== %s\n' "$*"; }
die() { printf '\nSTOPPED: %s\n' "$*" >&2; exit 1; }
yes_or_stop() { local a; read -rp "$1 Type yes to continue: " a; [ "$a" = yes ] || die "you did not type yes"; }
running() { systemctl is-active --quiet $UNIT; }
installed() { [ -x $GUARD ] && [ -e $DROP ]; }
[ "$(id -u)" != 0 ] || die "run this as your normal user, not with sudo"

power_ok() {
  local cap; cap=$(cat /sys/class/power_supply/BAT0/capacity 2>/dev/null || echo 0)
  [ "$(cat /sys/class/power_supply/AC/online 2>/dev/null)" = 1 ] || { echo "AC power: not connected"; return 1; }
  [ "$cap" -ge 40 ] || { echo "battery: $cap%, charge it to 40% first"; return 1; }
  echo "AC power: connected, battery: $cap%"
}

# The check run by systemd before fprintd starts. Exit 0 = start, anything else = do not start.
write_guard() {
  sudo tee $GUARD >/dev/null <<'GUARD_EOF'
#!/bin/bash
# Installed by fp-guard.sh. Run by systemd before fprintd starts (ExecStartPre).
# Broadcom's driver flashes the fingerprint chip as soon as fprintd starts. This
# refuses the start while the driver packages differ from the ones whose firmware
# was last flashed on purpose, so that an update cannot flash at a random moment.
APPROVED=/var/lib/fprintd-fw-guard/approved
current() {
  rpm -q --qf '%{NEVRA} %{SHA256HEADER}\n' libfprint-2-tod1-broadcom-cv3plus libfprint-tod
}
case "${1:-check}" in
  show) current ;;
  check)
    rpm -q --quiet libfprint-2-tod1-broadcom-cv3plus || exit 0
    if ! cur=$(current 2>&1); then
      echo "fprintd-fw-guard: cannot read the package database, not starting fprintd: $cur" >&2
      exit 1
    fi
    if [ "$cur" != "$(cat $APPROVED 2>/dev/null)" ]; then
      echo "fprintd-fw-guard: the Broadcom fingerprint driver changed since its firmware was last flashed on purpose." >&2
      echo "fprintd-fw-guard: not starting fprintd, because the driver would flash the chip now." >&2
      echo "fprintd-fw-guard: with AC connected, run: bash @SELF@ flash" >&2
      exit 1
    fi
    ;;
  *) echo "usage: $0 [check|show]" >&2; exit 2 ;;
esac
GUARD_EOF
  sudo sed -i "s|@SELF@|$SELF|" $GUARD
  sudo chmod 0755 $GUARD
  sudo restorecon $GUARD
}

approve() {
  sudo mkdir -p $STATE_DIR
  sudo chmod 0755 $STATE_DIR
  $GUARD show | sudo tee $APPROVED >/dev/null || die "could not write $APPROVED"
  sudo restorecon -R $STATE_DIR
}

# Read driver log lines on stdin; succeed if the LAST firmware check in them found
# everything up to date and did not start an update.
check_ok() {
  awk '/AAI version available for upgrade/ { aai = sbi = sen = upd = 0; seen = 1 }
       /AAI version matches/ { aai = 1 }
       /SBI version matches/ { sbi = 1 }
       /Sensor firmware versions in file and on device match/ { sen = 1 }
       /Updating ControlVault firmware|FwUpgradeStarted/ { upd = 1 }
       END { exit !(seen && aai && sbi && sen && !upd) }'
}

# Did the driver's last firmware check since the package was installed find the chip up to date?
chip_up_to_date() {
  local since
  since=$(rpm -q --qf '%{INSTALLTIME}' $DRV) || return 1
  journalctl -q -u fprintd.service -u $UNIT --since "@$since" -o short-iso |
    grep -E 'version|Version|Updating ControlVault|FwUpgrade' | tail -8
  journalctl -q -u fprintd.service -u $UNIT --since "@$since" -o cat | check_ok
}

# Make the driver really check the firmware on its next start.
drop_marker() { sudo rm -f $MARKER; }

# Put the marker back as fp-avc.sh sets it up (or leave it to the driver without it).
restore_marker() {
  sudo rm -f $MARKER
  [ -e $TMPF ] && { sudo systemd-tmpfiles --create $TMPF; sudo restorecon $MARKER; }
}

do_apply() {
  rpm -q $DRV || die "the driver is not installed; nothing to guard"
  ! installed || die "the guard is installed already; run remove first"
  say "The driver's last firmware check since it was installed"
  chip_up_to_date || die "the last firmware check did not report the chip as up to date; nothing was changed"
  echo "The chip reported the same firmware as the driver package"
  say "Install the guard"
  write_guard
  sudo mkdir -p "$(dirname $DROP)"
  printf '[Service]\nExecStartPre=%s check\n' $GUARD | sudo tee $DROP >/dev/null
  approve
  sudo systemctl daemon-reload
  sudo systemctl stop fprintd.service
  do_status
  say "Check that the guard lets fprintd start (touch the reader with your $FINGER)"
  fprintd-verify -f $FINGER "$USER"
  journalctl -q -b -o cat --since "-2 min" | grep -E 'avc: +denied' || echo "SELinux denials: none"
}

do_status() {
  say "Guard"
  installed && echo "installed: $GUARD, $DROP" || echo "not installed"
  [ -x $GUARD ] || return 0
  echo "approved:"; sed 's/^/  /' $APPROVED 2>/dev/null || echo "  (none)"
  echo "now:"; $GUARD show | sed 's/^/  /'
  if sudo $GUARD check 2>/dev/null; then echo "result: fprintd may start"; else echo "result: fprintd is blocked"; fi
}

do_test() {
  installed || die "the guard is not installed"
  local since a t0 t1
  say "Simulate a driver update: only the record of the approved packages is changed, never the firmware"
  sudo systemctl stop fprintd.service
  sudo cp -p $APPROVED $APPROVED.test-backup
  echo "simulated driver update" | sudo tee $APPROVED >/dev/null
  # From here on, restore the record however the script ends.
  trap 'sudo mv -f $APPROVED.test-backup $APPROVED' EXIT
  sudo systemctl reset-failed fprintd.service 2>/dev/null
  since=$(date '+%F %T')
  echo
  echo "Next, sudo asks for authentication again. The guard should block fingerprint, so sudo"
  echo "should ask for your PASSWORD straight away. Type it when it asks."
  read -rp "Press Enter to start: " a
  sudo -k
  t0=$(date +%s); sudo true; t1=$(date +%s)
  echo "sudo took $((t1 - t0)) s"
  say "fprintd's log (expected: the guard's message, no firmware version lines)"
  journalctl -q -u fprintd.service --since "$since" -o cat
  if journalctl -q -u fprintd.service --since "$since" -o cat | grep -qiE 'AAI Version|upgrade'; then
    echo "RESULT: FAIL, the driver was loaded"
  else
    echo "RESULT: OK, the driver was not loaded"
  fi
  say "Restore the record"
  sudo mv -f $APPROVED.test-backup $APPROVED && trap - EXIT
  sudo systemctl reset-failed fprintd.service 2>/dev/null
  do_status
  say "Verify with your $FINGER again (expected: verify-match)"
  fprintd-verify -f $FINGER "$USER"
  say "SELinux denials since the start of the test (expected: none)"
  journalctl -q -b -o cat --since "$since" | grep -E 'avc: +denied' || echo none
}

# Wait until the hand-started driver has logged nothing for 45 s.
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

start_manual() {
  drop_marker
  sudo systemctl reset-failed $UNIT 2>/dev/null
  # Its own unit: no time limits; closing the terminal or Ctrl+C does not stop it.
  sudo systemd-run --unit=$UNIT -p TimeoutStartSec=infinity -p TimeoutStopSec=infinity \
    systemd-inhibit --what=sleep:shutdown:idle:handle-lid-switch --mode=block \
      --who="fingerprint firmware" --why="Firmware may be flashing" /usr/libexec/fprintd -t \
    || die "the driver did not start"
  sleep 3
  wait_quiet || die "the driver exited; see: journalctl -u $UNIT"
}

do_flash() {
  installed || die "the guard is not installed"
  rpm -q $DRV || die "the driver is not installed"
  lsusb -d 0a5c:5865 || die "0a5c:5865 not found"
  power_ok || die "fix the power first"
  ! running || die "$UNIT is running already"
  echo
  echo "The driver may now flash new firmware into the chip. A failed flash can break the"
  echo "fingerprint reader for good. Keep AC connected; do not suspend, close the lid,"
  echo "restart or switch off until the script says so."
  yes_or_stop "Start the driver?"
  sudo systemctl stop fprintd.service pcscd.socket pcscd.service

  say "Run 1: the driver flashes the chip if it needs to"
  local since1; since1=$(date '+%F %T')
  start_manual
  journalctl -q -u $UNIT --since "$since1" -o cat | grep -E 'Version|version|upgrade|Upgrade' | tail -12
  sudo systemctl stop $UNIT

  say "Run 2: check that the chip now reports the package's firmware"
  local since; since=$(date '+%F %T')
  start_manual
  local log; log=$(journalctl -q -u $UNIT --since "$since" -o cat)
  sudo systemctl stop $UNIT
  restore_marker
  sudo systemctl start pcscd.socket
  echo "$log" | grep -E 'Version|version'
  if echo "$log" | check_ok; then
    approve
  else
    die "the chip did not report the expected firmware; fprintd stays blocked. Send me: journalctl -u $UNIT"
  fi
  sudo systemctl reset-failed fprintd.service 2>/dev/null
  do_status
  say "Verify with your $FINGER (expected: verify-match)"
  fprintd-verify -f $FINGER "$USER"
  say "Finished. It is safe to suspend and restart again"
}

do_remove() {
  sudo systemctl stop fprintd.service
  sudo rm -f $DROP $GUARD
  sudo rm -rf $STATE_DIR
  sudo rmdir --ignore-fail-on-non-empty "$(dirname $DROP)" 2>/dev/null
  sudo systemctl daemon-reload
  sudo systemctl reset-failed fprintd.service 2>/dev/null
  say "Removed. fprintd starts without the guard again"
}

case "${1:-}" in
  apply) do_apply ;;
  status) do_status ;;
  test) do_test ;;
  flash) do_flash ;;
  remove) do_remove ;;
  *) sed -n '2,12p' "$0" ;;
esac
