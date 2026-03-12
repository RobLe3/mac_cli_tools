# ADR 001: Umbrella Menu and Safe Defaults

## Status

Accepted

## Context

The repository is growing from a handful of stand-alone scripts into a small tool suite. Individual scripts remain useful, but discoverability and safe invocation are becoming a UX problem.

## Decision

Introduce a repo-level launcher script, `mac-cli-tools.zsh`, with:

- a simple interactive menu
- a `--list` mode
- a `--run KEY [args...]` mode
- safe default arguments for higher-risk tools

## Why

- A menu lowers the memory burden for users who do not remember script names.
- Safe defaults reduce the chance of accidental system changes.
- Direct script execution still exists for expert users and automation.

## Consequences

Positive:

- Better discoverability
- Safer first-run experience
- Clearer top-level entry point for the repo

Tradeoffs:

- The umbrella script becomes a small coordination layer that must be maintained
- Safe defaults can hide full behavior unless the user reads the script help or passes custom args

## Rejected alternatives

- Only README links
  Not enough for terminal-first usage.

- A single monolithic script
  Would blur boundaries and make maintenance harder.
