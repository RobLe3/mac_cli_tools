# Suite Roadmap

## Goal

Turn this repository from a handful of useful scripts into a small macOS operator toolkit that solves problems Apple leaves awkward in the default command-line toolset.

## What is missing today

- Storage pressure diagnosis
  macOS shows used space, but it is still awkward to answer "what is eating space, what is safe to clean, and what is probably system-managed".

- Background load inspection
  It is still too hard to explain why a Mac stays hot, drains battery, or refuses to sleep when the cause is launch agents, login items, sync clients, or assertions.

- Network triage
  When connectivity is broken, the built-in tools exist, but there is no single workflow that checks DNS, default route, captive portal behavior, VPN interference, and common interface state.

- Backup health clarity
  `tmutil` can list data, but it does not give a short answer to "is backup healthy, stale, stuck, or missing".

- Package and developer tool hygiene
  Many Macs accumulate stale Homebrew formulae, Xcode command-line tool mismatches, or broken symlinks, and the stock tooling does not summarize that well.

## Candidate next tools

- `storage_pressure_report.zsh`
  Explain free space, purgeable space, local snapshots, large user directories, and likely cleanup wins in plain English.

- `sleep_blockers_report.zsh`
  Combine `pmset -g assertions`, recent wake reasons, and common blocker processes into a single diagnosis.

- `network_triage.zsh`
  Check interface status, DNS resolvers, default route, gateway reachability, captive portal hints, and recent VPN-style utun usage.

- `backup_health_report.zsh`
  Summarize last successful backup, destination state, local snapshot churn, and obvious failure patterns.

- `brew_health_check.zsh`
  Report outdated formulae, broken links, duplicate toolchains, and whether Homebrew is contributing to system clutter.

- `launchd_audit.zsh`
  List non-Apple launch agents and daemons, highlight suspicious restart loops, and show what runs at login.

## Prioritization

1. `sleep_blockers_report.zsh`
   It complements `cpu_check.zsh` and turns an existing pain point into a more complete diagnosis.

2. `storage_pressure_report.zsh`
   Disk pressure is one of the most common everyday Mac problems and still poorly explained by default tools.

3. `network_triage.zsh`
   Connectivity debugging remains fragmented and painful for both casual users and power users.

4. `backup_health_report.zsh`
   Backup status matters, but it is slightly less urgent than heat, storage, and connectivity issues.

5. `brew_health_check.zsh`
   Valuable for developer machines, but less universal than the items above.

## Inclusion rule for new tools

- The script must solve a recurring macOS problem.
- The script must work without private local context.
- The script should explain findings in plain English, not only print raw command output.
- The script should have a safe read-only mode by default.
