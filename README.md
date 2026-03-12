# mac-cli-tools

Small macOS command-line utilities for diagnostics, maintenance, and upgrade planning.

This repository is intentionally scoped. It is not a mirror of the home directory. Only selected Mac-focused scripts are included.

## Included scripts

- `scripts/macbook_usage_dashboard.zsh`
  Explains whether a MacBook is still comfortable to use, what the likely issue is, and what newer MacBook models make sense.

- `scripts/macos_system_update.sh`
  Checks for macOS system updates, shows recent macOS update history, and installs available system updates.

- `scripts/cpu_check.zsh`
  Quick snapshot of CPU limits, sleep blockers, top CPU consumers, and current power source.

- `scripts/temp_check.zsh`
  Logs thermal data over time and summarizes temperature, fan behavior, and throttling.
  Requires `istats`.

- `scripts/scutil_details.sh`
  Dumps `scutil` key details to a text file for troubleshooting network and system configuration state.

- `scripts/enumerate_snapshots.zsh`
  Enumerates APFS and Time Machine snapshots and provides a short backup summary.

- `scripts/cleanup_idle_utun.zsh`
  Safely cleans idle or orphaned virtual network interfaces and related network services on macOS.
  Read the usage help before running it with `sudo`.

## Usage

Run a script directly, for example:

```bash
zsh scripts/macbook_usage_dashboard.zsh --no-color
```

Some scripts require:

- `sudo`
- macOS built-in utilities such as `softwareupdate`, `tmutil`, `diskutil`, `scutil`, and `pmset`
- optional third-party tools such as `istats`

## Notes

- Generated logs and reports are excluded via `.gitignore`.
- Older experimental or unrelated scripts from the home directory are intentionally not included here.
