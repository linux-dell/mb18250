# Flatpak password prompt after suspend

**Problem:** after a resume, a dialog sometimes says "Authentication is required to update
metadata". It comes from GNOME Software refreshing Flatpak data.

To check that you have the same problem, look for failed requests after a resume:

```
journalctl -t polkitd | grep Flatpak.metadata-update
```

```
polkitd: Operator of unix-session:1 FAILED to authenticate to gain authorization for action org.freedesktop.Flatpak.metadata-update for system-bus-name::1.105 [/usr/bin/gnome-software --gapplication-service]
```

**Likely cause** (inferred, not proven): `xorg-x11-drv-nvidia-power` turns off the freezing
of user sessions during suspend. GNOME Software can then still send a request while the
machine is going to sleep. The session does not count as active at that moment, so polkit
asks for a password.

Fedora's own Flatpak remote (`fedora`) may be one of the conditions, but it is not enough
to cause the prompt. Four Fedora machines that all have this remote were compared:

| Machine | GNOME Software | Session freezing | Resumes in the log | Failed requests |
|---|---|---|---|---|
| This laptop | yes | off (NVIDIA package) | 9 on 2026-12-19 | 2 that day, 6 since April 2026 |
| Another laptop | yes | on | 245 | 0 |
| Desktop 1 | yes | on | 27 | 0 |
| Desktop 2 | not installed | on | 70 | 0 |

Desktop 2 says little about the cause, because GNOME Software is what sends the request.

There are also reports from AMD users, so the NVIDIA package may not be the only trigger.
Upstream report: [Red Hat bug 2400464](https://bugzilla.redhat.com/show_bug.cgi?id=2400464).

**Workaround:** allow only the two refresh actions without a password. Installing and
removing apps, or changing repositories, is not affected. Create
`/etc/polkit-1/rules.d/49-flatpak-metadata-noprompt.rules` and replace `USERNAME`:

```js
polkit.addRule(function(action, subject) {
    if ((action.id == "org.freedesktop.Flatpak.metadata-update" ||
         action.id == "org.freedesktop.Flatpak.appstream-update") &&
        subject.user == "USERNAME") {
        return polkit.Result.YES;
    }
    return polkit.Result.NOT_HANDLED;
});
```

It takes effect immediately. To check, run this while GNOME Software is running. The output
should contain `result=yes`:

```
pkcheck --action-id org.freedesktop.Flatpak.metadata-update --process $(pgrep -f '^/usr/bin/gnome-software' | head -1)
```

**Status:** polkit applies the rule, but it was only installed on 2026-12-19. Whether the
prompt is gone for good is not yet confirmed.

**Undo:** delete the file.

Do not turn session freezing back on instead. NVIDIA's package disables it to avoid a
deadlock between Xorg and suspend.
