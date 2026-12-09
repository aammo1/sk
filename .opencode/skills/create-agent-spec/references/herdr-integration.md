# Herdr Integration Notes

## hc templates

- **Findings:**
  - `hc templates` output on this machine:
    ```text
    no templates yet: add markdown files to /home/tal7a/.config/herdr-core/templates
    ```
    (`hc templates --json` returns `{"templates":[]}`.)
  - **Location & format:** Markdown files at `~/.config/herdr-core/templates/<name>.md` with YAML frontmatter and a Markdown body.
  - **Schema (`TemplateInfo` from `hc schema`):**
    - `name` (string, required)
    - `description` (string, required)
    - `command` (string, required — e.g. `agy --effort medium`, `claude --model sonnet`, `codex --no-daemon -c model_reasoning_effort="medium"`; Codex templates must include `--no-daemon`)
    - `error` (string | null, set by `hc` when a template file cannot be parsed)
    - Note: `TemplateInfo` has no `cwd` or `labels` fields; pass `--cwd` and `--label` to `hc run` at launch time.
  - **Task substitution (`terminal.run` in `hc schema` & `hc --skill`):** `hc` starts `command` interactively, waits up to 60s for readiness, and sends the template body plus the task argument(s) as the first message. There is no `{task}` placeholder; `command` must launch the interactive harness (without `-i` or `--prompt`).
  - **Example (`~/.config/herdr-core/templates/myproj-researcher.md`):**
    *(Note: `hc` parses frontmatter `key: value` literally — do not wrap `description` or `command` in outer quotes.)*
    ```markdown
    ---
    name: myproj-researcher
    description: Researcher — Deep web & workspace research
    command: agy --effort medium --sandbox --settings '{"permissions":{"deny":["write_file(/path/to/myproj/SecondBrain/raw/)","write_file(SecondBrain/raw/)","command(*)"]}}'
    ---
    <!-- created-by=create-agent-spec -->
    Your home folder is agents/researcher/. Read agents/researcher/AGENT.md, agents/researcher/TASKS.md, agents/researcher/LESSONS.md, and SecondBrain/INDEX.md, then complete the task below:
    ```
- **Decision:** Register agents as `hc` templates as an **optional later-task shortcut** (never overwriting templates we did not create, marked with `<!-- created-by=create-agent-spec -->`). By default, `register-hc-template.sh` namespaces template names as `<workspace-slug>-<agent-name>` (pass `--global` to opt into an un-namespaced `<agent-name>`) and includes the agent's permission flags from `scripts/perm-flags.sh` so template launches keep the same boundaries and never collide across workspaces. Keep `launch-agent.sh` as the primary launcher for initial crew setup because `hc templates` does not configure `herdr.space`/`herdr.tab` labels, `herdr-app` pane/tab names, or the 4-pane `workers` overflow guard.
- **Usage:**
  ```bash
  scripts/register-hc-template.sh <workspace-root> <agent-name> [--harness agy|claude|codex|opencode|pi] [--global]
  hc run --bg --cwd <workspace-root> <workspace-slug>-<agent-name> "compare X vs Y"
  ```

## herdr-crew personas

- **Findings (`/home/tal7a/.local/bin/herdr-crew`):**
  - `herdr-crew session-start` is a Claude Code `SessionStart` hook (configured in Claude settings when used; `~/.claude/settings.json` is not present on this machine). Inside a Herdr terminal (`HC_TERMINAL_ID` set), it picks/keeps a robot (`patch`, `ghost`, `atlas`, `zip`, `nova`, `hex`), labels the terminal `herdr.crew=<id>`, and outputs `hookSpecificOutput.additionalContext` containing the persona text plus `roster_text(...)`.
  - `herdr-crew persona [id]` prints persona text for harnesses without hooks (the script docstring notes Codex reads it via its instructions file).
  - **`agy` and `opencode`:** Neither has a `SessionStart` hook wired to `herdr-crew`, so `herdr-crew` does **not** inject persona text into `agy` or `opencode` sessions.
  - **Built-in precedence rule (`COMMON`, lines 30–33):**
    > "Rules for the persona: it shapes your focus and tone, nothing else. The user's request, their instructions files and safety rules always come first; do the task you are given even when it is outside your specialty, applying your strengths where they help."
- **Conflict assessment:** **Tone only** in Claude Code / Codex (when wired); **none** in `agy` or `opencode`. The persona explicitly yields to instructions files (`AGENT.md`, `AGENTS.md`) and user requests, though an unrelated robot role (e.g., `NOVA` UI designer on a `researcher` terminal) may add a light in-character remark unless opted out.
- **Decision:** `AGENT.md` overrides persona (already enforced by `AGENT.md` and `AGENTS.md` crew router, and backed by `herdr-crew`'s own precedence rule). Human may opt out globally without losing roster tracking via `touch ~/.herdr/crew-no-persona`.

## herdr-crew roster

- **Captured output (`herdr-crew roster --json`):**
  ```json
  [{"address": "t2m", "name": "?", "robot": null, "provider": "antigravity", "machine": "this computer", "space": "tries", "tab": "1", "status": "working", "you": true}, {"address": "t2d", "name": "?", "robot": null, "provider": "antigravity", "machine": "this computer", "space": "test_money", "tab": "big-boss", "status": "idle", "you": false}, {"address": "t2h", "name": "?", "robot": null, "provider": "antigravity", "machine": "this computer", "space": "test_money", "tab": "2", "status": "idle", "you": false}]
  ```
- **Fields returned:** `address`, `name` (robot name or `"?"` — **not** the `hc --name` agent slug), `robot`, `provider`, `machine`, `space`, `tab`, `status`, `you`. It omits `parent`, `cwd`, `labels`, `first_message`, and the `hc` terminal `name`.
- **Decision:** Do **not** use `herdr-crew roster --json` for `big-boss` Crew Status. Keep `hc ls --json` as the primary source for `big-boss` Crew Status because it preserves `name` (the agent slug), `parent`, `labels` (`herdr.space`, `herdr.tab`), `state`, and `status`.

## Open questions for the human

- Do you want to run `touch ~/.herdr/crew-no-persona` to disable `herdr-crew` robot persona text in Claude Code / Codex sessions globally? (Left untouched; human's call.)
- Should `create-agent-spec` automatically call `scripts/register-hc-template.sh` during agent creation, or keep it opt-in?
