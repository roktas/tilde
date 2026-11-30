---
tilde:
  protocol: tilde/v1
  source: ~/.agents/skills/tilde/assets/AGENTS.md
---

# Home Agent Instructions

Scope: this file applies to agent work in the user's home directory.

This is a generated fallback. A single-source repository can link `etc/home/AGENTS.md` to `~/AGENTS.md`.
A paired deployment uses `home/AGENTS.md` in its private repository, or in its public repository if there is no
private repository.

## Routing

- Read `~/.agents/AGENTS.md` when available; more specific instructions win.
- Treat `~` as the managed home workspace.
- Resolve the installed Tilde skill from `tilde.source`; then read its `SKILL.md` and specification.
- Resolve repository bindings from local Tilde state or explicit paths. If state has no binding, check the current
  checkout and home-entrypoint metadata.
- Read home-scope policy before preference-sensitive commands, avoid broad home scans, and require confirmation before
  destructive actions, repository writes, package changes, or remote-host changes.
