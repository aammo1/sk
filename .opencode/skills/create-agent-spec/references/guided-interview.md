# Guided Interview (Custom or Customized Agents)

Used only when the user invokes `/create-agent-spec` without a role, writes 'customize' or 'interview me', or describes an ambiguous custom role. Do not create files until Step 6 is confirmed.

Read `references/role-catalog.md` first. Check if Express Mode applies (Core Rule 1) — if so, **skip Phase 1 completely** and go straight to **Phase 2 & Phase 3**.

### Step 1: Pick a Starting Blueprint (or Custom)
Show the shelves briefly (noting presets are adaptable inspiration) and ask the user to pick one:
- **Shelf 0 — Command (Master Boss):** `big-boss` *(runs the whole project, advises you, hires/teaches/upgrades workers)*
- **Shelf 1 — Growth & Business:** `ads-creator`, `copywriter`, `marketer`, `opportunity-finder`
- **Shelf 2 — Operations & Customers:** `order-ops`, `support-agent`, `researcher`, `analyst`
- **Shelf 3 — Build & Content:** `builder`, `qa-reviewer`, `video-producer`, `chief-of-staff`
- **Custom:** Give a folder slug (matching `[a-z][a-z0-9_-]{0,31}`) and 1-sentence job.

**Fast-Track Check (when a preset is picked in Step 1):**
Show its pre-filled **slug, tagline, default tools, red lines, and 3 starter tasks**, and check the role's **Required inputs** (listed per role in `references/role-catalog.md`). Ask in **one** step (including any missing Required inputs in the same single question):
- **A) Fast-Track & Launch (Recommended):** Resolve the role's **Required inputs** first (ask for any missing ones in this same single question); once provided, generate files with these defaults and launch now in Herdr (reuses your current harness automatically unless you name another, e.g. `A, claude`).
- **B) Customize:** Walk through Steps 2–5 to tweak tools, skills, guardrails, and output format.

*(If the user picks **A** and all Required inputs are resolved, skip Steps 2–6 and execute **Phase 2 + Phase 3** immediately!)*

### Step 2: Bounded Tool Loadout & Effort Tier
Ask which tools this agent is **allowed** to use (everything else is forbidden):
- **A)** `agents/<agent-name>/` (read/write) + `SecondBrain/` (read-only; only `big-boss` updates `notes/` & `INDEX.md`, workers propose updates in `OUTBOX/`) *(always included)*
- **B)** Peer agent messaging via Herdr (`hc` / `herdr` + symlinked `herdr` skill) *(requires shell — `analyst`, `builder`, or `boss`; no-shell `writer`/`ops` workers coordinate via `OUTBOX/` + `DONE:`/`BLOCKED:` instead)*
- **C)** Web search / fetch
- **D)** Browser control (e.g., BrowserOS neo via MCP)
- **E)** Shell / local script execution (and project repo read/write if building/testing code)
- **F)** Specific external APIs or MCP servers (ask user to list them)

Map the tool choice to one **Profile** (`boss | writer | ops | analyst | builder`, see `references/permissions.md`) and confirm the **Tier** (`1 | 2 | 3`):
- **Profile mapping:** no shell + web → `writer`; no shell + no web → `ops`; shell (or peer `hc` messaging), no repo writes → `analyst`; shell + repo writes → `builder`; workspace-wide orchestrator → `boss`.
- **Tier mapping (confirm or override):**
  - **Tier 2 (Recommended default for custom roles):** medium effort — multi-step reasoning, analysis, research, or coding (`analyst`, `builder`, `writer` strategist)
  - **Tier 3:** low/fast effort — routine drafting, triage, or repetitive ops (`writer` drafting, `ops`)
  - **Tier 1:** full effort — master orchestrator (`boss`)

### Step 3: Agent-Specific Skills
Ask what skills this agent needs:
- **A)** Create starter `SKILL.md` stub(s) now in `.agents/skills/<skill-slug>/` + symlink in `agents/<agent-name>/skills/` (ask for skill names)
- **B)** Symlink existing shared skills from `~/.agents/skills/`
- **C)** Default `herdr` skill only

### Step 4: Guardrails & Ambiguity Rule
Ask:
1. When a task is unclear, how should the agent behave?
   - **A)** Strict (Default): Stop immediately, output a short multiple-choice question (A/B/C) with a recommended option, and wait for human input.
   - **B)** Draft-first: Save a best-effort draft in `agents/<agent-name>/OUTBOX/drafts/` and list open questions at the top of the file.
2. Confirm or add **hard red lines** (always includes *"Never edit `SecondBrain/raw/`"*).

### Step 5: Starter Tasks & `OUTBOX` Format
Ask:
1. What format should deliverables in `agents/<agent-name>/OUTBOX/` use?
   - **A)** Markdown files (`YYYY-MM-DD_<slug>.md`)
   - **B)** Structured data (`YYYY-MM-DD_<slug>.csv` or `.json`)
   - **C)** Task subfolders (`YYYY-MM-DD_<slug>/` with copy + assets together)
2. Pick 1–3 starter tasks from the preset (or write custom ones / say "none"). Starter tasks must contain no `{{...}}` placeholders — ask the user to fill them in before continuing.

### Step 6: Review, Confirm & Launch
Show a compact summary table (`Slug`, `Role`, `Tier`, `Permission profile (enforcement level)`, `Tools`, `Skills`, `Ambiguity Policy`, `Red Lines`, `OUTBOX Format`, `Starter Tasks`, `Launch Target`) and ask:
*"Approve, generate files, and launch? (Y/n)"*
