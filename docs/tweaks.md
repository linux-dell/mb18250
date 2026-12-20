# Optional tweaks

Nothing here fixes a fault. These are matters of taste, so pick what suits you.

## Boot screen size (Plymouth)

By default, the text and logo on the boot screen (including the disk unlock prompt) are
very small. They can be made larger, but then they are very large. There is nothing in
between:

| Setting | Scale | Result on this display |
|---|---|---|
| Default | 1x | Very small |
| `plymouth.force-scale=2` | 2x | Very large |

**Why:** Plymouth scales only by whole numbers, and picks 1x or 2x from the display's pixel
density. For a built-in display of this size, it switches to 2x above about 219 PPI
(1.625 x 135, from the source of version 26.134.222). This 18-inch 2560x1600 panel has
about 168 PPI, so it stays at 1x. The ideal scale by the same formula would be about
1.25x, which Plymouth cannot do. The GNOME desktop is not affected, because it supports
fractional scaling.

**To use 2x**, then reboot:

```
sudo grubby --update-kernel=ALL --args="plymouth.force-scale=2"
```

**To go back to the default**, then reboot:

```
sudo grubby --update-kernel=ALL --remove-args="plymouth.force-scale=2"
```
