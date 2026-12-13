# Handoff: auto-rob / Codex tasks on abacab

Source: T3 thread "I need you to do a few things…" (Codex thread `01a26b73-29b2-7000-8322-1def24c87294`, started 2026-12-12).
It stalled in a compaction loop and made **no edits**. Everything below was re-checked on abacab on 2026-12-12 (evening).

**Do not open or read that thread or its screenshots.** The thread had two phone screenshots attached, and on
gpt-6.3-astra it compacted after every step (see "Model warning" below). This file replaces it.

## The user's request (verbatim intent)

1. Make sure Codex **code mode** is enabled for every Codex instance on abacab, including direct interactive and
   non-interactive `codex` CLI calls.
2. Check which model auto-rob uses. The user wants **GPT-6.3 Astra, medium effort**.
3. The user hasn't received an **ntfy** notification in over a month (newest on their phone: 2026-11-03). Find out why.
4. The trading agent is too reluctant to act. Make it **more aggressive / take more risk**. The user deposits
   **$25 twice a month**, so the account can afford bigger risks. Put this in the files the agent reads for notes
   and instructions.
5. US market hours are now longer. Make the **cron job run more times per day** to cover the active hours. Cron is in
   the flake; the user will run the switch themselves later.

Finish with a bullet-by-bullet summary of what you did for each item. Ask if a change needs guidance.

## Constraints

- Repo `~/dots` on `main`. `docs/agents/packages.md` and `hosts/abacab/t3-directory.mjs` were already modified
  before this task started. Leave them alone.
- Follow `AGENTS.md`: no builds, no switch/activation, no commits, no secrets printed. Evaluate only.
- **Do not place trades** or run auto-rob live. Don't weaken safeguards.

## Verified state

### 1. Code mode: already done, nothing to change
- `/etc/codex/config.toml` contains `[features.code_mode] enabled = true`, set by `modules/nixos/common.nix:32`.
  That system config applies to every Codex invocation on the box, including cron's `codex exec`.
- `codex features list` shows `code_mode true`, `code_mode_host true`. Installed codex is `codex-cli 0.174.0` (nixpkgs,
  `modules/home/dev-tui.nix`).
- `~/.codex/config.toml` doesn't override it.

### 2. auto-rob model
- Workspace: `~/.config/auto-rob/workspace`. `auto-rob.config.json` has `activeHarness: "codex"` and
  `models.codex: "gpt-6.1-sol"`. The internal schedule is disabled; cron drives runs.
- The harness runs `codex exec --json --skip-git-repo-check -m <model>` in the workspace. It passes **no effort
  flag**, so effort comes from `~/.codex/config.toml` → `model_reasoning_effort = "low"`.
  For medium, scope it to auto-rob, e.g. a workspace `.codex/config.toml` (check that the project is trusted) or a `-c` override. Don't change the
  global default.
- auto-rob is packaged in `pkgs/auto-rob/default.nix` (upstream Cattn/auto-rob 0.2.2).

#### Model warning: read before switching to gpt-6.3-astra
Codex 0.174 **does not recognize gpt-6.3-astra** (log: "Unknown model gpt-6.3-astra … fallback model metadata").
The proxy at `crack…:8317` returns a 3.1 MB `/v1/models` response, and Codex rejects anything over 1 MiB
("gateway model catalog unavailable"). So Codex only knows its built-in models (6.1/6.2-sol, 6.2-astra, …).
With fallback metadata, every main Astra session starts at about **250k input tokens** against a 258k window and
compacts almost immediately. Sol sessions start at 16–22k.
**Switching auto-rob to gpt-6.3-astra now would likely make every cron run compact repeatedly.** Tell the user this.
Options: wait until the proxy's model list is under 1 MiB (fix on Crack), or use `gpt-6.2-astra` medium, which Codex
knows. Let the user decide.

### 3. ntfy: the publisher reports success, but the phone gets nothing
- `.env` in the workspace has `NTFY_URL` (host `https://ntfy.maple.music`), `NTFY_TOPIC=agent-pot`, and `NTFY_TOKEN`
  all set. The topic matches what the user's phone subscribes to.
- `/var/log/auto-rob.log` (13 MB, last run 2026-12-11 16:31) shows `-> ntfy brief sent (from agent file)` on every
  recent run (182 "sent" lines total). There are a few older `ntfy error - fetch failed` lines.
- `notify.ts` (~line 190) POSTs to `${baseUrl}/${topic}` and counts **any `res.ok`** as success without checking the
  response body. A 200 from the wrong backend (redirect, HTML page, a different server or auth realm) would still be
  logged as "sent".
- Next: check what the ntfy server actually stored for `agent-pot` since 2026-11-03. Read-only, e.g.
  `GET <url>/agent-pot/json?poll=1&since=…` with the token, without printing it. Compare against the phone's server and
  account settings and check for a redirect. Also count "sent" lines since Nov 3 to confirm the gap isn't on the
  sending side.

### 4. Risk appetite: files the agent reads
- `notes.md` (operator notes): already says "$25 deposit twice a month (1st and mid-month)" and "free to buy and sell".
  It also has a stale "Downtime since August" section, which can probably go. Add an explicit, more aggressive risk
  stance here.
- `prompt.md` is byte-identical to `prompt.default.md`. Check whether auto-rob regenerates `prompt.md` from the default
  before editing it. The relevant lines:
  - `:15` prefer deploying cash over selling; sell only when necessary
  - `:18` allocation is the agent's call
  - `:21` **"Stay within prudent risk for the account. Do not overtrade or chase noise between runs."** This is the
    main brake.
- Also in the workspace: `long-term.md`, `changelog.md`, `.current-run-prompt.md` (the generated kickoff). Prefer
  `notes.md` and `prompt.md` for the change.
- The user wants larger risks because of the small recurring deposits. Keep safeguards and the "research before buying"
  rule.

### 5. Cron: `hosts/abacab/cron.nix`
Currently runs weekdays only, in `TZ=America/New_York`:
```
"0 9,12,16 * * 1-5 potter . /etc/profile; ${pkgs.auto-rob}/bin/auto-rob >> /var/log/auto-rob.log 2>&1"
"30 9,16 * * 1-5 potter . /etc/profile; ${pkgs.auto-rob}/bin/auto-rob >> /var/log/auto-rob.log 2>&1"
```
That's 9:00, 9:30, 12:00, 16:00 and 16:30 ET. Add runs across the extended session, e.g. 7:00, 11:00, 14:00, 18:00 and
19:30 ET. Check the broker's extended-hours window, and keep runs from overlapping (a run can take minutes). Edit the
flake only. The user switches manually.

## Unrelated noise you may see
- `MCP client for codex_apps failed to start`: the built-in ChatGPT Apps connector can't reach ChatGPT through the
  proxy. It's harmless. The user has been told about `[features] apps = false` (not applied).
