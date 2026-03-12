# DDD Overview

This repository is small, but it already benefits from a domain model so the tool set does not turn into an unstructured folder of shell scripts.

## Core domain

Local macOS operational tooling:

- inspect the current machine
- explain findings clearly
- perform small maintenance tasks safely

## Supporting domains

- update orchestration
- thermal and CPU diagnostics
- network interface hygiene
- snapshot and backup visibility
- machine upgrade guidance

## Aggregates

- Tool
  A single executable script with a narrow purpose, flags, and output contract.

- Tool Collection
  The curated set of scripts exposed through the README and umbrella menu.

- Invocation Policy
  The safety posture that decides whether a tool should run directly, in dry-run mode, or in check-only mode from the menu.

## Ubiquitous language

- Safe default
  The least risky way to run a script from the umbrella menu.

- Direct invocation
  Running a script manually with full flags, outside the menu.

- Bounded context
  A part of the repo with a clear operational theme, such as diagnostics or maintenance.

## Inclusion rule

A script belongs in this repo when it is:

- macOS-focused
- useful outside a single personal project
- understandable without private local context

Review of `.zshrc` references found one clear candidate that fit this rule:

- the `stats` alias, now promoted into `scripts/system_stats.zsh`

Other `.zshrc` script references, mainly Claude workflow helpers, remain out of scope because they belong to a different operational domain.
