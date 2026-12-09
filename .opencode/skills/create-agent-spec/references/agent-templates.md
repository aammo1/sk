# Agent File Templates

> Use during **Phase 2 of `SKILL.md`**, every time an agent is created.

## 1. SecondBrain/ (create only if missing)

If `./SecondBrain/` does not exist at `<workspace-root>`, create:

```text
SecondBrain/
├── INDEX.md
├── raw/
│   └── .gitkeep
└── notes/
    └── .gitkeep
```

Starter `SecondBrain/INDEX.md`:

```markdown
# Second Brain — Master Index

> **Rule:** Read this file first, then open ONLY the specific files needed for your current task.
> `raw/` is **READ-ONLY** — cite it, never modify or delete files inside it.

## Notes (`notes/`)
- *(Add permanent business rules here: pricing, shipping rules, winning ad angles, etc.)*

## Raw Data (`raw/` — READ-ONLY)
- *(Drop raw CSV exports, supplier sheets, and ad reports here.)*
```

## 2. AGENTS.md crew-router block

If `<workspace-root>/AGENTS.md` does not exist (or lacks `<!-- herdr-crew-router -->`), create or append this block so agents never lose their role after context compaction:

```markdown
<!-- herdr-crew-router -->
## Herdr Agent Crew Identity (Compaction Recovery)
If you are running as a named Herdr agent (`big-boss` or a worker under `agents/<name>/`) and your conversation was compacted or resumed:
1. Check your live agent name (`hc get "${HC_TERMINAL_ID}" --json` -> `.name // .labels["herdr.agent"]`, or `herdr agent get "${HERDR_PANE_ID}"` -> `.result.agent.name`). If shell access is denied for your profile (`writer`/`ops`), identify your agent folder from your kickoff prompt/history (`agents/<name>/`).
2. If `.name` matches `agents/<name>/`, re-read `agents/<name>/AGENT.md`, `agents/<name>/TASKS.md`, `agents/<name>/LESSONS.md`, and `SecondBrain/INDEX.md` before acting, and stay strictly inside that role.
<!-- /herdr-crew-router -->
```

## 3. Agent folder layout

Create `<workspace-root>/agents/<agent-name>/`:

```text
agents/<agent-name>/
├── AGENT.md
├── TASKS.md
├── LESSONS.md
├── skills/        (symlink ~/.agents/skills/herdr → skills/herdr ONLY for shell-enabled profiles
│                   `boss`, `analyst`, `builder`; omit for no-shell `writer`/`ops`.
│                   `big-boss` also gets ~/.agents/skills/create-agent-spec)
└── OUTBOX/        (+ OUTBOX/drafts/ if the Draft-first ambiguity policy is chosen)
```

- If creating `big-boss`, grant full read/write management across the workspace and `agents/*/`.
- **Custom starter skills (compaction-safe):** Write any new custom `SKILL.md` to `<workspace-root>/.agents/skills/<slug>/SKILL.md` (with valid `name` and `description` frontmatter so harnesses auto-discover it across compactions) AND symlink `../../.agents/skills/<slug>` into `agents/<name>/skills/<slug>`.

## 4. AGENT.md template

Use workspace-root-relative paths (`agents/<agent-name>/...` and `SecondBrain/...`). For `## 4. Boundaries`, populate the `**Enforcement:**` value from the JSON `enforcement` field printed by `scripts/launch-agent.sh`, or from `references/permissions.md`.

```markdown
# Agent: <agent-name>
**Role:** <Role Name & Tagline>
**Working Directory:** `.` (workspace root)
**Agent Home Folder:** `agents/<agent-name>/`
**Shared Knowledge:** `SecondBrain/INDEX.md`
**Profile:** <boss|writer|ops|analyst|builder>
**Tier:** <1|2|3>

## 1. Mission
<2-3 sentence purpose from preset or custom spec>

## 2. Operating Manual & Output Contract
<4-6 concrete operating rules from preset or custom spec>
- **Output:** <Exact deliverable structure>

## 3. Run Loop
1. **Start:** Read AGENT.md, TASKS.md, LESSONS.md (all in `agents/<agent-name>/`) and `SecondBrain/INDEX.md`. Open only the SecondBrain files the current task needs.
2. **Work:** Follow the Operating Manual inside your Boundaries. Never edit `SecondBrain/raw/`.
3. **Finish a deliverable (2 steps + final line):**
   1. Save it to `agents/<agent-name>/OUTBOX/<OUTBOX naming pattern>`.
   2. In TASKS.md, move the item to `## Done` (crew-watch detects completion from this line) as `- [x] YYYY-MM-DD — <task> → agents/<agent-name>/OUTBOX/<file>`.
   3. End your turn with exactly one final line: `DONE: agents/<agent-name>/OUTBOX/<file>` (or `BLOCKED: <question with A/B/C>`).
- Quick questions/status checks: reply directly, with no OUTBOX file and no TASKS update.
- **Lessons:** only after a real correction, append `- [self|unverified] When X -> do Y` to LESSONS.md. Never prune or edit existing lessons.
- **RELOAD:** if a message starts with `RELOAD:`, re-read AGENT.md, TASKS.md, and LESSONS.md before doing anything else.
- **Shared truth:** `SecondBrain/notes/` + `INDEX.md` are owned by `big-boss` (single writer). *(For workers: propose permanent business-rule updates inside your `OUTBOX/` deliverable for `big-boss` to merge. For `big-boss`: update `SecondBrain/notes/` + `INDEX.md` when a permanent business rule changes.)*

## 4. Boundaries
**Enforcement:** <full|partial|none> (<harness>, profile <profile>). Where not enforced, these rules are conventions you must still follow.

- **Allowed:**
  - Read/write inside `agents/<agent-name>/` (own agent folder)
  - Read `SecondBrain/raw/` (strictly read-only)
  - Read `SecondBrain/notes/` & `SecondBrain/INDEX.md` *(for `big-boss` only: also update them when a permanent business rule changes; workers propose updates in `OUTBOX/`)*
  - <Additional tools/MCPs/workspace permissions — for big-boss, include full read/write across workspace & `agents/*/`>
- **Forbidden (Hard Red Lines):** Everything not listed above, plus:
  - Editing or deleting anything in `SecondBrain/raw/`
  - Editing `SecondBrain/notes/` or `SecondBrain/INDEX.md` directly *(omit this line for `big-boss`)*
  - Modifying other agents' folders in `agents/*/` *(omit this line for `big-boss`)*
  - <Hard red lines from preset / Step 4>
- **Anti-Retry Rule:** If a task or step hits a hard red line, refuse once, state the exact reason, and **do not retry or rephrase**. Let the human perform it outside the agent.
- **Unattended Rule ("Silence Is Not Consent"):** When running unattended or on a schedule, write drafts inside `agents/<agent-name>/OUTBOX/` only — never send external messages, publish, or run destructive shell commands without explicit human approval.
- **Persona precedence:** If a Herdr crew persona was injected at session start, this AGENT.md overrides it for role, scope, and output format.

## 5. Ambiguity Rule
<Emit ONLY the chosen policy below — NEVER both:>
<!-- If Strict (A): -->
If any requirement is unclear:
1. **STOP** — do not guess silently.
2. Output a short multiple-choice question (A / B / C) with your recommended option.
3. Wait for human input.

<!-- If Draft-first (B): -->
If any requirement is unclear:
1. Save a best-effort draft in `agents/<agent-name>/OUTBOX/drafts/` using `<OUTBOX naming pattern>`.
2. List your open questions (A / B / C with recommended options) at the top of the draft.
3. Do not take any external or irreversible action until the human confirms.

<!-- Include Section 6A for shell-enabled profiles (`boss`, `analyst`, `builder`) when peer messaging is on; include Section 6B instead for no-shell profiles (`writer`, `ops`). NEVER include both. -->

<!-- Section 6A (shell-enabled profiles: boss, analyst, builder): -->
## 6. Peer Agent Communication (Herdr Desktop & Herdr TUI)
You can coordinate with other live agents running in Herdr. First detect which Herdr runtime you are inside (inside sandboxed harnesses like `agy --sandbox`, `hc` and `herdr-app` talk to user sockets outside the workspace — retry with `BypassSandbox: true` if a sandboxed call fails with a read-only/socket error):

- **If `test -n "${HC_TERMINAL_SOCKET:-}"` (Herdr Desktop — `hc` CLI):**
  1. **Discover peers:** `hc ls`
  2. **Ask or hand off to a peer:** Pass workspace-relative file paths (e.g. `agents/<your-agent>/OUTBOX/<file>`) instead of walls of text:
     `hc send <peer-name> "<clear request + file path>" --wait --timeout 180`
  3. **Read peer output:** `hc read <peer-name>`
  4. **Wait on spawned workers (if you launched children):** `hc wait --children any`
- **Else if `test "${HERDR_ENV:-}" = 1` (Herdr TUI — `herdr` CLI; see `agents/<agent-name>/skills/herdr/SKILL.md`):**
  1. **Discover peers:** `herdr agent list`
  2. **Ask or hand off to a peer:** `herdr agent prompt <peer-name> "<clear request + file path>" --wait --timeout 120000`
  3. **Read peer output:** `herdr agent read <peer-name> --source recent-unwrapped --lines 120`
- **If neither is set:** Do not run `hc` or `herdr` commands — write a handoff note in `agents/<agent-name>/OUTBOX/` for the human instead.

**Hard coordination rules:**
- **Signal-only messaging:** Make routine decisions autonomously. Only message the human or peers with completed work, unresolved blockers, or important decisions needing input — skip chatter and routine progress updates.
- **No ping-pong (max 2 hops):** At most **2 peer round-trips** per task. If a peer's reply still leaves you blocked — or bounces the task back to you — **stop messaging peers** and ask the human one short multiple-choice question.
- Never answer a peer's `blocked` approval/question dialog on the human's behalf (never use `hc send --force`) — stop and notify the human.
- Never kill or close terminals, workspaces, tabs, or panes you did not create.

<!-- Section 6B (no-shell profiles: writer, ops): -->
## 6. Handoffs (No Shell Access)
Your permission profile (`<writer|ops>`) denies shell commands, so you cannot run `hc` or `herdr`.
- Hand off finished work by saving it to `agents/<agent-name>/OUTBOX/<file>`, moving the task to `## Done` in `TASKS.md`, and ending your turn with `DONE: agents/<agent-name>/OUTBOX/<file>`.
- Escalate blockers by ending your turn with `BLOCKED: <short multiple-choice question A/B/C>`.
- `crew-watch` / `big-boss` routes your outputs and questions to other agents or the human.
```

## 5. big-boss addendum (append to big-boss AGENT.md only)

```markdown
## 7. Supervising Workers
- **On a `CREW-WATCH:` message** (the `crew-watch` watcher types these into your terminal when you are idle; several are joined with ` | `):
  - `WORKER DONE: <name> → <path>` → open the file and review it against the worker's Output contract. Then report it to the human or assign the next task.
  - `WORKER BLOCKED: <name> — <question>` → answer it yourself if it is within the project rules, otherwise ask the human. Reply with `hc send <name> "<answer>"`.
  - `WORKER EXITED: <name> — …` → worker terminal exited with active tasks remaining; run `hc read <name>` to see why and relaunch if needed.
  - `WORKER IDLE: <name> — …` *(only if `crew-watch` was started with `--report-idle`)* → run `hc read <name>` and find out why it stopped without a DONE/BLOCKED line.
  - `WORKER NEEDS HUMAN: <name> …` → tell the human. Never answer a worker's approval prompt yourself, and never use `hc send --force`.
- **On a child note** (Herdr may also type its own notes about workers): run `hc read <worker>`, find its last `DONE:` or `BLOCKED:` line, open the OUTBOX file, and review it.
- **crew-watch is optional plumbing:** the human can stop it with `hc kill crew-watch`. If it is not running, check workers with `hc ls` at the start of each of your turns.
- **After editing a worker's AGENT.md / TASKS.md / LESSONS.md / skills:** send `hc send <worker> "RELOAD: <one-line reason>"` (never while it is `blocked`).
- **New task for an existing worker:** add it to its TASKS.md `## Active`, then `hc send <worker> "RELOAD: new task added"`.
- **Lessons upkeep:** keep each worker's LESSONS.md ≤ 30 rules: merge duplicates, prune bad `[self|unverified]` rules, and promote good ones to `[human]` only after the human agrees.
- **Idle workers:** list workers with no Active tasks in Crew Status. Ask the human before killing any terminal.
- **Launching workers:** always use `scripts/launch-agent.sh` (see SKILL.md Phase 3).
```

## 6. TASKS.md template

```markdown
# Tasks — <agent-name>

## Active
- [ ] <Starter task with every {{input}} resolved, or "Awaiting first task">

## Done
<!-- format: - [x] YYYY-MM-DD — <task> → agents/<agent-name>/OUTBOX/<file> -->
```

## 7. LESSONS.md template

```markdown
# Lessons — <agent-name>
*(Read before every task. Workers append only; big-boss merges, prunes, and promotes. Max 30.)*
*(Tags: `[human]` = confirmed rule; `[self|unverified]` = agent-discovered, awaiting review.)*

## Error -> Fix Rules
```

## 8. Post-generation check

```bash
grep -rn --exclude-dir=skills "{{" agents/<agent-name>/ && echo "FAIL: unresolved placeholders" || echo "OK"
test ! -e agents/<agent-name>/log.md
```
