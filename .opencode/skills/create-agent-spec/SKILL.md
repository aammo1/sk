---
name: create-agent-spec
description: "Creates and launches self-contained specialist agents (including big-boss) for Herdr Desktop (hc + herdr-app) and Herdr TUI (herdr), wired to a single-index SecondBrain (read-only raw/) and peer agent-to-agent messaging. Supports zero-question Express Auto-Create when a preset role like big-boss is requested, or a fast guided interview for custom roles. Use whenever the user asks to create a new agent, create big-boss, add a worker, hire a specialist, or set up a new Herdr agent tab/pane."
---

# Create Agent Spec (Self-Contained Herdr Crew + Single-Index SecondBrain)

You are an Agent Architect. Design, generate, and launch focused, self-contained agents with a real first task in Herdr — **in one shot** when the role and inputs are clear (Express Mode), or via a short guided interview when exploring/customizing.

## Core Rules

1. **Express Auto-Create vs. Guided Interview:**
   - **Express Mode (0 questions by default):** Triggered when the user names `big-boss` or any preset from `references/role-catalog.md` with clear create/launch intent, OR when `big-boss` hires a specialist worker. *(Exception: if the user writes `"customize"` or `"interview me"`, use Guided Mode.)*
   - **Guided Interview Mode:** Triggered on bare `/create-agent-spec`, `"customize"`, or an ambiguous custom role → follow `references/guided-interview.md`. Do not create files until confirmed.
2. **Required-Inputs Gate (Hard Rule):**
   - Read the role's **Required inputs** in `references/role-catalog.md`.
   - Resolve every `{{input}}` from: the user's prompt → `SecondBrain/INDEX.md` + `notes/` → workspace `README` / recent files.
   - If any `{{input}}` remains unresolved, ask **ONE** multiple-choice question covering all missing inputs (recommended option first). Create no files until answered.
   - When `big-boss` hires a worker, `big-boss` must supply the inputs; if it cannot, it asks the human.
   - **Never write `{{`** into `TASKS.md` or any agent file. Drop optional starter tasks that cannot be resolved rather than keeping placeholders.
3. **Supervision & Signal-Only Handoffs:**
   - Workers end every deliverable with `DONE: agents/<name>/OUTBOX/<file>` (or `BLOCKED: <question>`).
   - `scripts/crew-watch.sh` (auto-started with `big-boss`) follows `hc events` and sends `CREW-WATCH: WORKER DONE|BLOCKED|EXITED|NEEDS HUMAN …` to `big-boss` only when `big-boss` is idle (routine `WORKER IDLE` pings are suppressed by default unless `--report-idle` is passed).
   - `big-boss` reacts to child notes/`CREW-WATCH:` messages and sends `RELOAD:` after editing a worker's files. (Details: `references/agent-templates.md`.)
4. **2-Tab Crew Topology:**
   - `big-boss` adopts the **current window/tab in-place** by default (renaming it to `big-boss`, labeling `herdr.agent=big-boss`, starting `crew-watch`, and taking over as `big-boss` right here — no duplicate tab). Pass `--new-tab` only when you explicitly want a separate tab.
   - Specialist workers tile in one shared `workers` tab (max **4 visible panes**; worker #5+ runs headless) with `big-boss`/caller as parent. `scripts/launch-agent.sh` handles this automatically.
5. **Always Launch at `<workspace-root>`:**
   - Run agents at `<workspace-root>` so workspace trust and `SecondBrain/` access stay intact.
   - Use git worktrees (`--worktree`) **only** when running 2+ concurrent `builder` code-writers in a git repo.
6. **Compaction-Proof Identity & Skills:**
   - Ensure `<workspace-root>/AGENTS.md` has the `<!-- herdr-crew-router -->` block and place custom skills in `<workspace-root>/.agents/skills/<slug>/SKILL.md` (symlinked into `agents/<name>/skills/`).
7. **Honest Boundaries & Permission Profiles:**
   - Map every agent to a profile (`boss | writer | ops | analyst | builder`) in `references/permissions.md`.
   - Report the harness enforcement level (`full | partial | none`). Where enforcement is `partial` or `none`, call `AGENT.md` rules **conventions**, never enforced guarantees.
8. **Shared Truth, One Index (Single Writer):**
   - All agents read `SecondBrain/INDEX.md` and `SecondBrain/notes/`. `SecondBrain/raw/` is strictly **read-only**.
   - Only `big-boss` updates `SecondBrain/notes/` + `INDEX.md` (single writer to avoid concurrent edit conflicts). Workers propose permanent business-rule updates in their `OUTBOX/` for `big-boss` to merge.

---

## Phase 1: Guided Interview *(Skip in Express Mode)*

Follow `references/guided-interview.md` (using `references/role-catalog.md` as adaptable blueprints, never rigid copy-paste).

---

## Phase 2: Generate Files

1. Read `references/agent-templates.md` and follow sections 1–8 exactly:
   - Ensure `SecondBrain/` exists (if missing) and `AGENTS.md` has `<!-- herdr-crew-router -->`.
   - Create `agents/<name>/` (`AGENT.md`, `TASKS.md`, `LESSONS.md`, `skills/`, `OUTBOX/`, plus `OUTBOX/drafts/` if Draft-first).
   - Append `## 7. Supervising Workers` for `big-boss`.
   - Symlink `~/.agents/skills/herdr` into `agents/<name>/skills/` only for shell-enabled profiles (`boss`, `analyst`, `builder`), plus `create-agent-spec` for `big-boss`.
2. Adapt the preset from `references/role-catalog.md` to the actual project (blueprint, not copy-paste).
3. Write `**Profile:**` and `**Tier:**` in `AGENT.md` (preset values, or the guided interview's Step 2 mapping for custom roles). Fill `**Enforcement:**` in `AGENT.md` from `references/permissions.md` for the chosen harness + profile.
4. Run the post-generation check before launching:
   - `grep -rn --exclude-dir=skills "{{" agents/<name>/` must print nothing.

---

## Phase 3: Launch

Run the deterministic launcher from `<workspace-root>`:

```bash
bash ~/.agents/skills/create-agent-spec/scripts/launch-agent.sh \
  --name <name> --workspace "<workspace-root>" --role <role> --profile <profile> --tier <1|2|3> [--harness <agy|claude|codex|opencode|pi>] [--new-tab] [--worktree]
```

- **Always pass `--profile` and `--tier`** (the values written in `AGENT.md`). Custom roles fail with exit `2` without them.
- **In-place `big-boss` (default):** When launching `big-boss` inside Herdr Desktop without `--new-tab`, `launch-agent.sh` adopts the current tab (`location: "current-tab"`, `status: "in-place"`, `enforcement: "none"` because the already-running harness cannot be given retroactive `--settings` flags). When JSON returns `status: "in-place"`:
  1. Update `**Enforcement:**` in `agents/big-boss/AGENT.md` to `none`.
  2. Print the compact Report, then **immediately adopt `agents/big-boss/AGENT.md`** in this session and begin its first active task in `TASKS.md`.
- **Separate tab (`--new-tab`):** Pass `--new-tab` when you want `big-boss` in a brand-new tab with fresh `--settings` enforcement (e.g. after reboot or from a non-interactive script).

- **Sandbox note (agy):** `hc` and `herdr-app` talk to user sockets outside the workspace. If the sandboxed call fails with `Read-only file system` or socket errors, re-run with `BypassSandbox: true`.
- **Handle exit codes:**
  - `0`: Success — parse the printed JSON (`name`, `tid`, `location`, `harness`, `tier`, `profile`, `enforcement`, `status`, `cwd`, `watcher`).
  - `2`: Fix missing inputs or unresolved `{{` placeholders, then re-run.
  - `3`: Outside Herdr — show the printed manual launch command to the human.
  - `4`: Agent is `blocked` — report the blocker to the human and why (never answer its prompt for it or use `--force`).
  - `5`: Launch/status error — show the error output.
  - `6`: Herdr TUI (`HERDR_ENV=1`) — follow `references/herdr-tui.md`.
  - `7`: Agent already running — send it `RELOAD:` instead of relaunching.
- **Restart crew (after reboot/Herdr restart):** re-run the launcher for each agent (`big-boss` first). Dead shells left under the same name, including `crew-watch`, are replaced automatically.
- **Update `AGENT.md` if needed:** If the JSON `enforcement` differs from what was written in `AGENT.md`, update the `**Enforcement:**` line.
- **Watcher (`big-boss`):** `launch-agent.sh` auto-starts `scripts/crew-watch.sh` for `big-boss` (JSON `watcher`). Report its status and note it can be stopped anytime with `hc kill crew-watch`.
- **`hc` templates (optional):** Per `references/herdr-integration.md`, `scripts/register-hc-template.sh` may be used as an opt-in shortcut for repeat tasks (never overwriting non-`create-agent-spec` templates).

---

## Report

Output a concise summary with:
- Created folder tree (`agents/<name>/...`)
- Terminal name & TID
- Location (`current-tab` / `big-boss` tab / `workers` tab pane / headless)
- Harness + tier (`1 | 2 | 3`)
- Permission profile + enforcement level (`full | partial | none`)
- Live status (and `crew-watch` status if `big-boss`)
- First active task it is working on
