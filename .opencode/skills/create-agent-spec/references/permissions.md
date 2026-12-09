# Agent Permission Profiles & Enforcement

Boundaries are enforced by harness flags where possible. Where enforcement is `partial` or `none`, the `AGENT.md` rules are conventions the agent is asked to follow, not guarantees.

## Profiles

| Profile | Used by | Write | Read | Shell | Web |
|---|---|---|---|---|---|
| `boss` | `big-boss` | whole workspace | all | yes (with approvals) | yes |
| `writer` | `ads-creator`, `copywriter`, `marketer`, `opportunity-finder`, `researcher`, `video-producer`, custom default | `agents/<name>/**` only | workspace | **no** | yes |
| `ops` | `order-ops`, `support-agent`, `chief-of-staff` | `agents/<name>/**` only | workspace | **no** | **no** |
| `analyst` | `analyst`, `qa-reviewer` | `agents/<name>/**` only | workspace | yes (scripts) | no |
| `builder` | `builder` | repo/worktree | all | yes | no |

All profiles **deny** writes to `SecondBrain/raw/**`. `--dangerously-skip-permissions` is never emitted.

## Enforcement Matrix (Profile × Harness)

| Profile | `agy` | `pi` | `claude` *(unverified)* | `codex` *(unverified)* | `opencode` |
|---|---|---|---|---|---|
| `boss` | `partial`: `--settings '{"permissions":{"deny":["write_file(<ws>/SecondBrain/raw/)","write_file(SecondBrain/raw/)"]}}'` | `none` *(no path-deny flag)* | `partial`: `--settings '{"permissions":{"deny":["Edit(SecondBrain/raw/**)","Write(SecondBrain/raw/**)"]}}'` | `none`: `--ask-for-approval on-request` | `none` *(env-only)* |
| `writer` | `partial`: `--sandbox --settings '{"permissions":{"deny":["write_file(<ws>/SecondBrain/raw/)","write_file(SecondBrain/raw/)","command(*)"]}}'` | `partial`: `--tools +grep,+find,+ls --exclude-tools bash,powershell` | `partial`: `--disallowedTools Bash --settings '{"permissions":{"deny":["Edit(SecondBrain/raw/**)","Write(SecondBrain/raw/**)"]}}'` | `partial`: `--sandbox workspace-write --ask-for-approval on-request` | `none` *(env-only)* |
| `ops` | `partial`: `--sandbox --settings '{"permissions":{"deny":["write_file(<ws>/SecondBrain/raw/)","write_file(SecondBrain/raw/)","command(*)","read_url(*)","execute_url(*)","download_url(*)"]}}'` | `partial`: `--no-mcp --tools +grep,+find,+ls --exclude-tools bash,powershell` | `partial`: `--disallowedTools Bash,WebFetch,WebSearch --settings '{"permissions":{"deny":["Edit(SecondBrain/raw/**)","Write(SecondBrain/raw/**)"]}}'` | `partial`: `--sandbox workspace-write --ask-for-approval on-request` | `none` *(env-only)* |
| `analyst` | `partial`: `--sandbox --settings '{"permissions":{"deny":["write_file(<ws>/SecondBrain/raw/)","write_file(SecondBrain/raw/)","read_url(*)","execute_url(*)","download_url(*)"]}}'` | `partial`: `--no-mcp` | `partial`: `--disallowedTools WebFetch,WebSearch --settings '{"permissions":{"deny":["Edit(SecondBrain/raw/**)","Write(SecondBrain/raw/**)"]}}'` | `partial`: `--sandbox workspace-write --ask-for-approval on-request` | `none` *(env-only)* |
| `builder` | `partial`: `--settings '{"permissions":{"deny":["write_file(<ws>/SecondBrain/raw/)","write_file(SecondBrain/raw/)","read_url(*)","execute_url(*)","download_url(*)"]}}'` | `partial`: `--no-mcp` | `partial`: `--disallowedTools WebFetch,WebSearch --settings '{"permissions":{"deny":["Edit(SecondBrain/raw/**)","Write(SecondBrain/raw/**)"]}}'` | `partial`: `--sandbox workspace-write --ask-for-approval on-request` | `none` *(env-only)* |

## Known Gaps

- **No subfolder-only write scoping:** No harness here can enforce "write only to `agents/<name>/**` while keeping the rest of the workspace readable". In `agy`, `Deny > Ask > Allow`, so denying `write_file(<ws>)` would also block `write_file(<ws>/agents/<name>)`.
- **No folder-scoped shell:** No harness scopes shell commands (`analyst`, `builder`) to a specific directory.
- **No peer `hc` messaging for `writer` and `ops`:** Because `Deny > Ask > Allow`, `writer` and `ops` hard-deny shell (`command(*)` in `agy`, `--exclude-tools bash,powershell` in `pi`, `Bash` in `claude`) and therefore cannot run `hc`/`herdr`. They omit the `herdr` skill and coordinate via `OUTBOX/` + `TASKS.md` (`DONE:`/`BLOCKED:`), which `crew-watch` delivers to `big-boss`.
- **`pi` has no path-level write deny CLI flag:** `pi` hard-blocks shell (`--exclude-tools bash,powershell`) and MCP (`--no-mcp`), but cannot path-deny `SecondBrain/raw/` via CLI flags alone, so `SecondBrain/raw/` read-only remains a convention for `pi` agents.
- **Sandboxed `analyst` and `hc` socket:** A sandboxed `agy` (`--sandbox`, used for `analyst`, which allows shell) cannot reach the `hc` Unix socket without a `BypassSandbox` approval. Peer messaging then shows an approval prompt to the human, which is acceptable.
- **`opencode` is env-only:** `opencode --help` and `opencode run --help` expose no per-session config/permission CLI flag; overrides require `OPENCODE_CONFIG` or `OPENCODE_CONFIG_CONTENT`. Because `scripts/perm-flags.sh` only emits CLI args on stdout, it emits nothing and prints `WARN: opencode permissions need env OPENCODE_CONFIG_CONTENT=...` + `ENFORCEMENT=none` on stderr. Do not modify global `~/.config/opencode/opencode.json`.
- **`claude` and `codex` are unverified:** Neither binary is installed on this host; flags are marked `# unverified` in `scripts/perm-flags.sh`.

## How `AGENT.md` Shows Enforcement

Every generated `AGENT.md` includes this line near the top:

```markdown
**Enforcement:** <level> (<harness>, profile <profile>)
```

For example: `**Enforcement:** partial (agy, profile writer)`.

## Verified Sources

- **`agy` CLI flags (`--sandbox`, `--settings`):** `agy --help` output on this host.
- **`agy` `settings.json` keys (`permissions.deny`, `write_file(...)`, `command(*)`, `read_url(*)`, `execute_url(*)`, `download_url(*)`) and `Deny > Ask > Allow` precedence:** Official Antigravity permissions docs (`https://antigravity.google/docs/permissions.md`, sections *Updated permission settings*, *Default CLI system behaviors and guardrails*, and *CLI configuration examples*), referenced by `/home/tal7a/.gemini/antigravity-cli/builtin/skills/antigravity_guide/SKILL.md` and `/home/tal7a/.gemini/antigravity-cli/builtin/skills/antigravity_guide/references/cli.md`.
- **`opencode` CLI flags and env vars (`OPENCODE_CONFIG`, `OPENCODE_CONFIG_CONTENT`):** `opencode --help`, `opencode run --help`, and `/usr/lib/opencode/opencode` on this host.
- **`pi` CLI flags (`--thinking`, `--name`, `--tools`, `--exclude-tools`, `--no-mcp`, `--`):** `pi --help` (`/usr/sbin/pi`) on this host.
