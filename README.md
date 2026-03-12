# mac-cli-tools

`mac-cli-tools` is a small macOS-focused shell toolkit for diagnostics, maintenance, and upgrade guidance.

The repo is intentionally curated. It is not a dump of scripts from a home directory. Each script is meant to be understandable, reusable on other Macs, and safe by default where that is realistic.

## What this repo is for

The suite focuses on jobs that are still awkward with the stock macOS command-line toolset:

- explain why a Mac feels slow, hot, or old
- inspect CPU, thermal, backup, and `scutil` state quickly
- check macOS updates without installing them by accident
- clean up stale virtual interfaces with a dry-run-first workflow

## Safety model

Most scripts are read-only. Two scripts can change system state:

- `scripts/macos_system_update.sh`
  Installs macOS updates only when you do **not** use `--check-only` and you confirm the prompt.

- `scripts/cleanup_idle_utun.zsh`
  Defaults to dry-run from the umbrella launcher. System-changing runs now require either an interactive confirmation or `--yes`. VPN teardown is only allowed with `--nuke-utun`.

This repo is tested and reviewed, but it is not honest to claim any system tool is universally "bug free" or "harmless". State-changing scripts are opt-in and documented as such.

## Requirements

- macOS with built-in tools such as `softwareupdate`, `pmset`, `scutil`, `tmutil`, `diskutil`, and `networksetup`
- `zsh` for most scripts
- `bash` for `scripts/scutil_details.sh`
- optional: `istats` for `scripts/temp_check.zsh`

## Quick start

Clone the repo and list the tools:

```bash
git clone git@github.com:RobLe3/mac_cli_tools.git
cd mac-cli-tools
zsh ./mac-cli-tools.zsh --list
```

Open the umbrella launcher:

```bash
zsh ./mac-cli-tools.zsh
```

Run a script directly:

```bash
zsh scripts/macbook_usage_dashboard.zsh --no-color
```

## Script guide

- `scripts/macbook_usage_dashboard.zsh`
  Read-only. Explains likely comfort issues, what needs attention, and what newer MacBook generations fit next.

- `scripts/macos_system_update.sh`
  Safe first command:
  `zsh scripts/macos_system_update.sh --check-only`
  Installs updates only when you omit `--check-only` and confirm.

- `scripts/cpu_check.zsh`
  Read-only. Shows CPU limits, current load, sleep blockers, blocking processes, and power source.

- `scripts/system_stats.zsh`
  Read-only. Prints a compact hardware and macOS summary.

- `scripts/temp_check.zsh`
  Read-only apart from writing a log file.
  Safe first command:
  `zsh scripts/temp_check.zsh --duration 60 --interval 15`
  Default output goes to `~/mac-cli-tools-logs/`.

- `scripts/scutil_details.sh`
  Read-only apart from writing a report file.
  Safe first command:
  `bash scripts/scutil_details.sh --list-only`
  Default output goes to `~/mac-cli-tools-logs/`.

- `scripts/enumerate_snapshots.zsh`
  Read-only by default. `--with-sizes` may prompt for `sudo` because it uses `du` on backup paths.

- `scripts/cleanup_idle_utun.zsh`
  Start here:
  `zsh scripts/cleanup_idle_utun.zsh --dry-run`
  Use `sudo` only for actual cleanup. `--nuke-utun` is intentionally separate because it can disrupt VPN-related interfaces.

## Output files

Some scripts write reports or logs. To avoid cluttering the repo, defaults go to:

- `~/mac-cli-tools-logs/`
- `/tmp/` for transient update logs

## Verification

The repo includes syntax and smoke checks in `.github/workflows/validate.yml`.

Local verification for this baseline included:

- syntax checks for the launcher and every script
- smoke tests for `--help`, `--list`, and safe runtime paths
- manual review of state-changing behavior in the update and network cleanup scripts

## Docs

- `docs/ux-design-plan.md`
- `docs/ddd-overview.md`
- `docs/bounded-contexts.md`
- `docs/adr/001-umbrella-menu-and-safe-defaults.md`
- `docs/suite-roadmap.md`

## Scope notes

- Generated logs and reports are excluded via `.gitignore`.
- Older experimental or unrelated scripts from the home directory are intentionally not included here.
- Review of `.zshrc` references resulted in one new in-scope tool: `scripts/system_stats.zsh`.
- Claude workflow helpers remain out of scope for this repo.
