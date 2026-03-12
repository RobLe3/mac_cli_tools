# Bounded Contexts

## Diagnostics

Purpose:
Observe current machine state and explain what is happening.

Scripts:

- `scripts/macbook_usage_dashboard.zsh`
- `scripts/cpu_check.zsh`
- `scripts/temp_check.zsh`
- `scripts/system_stats.zsh`

## System State and Inventory

Purpose:
Inspect configuration and backup state without changing the system.

Scripts:

- `scripts/scutil_details.sh`
- `scripts/enumerate_snapshots.zsh`

## Maintenance

Purpose:
Apply or prepare system maintenance work.

Scripts:

- `scripts/macos_system_update.sh`

## Network Hygiene

Purpose:
Find and clean stale virtual network interfaces and related service records.

Scripts:

- `scripts/cleanup_idle_utun.zsh`

## Coordination

Purpose:
Provide entry points and navigation across contexts.

Scripts:

- `mac-cli-tools.zsh`

## Out of scope for this repo

- Claude or OpenRouter workflow wrappers from `.zshrc`
- project-specific developer helpers
- personal aliases that are not standalone macOS utilities
