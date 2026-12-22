#!/bin/bash
# Temporary fix for the SELinux denials of Broadcom's fingerprint driver.
# The driver keeps two cache files in /run, where fprintd may not create files.
# This creates just these two files at boot with a label fprintd may already use,
# and lets the service write to them. No new SELinux allow rule is added.
# Side effect: while bcm_fw_status.txt exists, the driver skips its firmware check,
# so it no longer checks or updates the firmware on its own (fp-guard.sh flash does).
#   bash fp-avc.sh apply     set it up and test it
#   bash fp-avc.sh remove    undo everything
set -u
FILES="/run/bcm_fw_status.txt /run/bcm_cert_cache.dat"
TYPE=fprintd_var_lib_t
TMPF=/etc/tmpfiles.d/fprintd-broadcom.conf
DROP=/etc/systemd/system/fprintd.service.d/broadcom-cache.conf

say() { printf '\n== %s\n' "$*"; }
die() { printf '\nSTOPPED: %s\n' "$*" >&2; exit 1; }
[ "$(id -u)" != 0 ] || die "run this as your normal user, not with sudo"

denials() {
  journalctl -q -b --since "$1" -o cat | grep -E 'avc: +denied' | grep fprintd
}

apply() {
  local f since
  rpm -q libfprint-2-tod1-broadcom-cv3plus || die "the driver is not installed"
  [ ! -e $TMPF ] && [ ! -e $DROP ] || die "already applied; run remove first"
  sudo systemctl stop fprintd.service
  for f in $FILES; do
    sudo semanage fcontext -a -t $TYPE "${f//./\\.}" || die "semanage failed for $f; run remove"
  done
  sudo mkdir -p "$(dirname $DROP)"
  for f in $FILES; do echo "f $f 0600 root root -"; done | sudo tee $TMPF >/dev/null
  { echo '[Service]'; for f in $FILES; do echo "ReadWritePaths=-$f"; done; } | sudo tee $DROP >/dev/null
  sudo systemd-tmpfiles --create $TMPF || die "systemd-tmpfiles failed; run remove"
  sudo restorecon -v $FILES
  sudo systemctl daemon-reload
  # sudo may have started fprintd again: stop it, so that it starts with the new settings.
  sudo systemctl stop fprintd.service
  sleep 2; since=$(date '+%F %T')

  say "Touch the reader with the enrolled finger (1 of 2)"
  fprintd-verify "$USER"
  say "Files (the driver should have written to them)"
  ls -lZ $FILES
  sudo systemctl stop fprintd.service
  say "Touch the reader with the enrolled finger (2 of 2, with the files from the first run)"
  fprintd-verify "$USER"
  sleep 1
  say "SELinux denials since the change (expected: none)"
  denials "$since" || echo none
  say "Driver messages about its files (expected: none)"
  journalctl -q -b -u fprintd.service --since "$since" -o cat | grep -iE 'returned error|cache' || echo none
  say "Done. Next: bash $(dirname "$(readlink -f "$0")")/fp-guard.sh apply"
}

remove() {
  local f
  sudo systemctl stop fprintd.service
  for f in $FILES; do sudo semanage fcontext -d "${f//./\\.}"; done
  sudo rm -f $TMPF $DROP $FILES
  sudo rmdir --ignore-fail-on-non-empty "$(dirname $DROP)" 2>/dev/null
  sudo systemctl daemon-reload
  say "Removed"
}

case "${1:-}" in
  apply) apply ;;
  remove) remove ;;
  *) sed -n '2,7p' "$0" ;;
esac
