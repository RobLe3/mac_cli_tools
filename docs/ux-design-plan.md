# UX Design Plan

## Goal

Make the collection approachable for terminal users who want a guided entry point, while still preserving direct script execution for advanced use.

## User types

- Casual Mac owner
  Wants a short explanation, safe defaults, and clear next steps.

- Power user
  Wants fast access to diagnostics and maintenance tools without remembering exact script names.

- Maintainer
  Wants a repo structure that makes it obvious which script belongs to which part of the collection.

## UX principles

- Safe first
  Destructive or system-changing tools should default to non-destructive modes from the umbrella menu.

- Plain language before raw metrics
  Scripts should explain what a finding means before dumping internal counters.

- One job per script
  Each tool should have a narrow purpose and a small set of flags.

- Direct access remains available
  The menu is a launcher, not a replacement for direct CLI usage.

## Menu behavior

- Present a short list of tool names plus descriptions.
- Use safe defaults in the menu for scripts that can modify system state.
- Allow custom arguments when the user knows exactly what they want.
- Keep the menu loop short and predictable.

## Current safe defaults

- `updates` runs with `--check-only`
- `network-cleanup` runs with `--dry-run`
- `thermal` runs with a shorter timed sample than the raw script default
- `scutil` runs with `--list-only`

## Next UX improvements

- Add a search mode for large tool collections
- Add tags in the menu such as `safe`, `sudo`, `writes-file`, `slow`
- Add a compact post-run summary with the log path or output file path
- Add a `favorites` concept once the tool count grows
