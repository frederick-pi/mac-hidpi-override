# Security

`hidpi` asks for administrator rights, so this page lists exactly what it does with them. It is one Bash file,
[`bin/hidpi`](bin/hidpi); please read it before running it.

## What it changes

With `sudo`, and only after showing you the change and asking:

| What | Commands |
|---|---|
| `/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-<hex>/DisplayProductID-<hex>` | `install`, `rm`, `rmdir` (only an empty vendor folder) |
| `DisplayResolutionEnabled` in `/Library/Preferences/com.apple.windowserver` | `defaults write`, `defaults delete` |

As you, without `sudo`: its manifest and backups in `~/.local/share/mac-hidpi-override/`, and a temporary folder that
is deleted when the command ends.

`--yes` skips the question. It does not skip any check.

## What it never does

- Use the network. A test fails if a network command or any URL other than the plist DTD line appears in the script.
- Install login items, LaunchAgents or anything that keeps running.
- Touch `/System`, System Integrity Protection, or the settings of other apps.
- Delete or replace a file it cannot account for. `disable` refuses when the file's SHA-256 differs from the
  manifest, and `enable` backs up whatever it replaces. It also refuses symbolic links at the target.

## Limits

- The manifest and backups belong to your user account. They protect against mistakes, not against other software
  already running as you.
- `OVERRIDES_BASE`, `STATE_DIR`, `SUDO`, `DEFAULTS_CMD`, `SYSTEM_PROFILER_CMD` and `IOREG_CMD` can be set in the
  environment. They exist for the tests; leave them unset. The paths and commands printed before the question are
  the ones that will be used.

## Reporting a problem

Please use **Report a vulnerability** on the repository's Security tab rather than a public issue. Only the latest
version is supported.
