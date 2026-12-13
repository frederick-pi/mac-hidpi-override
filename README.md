# mac-hidpi-override

Sharp HiDPI ("Retina") scaling for external monitors below 4K on Apple Silicon Macs. One Bash script, no app, nothing
running in the background.

## The problem

macOS offers HiDPI scaling only on external monitors of roughly 4K and up. On a 2560×1600 or 2560×1440 monitor you get
two choices:

- the native resolution, which is sharp but tiny on a small panel;
- a larger "looks like" size such as 1600×1000, which macOS draws at 1× and stretches, so text is blurry.

With HiDPI, macOS draws 1600×1000 at 3200×2000 and scales that down to the panel. Same size on screen, much sharper
text.

## How it works

At boot, macOS reads optional override files for each monitor model:

```
/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-<hex>/DisplayProductID-<hex>
```

`hidpi` writes one for your monitor, listing extra sizes under `scale-resolutions`. Each entry is 12 bytes: the width
and height to draw (twice the "looks like" size) and a HiDPI flag, as big-endian 32-bit integers.

| Looks like | Drawn at | Bytes |
|---|---|---|
| 1280×720 | 2560×1440 | `00000A00 000005A0 00000001` |
| 1680×1050 | 3360×2100 | `00000D20 00000834 00000001` |

It also turns on the `DisplayResolutionEnabled` setting in `/Library/Preferences/com.apple.windowserver`.

Apple does not document this mechanism, so a macOS update could change or drop it.

## Install

You need an Apple Silicon Mac. The script uses only tools that come with macOS.

```bash
git clone <this repository's URL>
cd mac-hidpi-override
```

Read [`bin/hidpi`](bin/hidpi), then run it from the folder. Don't put `sudo` in front; it asks for your password when
it needs it.

## Usage

```bash
bin/hidpi detect             # your external monitors, their IDs and native resolution
bin/hidpi enable --dry-run   # show exactly what would be installed; writes nothing
bin/hidpi enable             # show it, ask, install
```

Reboot. Then open **System Settings > Displays**, select the monitor, turn on **Show all resolutions** and pick a size.

`enable` finds the monitor by itself when only one external display is connected. With more than one, or to set up a
monitor that isn't connected, give its details:

```bash
bin/hidpi enable --vendor 4a8b --product 0 --native 2560x1600
```

| Option | |
|---|---|
| `--sizes 1680x1050,1600x1000` | Add these "looks like" sizes instead of the defaults. None may be larger than native. |
| `--name "Travel monitor"` | The name macOS shows for the monitor. |
| `--dry-run` | Print the path, plist and decoded sizes, and write nothing. |
| `--yes` | Don't ask for confirmation. |
| `--force` | Allow vendor 610 (Apple), which is refused otherwise. |

The default sizes match the panel's shape, leaving out any larger than native:

- **16:10:** 2048×1280, 1920×1200, 1728×1080, 1680×1050, 1600×1000, 1440×900, 1280×800
- **16:9:** 2560×1440, 2048×1152, 1920×1080, 1680×945, 1600×900, 1440×810, 1280×720
- **Other shapes** (ultrawide, 3:2): no defaults; pass `--sizes`

**Tip:** on a 16" 2560×1600 monitor, 1728×1080 makes text and controls the same physical size as on a 14" MacBook Pro
at its default 1512×982 (both about 127 points per inch). 1680×1050 is about 2.5% larger.

`bin/hidpi status` lists the installed overrides, their sizes, and whether each file is still as installed.

## Undo

```bash
bin/hidpi disable
```

Then reboot. This removes the override, or puts back the one that was there before, and returns
`DisplayResolutionEnabled` to its previous value. It works without the monitor connected. Backups stay in
`~/.local/share/mac-hidpi-override/backups/`.

To undo it by hand, delete the file `hidpi status` shows and reboot:

```bash
sudo rm /Library/Displays/Contents/Resources/Overrides/DisplayVendorID-<hex>/DisplayProductID-<hex>
```

## Safety

- Every privileged change is printed first and needs your confirmation.
- `sudo` is used only to install or remove the override and to change that one setting.
- The plist is checked with `plutil` before it is installed, and `install` swaps it in as a whole file.
- An existing override is backed up before it is replaced, and a backup is never overwritten.
- If a step fails, run the same command again; every step can be repeated.
- `disable` removes a file only if its SHA-256 matches the one recorded at install. If the file has changed, it warns
  and leaves it alone.
- No network access, login items, LaunchAgents or background processes. `/System` and SIP are never touched.

[SECURITY.md](SECURITY.md) has the full list.

## Troubleshooting

**The new sizes are missing.** Reboot; logging out is not enough. Then turn on **Show all resolutions** in
System Settings > Displays. If they are still missing, compare the IDs in `hidpi detect` and `hidpi status`: some
monitors report different IDs on HDMI and USB-C, and each needs its own override.

**The refresh rate dropped.** Check it in System Settings > Displays after picking a size; a 144 Hz monitor should
still say 144 Hz. If the rate you want isn't offered, try a smaller size: larger ones have more pixels to draw.

**Another monitor got the sizes too.** Overrides apply to a model, not to a single unit. Cheaper monitors often leave
their IDs at the display controller's default (product ID `0`, for example), so unrelated models can share them.

**`disable` says the file has changed.** Something edited or replaced it after `enable`. Look at it with
`plutil -p <file>`, and delete it yourself if you don't need it.

## Development

```bash
brew install bats-core shellcheck
make lint test
```

The tests run against a temporary folder with stand-ins for `sudo`, `defaults`, `system_profiler` and `ioreg`, so they
never change your Mac. They also run on Linux, where a small Python script stands in for `plutil`.

## Credits

The approach comes from [machidpi](https://github.com/ac50/machidpi) by ac50 (MIT), specifically
[`scripts/native-hidpi.sh`](https://github.com/ac50/machidpi/blob/3d105b0f18cc2522e27028bc1a1ee4b6ff1ef7d6/scripts/native-hidpi.sh).
This is a separate implementation.

[MIT License](LICENSE)
