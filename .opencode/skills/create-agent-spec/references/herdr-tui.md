# Launching in Herdr TUI (HERDR_ENV=1)

Used only when `HERDR_ENV=1` is set (Herdr TUI session via the `herdr` CLI). `scripts/launch-agent.sh` does not automate the TUI (it exits with code 6). Follow these steps manually. Flags or output shapes marked ⚠ are unverified — run `herdr <subcommand> --help` before using them.

Follow `~/.agents/skills/herdr/SKILL.md` with the same 2-tab (`big-boss` + `workers` multi-pane) topology:

1. **Auto-detect harness (`--kind`):** Inspect `herdr agent get "$HERDR_PANE_ID"` (`.result.agent.kind`) or `herdr agent`.
2. **Create layout at `<workspace-root>` (`--cwd "<workspace-root>"`):**
   - **For `big-boss`:** Adopt the current tab in-place by renaming it `big-boss` (`herdr tab rename "$HERDR_TAB_ID" big-boss`) and taking over `agents/big-boss/AGENT.md` in the current session — or, if a separate tab is requested, create one (`herdr tab create --workspace "$HERDR_WORKSPACE_ID"`), read `.result.root_pane.pane_id`, and `cd "<workspace-root>"` if needed.
   - **For specialist workers (shared `workers` tab with split panes):**
     Check `herdr tab list --workspace "$HERDR_WORKSPACE_ID"`:
     - If no `workers` tab exists yet, create it (`herdr tab create --workspace "$HERDR_WORKSPACE_ID"`), rename it `workers` (`herdr tab rename <TAB_ID> workers` — verified via `herdr tab rename --help`), and use its `.result.root_pane.pane_id`.
     - If the `workers` tab already exists, inspect its panes (`herdr pane list --workspace "$HERDR_WORKSPACE_ID"`), pick a pane inside `workers`, check geometry (`herdr pane layout --pane <target-pane>` — ⚠ output shape unverified without a live `HERDR_ENV=1` socket), and split `right` (if wide) or `down` (if tall) with `--cwd "<workspace-root>" --no-focus`.

### Tier & permissions

- **Effort tier flags** (pass after `--` in `herdr agent start`):
  - **Tier 1 (`big-boss`):** `agy` (none), `pi --thinking high`, `claude` (none), `codex --no-daemon`, `opencode` (none)
  - **Tier 2 (`builder`, `qa-reviewer`, `analyst`, `researcher`, `marketer`, `opportunity-finder`, `custom`):** `agy --effort medium`, `pi --thinking medium`, `claude --model sonnet`, `codex --no-daemon -c model_reasoning_effort="medium"`, `opencode` (none)
  - **Tier 3 (`ads-creator`, `copywriter`, `order-ops`, `support-agent`, `video-producer`, `chief-of-staff`):** `agy --effort low`, `pi --thinking low`, `claude --model haiku`, `codex --no-daemon -c model_reasoning_effort="low"`, `opencode` (none)
- **Permission args:** Run `scripts/perm-flags.sh <harness> <profile> <workspace> <name>`. It prints one CLI argument per line on stdout and `ENFORCEMENT=<level>` on stderr. Append those args after `--` alongside the tier flags.

3. **Start & prompt the agent (with cost-tiered & permission native args after `--`):**
   Verified via `herdr agent start --help`: `herdr agent start <NAME> --kind <KIND> --pane <ID> [OPTIONS] [-- [AGENT_ARG]...]`
   ```bash
   herdr agent start <agent-name> --kind <harness> --pane <pane-id> -- <tier-and-perm-args...>
   herdr agent prompt <agent-name> "Your home folder is agents/<agent-name>/. Read agents/<agent-name>/AGENT.md, agents/<agent-name>/TASKS.md, agents/<agent-name>/LESSONS.md, and SecondBrain/INDEX.md, then start the first active task."
   ```
4. **Report live status:** Print the folder tree, tab + pane ID, live agent name, harness kind, and confirm it is running.
