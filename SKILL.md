---
name: omo-piteam
description: N coordinated Pi Agent workers in tmux with live dashboard, mailbox communication, and efficient master supervision
---

# OMO PiTeam Skill (Pi Agent-Based Team Orchestration)

`$omo-piteam` is a platform-agnostic parallel execution skill that spawns **Pi Agent** workers in tmux panes, provides a **live dashboard** for real-time supervision, and uses **mailbox-based** master-to-worker communication. All workers run on `nvidia/nemotron-3-nano-30b-a3b` via OpenRouter.

**CRITICAL**: This skill uses Pi Agent (not OpenCode subagents). It works in OpenCode AND as a Pi Agent session itself. No OpenCode-specific tools required.

## What This Skill Does

When user triggers `$omo-piteam`, the agent must:

1. **Parse invocation** — Extract N, task description, and options
2. **Auto-decompose** — Break task into subtasks (or use explicit decomposition)
3. **Create team state** — Initialize `.omo/state/omo-piteam/<team>/` directory
4. **Spawn Pi Agent workers** — Each in its own tmux pane via `spawn-worker.sh`
5. **Monitor via dashboard** — Read progress files, display live status
6. **Communicate via mailbox** — Write instructions to `mailbox.json` files
7. **Aggregate + validate** — Collect results, run validation, produce final report
8. **Cleanup** — Kill all worker tmux panes

## Key Differences from omo-team

| Aspect | omo-team | omo-piteam |
|--------|----------|------------|
| Worker Type | OpenCode subagent sessions | Pi Agent in tmux panes |
| Spawning | `task()` tool | `spawn-worker.sh` (bash) |
| Monitoring | `background_output()` | `dashboard.sh` reads progress files |
| Communication | Result files only | Result files + mailbox.json |
| Dashboard | None | Live dashboard (progress %, status) |
| Validation | None | Post-completion validation step |
| Platform | OpenCode only | Agnostic (OpenCode or Pi Agent) |
| Model | Per-category models | Single: nvidia/nemotron-3-nano-30b-a3b |
| Process Cleanup | Implicit (subagent exits) | Explicit `tmux kill-pane` |
| Token Efficiency | Standard | Efficient prompting (terse, minimal) |

## Invocation Contract

```
/omo-piteam [N] "<task description>" [--model=<model>] [--provider=<provider>] [--validate=<cmd>] [--team=<name>] [--auto]
```

### Arguments

| Argument | Required | Default | Description |
|----------|----------|---------|-------------|
| `N` | No | Auto | Number of workers (omit for auto-estimation) |
| `"<task>"` | Yes | - | Task description to decompose |
| `--model` | No | `nvidia/nemotron-3-nano-30b-a3b` | Pi Agent model for workers |
| `--provider` | No | `openrouter` | Pi Agent provider |
| `--validate` | No | Auto-detect | Validation command after completion |
| `--team` | No | Auto-derived | Team name (sanitized, lowercase, max 30 chars) |
| `--auto` | No | False | Force auto-estimation (ignores N if provided) |
| `--monitor-interval` | No | `15` | Seconds between dashboard refreshes |

Examples:

```bash
# Auto-estimated workers (recommended)
/omo-piteam "debug flaky integration tests"

# Explicit worker count
/omo-piteam 3 "analyze feature X and report flaws"

# With custom validation
/omo-piteam 2 "implement API endpoints" --validate="npm test"

# Custom model
/omo-piteam 4 "refactor module" --model="z-ai/glm-5.1" --provider=nvidia

# Force auto-estimation
/omo-piteam 5 "simple typo fix" --auto
```

## Automatic Worker Count Estimation

When `N` is not specified, the skill **automatically estimates** the optimal number of workers based on task complexity analysis. No hard cap on worker count.

### Complexity Analysis Factors

| Factor | Weight | Indicators |
|--------|--------|------------|
| **Scope Breadth** | 30% | Number of modules/files mentioned, "entire", "all", "comprehensive" |
| **Task Diversity** | 25% | Multiple verbs ("analyze and implement"), heterogeneous subtasks |
| **Domain Complexity** | 20% | Technical terms, architecture decisions, algorithm mentions |
| **File Count Estimate** | 15% | Explicit file mentions, directory references |
| **Integration Points** | 10% | API mentions, database, external services, cross-module work |

### Estimation Algorithm

```
COMPLEXITY_SCORE = 0-100

IF complexity_score < 20:
    workers = 1   # Single worker, trivial task
ELIF complexity_score < 40:
    workers = 2   # Small team, simple decomposition
ELIF complexity_score < 60:
    workers = 3   # Medium team, moderate complexity
ELIF complexity_score < 80:
    workers = 4   # Large team, complex task
ELSE:
    workers = 5   # High complexity

# No hard cap — user can specify any N explicitly
```

### Task Decomposition Patterns

#### 1 Worker (Score 0-19)
- Single file/module changes
- Trivial fixes (typos, formatting)
- Simple lookups or reports
- **Role**: `executor` — Single focused task

#### 2 Workers (Score 20-39)
- **Parallel**: Split by file/module
- **Sequential**: Phase 1 → Phase 2
- **Roles**: `analyzer` + `implementer`

#### 3 Workers (Score 40-59)
- **Functional**: Split by feature area
- **Layer**: Frontend / Backend / Database
- **Roles**: `specialist-a`, `specialist-b`, `qa-specialist`

#### 4 Workers (Score 60-79)
- **Domain**: Split by business domain
- **Component**: Multiple independent components
- **Roles**: `core-dev`, `utils-dev`, `test-eng`, `doc-writer`

#### 5+ Workers (Score 80-100)
- **Architecture**: Major system components
- **Full-stack**: Multiple layers × multiple features
- User-specified N can exceed auto-estimate

---

## Preconditions

Before running `$omo-piteam`, confirm:

1. `pi` command is available (`which pi`)
2. `tmux` is available (`which tmux`)
3. `jq` is available for JSON processing (`which jq`)
4. `OPENROUTER_API_KEY` env var is set (or relevant API key for chosen provider)
5. Task description is clear and actionable

## Pre-context Intake Gate

Before spawning workers, require a grounded context snapshot:

1. Derive a team name from the request (sanitized, lowercase, max 30 chars)
2. Create team state directory: `.omo/state/omo-piteam/<team>/`
3. Write team manifest: `.omo/state/omo-piteam/<team>/manifest.json`
4. Decompose task into N subtasks (one per worker)
5. Write subtask files: `.omo/state/omo-piteam/<team>/workers/worker-<id>/task.json`

## Worker Spawning Protocol

### Step 1: Create Team State

```json
// .omo/state/omo-piteam/<team>/manifest.json
{
  "team_name": "<team>",
  "created_at": "<ISO timestamp>",
  "worker_count": N,
  "status": "active",
  "model": "nvidia/nemotron-3-nano-30b-a3b",
  "provider": "openrouter",
  "validate_cmd": "<auto-detected or specified>",
  "tasks": ["task-1", "task-2", ...]
}
```

### Step 2: Write Worker Task Files

For each worker, create:

```json
// .omo/state/omo-piteam/<team>/workers/worker-1/task.json
{
  "worker_id": "worker-1",
  "team_name": "<team>",
  "subtask": "<specific subtask description>",
  "system_prompt": "<built from template + subtask>",
  "output_path": ".omo/state/omo-piteam/<team>/workers/worker-1/result.md"
}
```

### Step 3: Spawn Workers in Parallel

Use `spawn-worker.sh` for each worker:

```bash
# Spawn all workers in parallel
for i in $(seq 1 $N); do
  bash ./omo-piteam/spawn-worker.sh "$TEAM" "worker-$i" "$MODEL" "$PROVIDER" &
done
wait
```

Each call:
1. Creates a tmux pane named `piteam-<team>-worker-<N>`
2. Starts Pi Agent with worker system prompt + piworker skill
3. Stores pane ID in `task-ids.json`

### Step 4: Track Pane IDs

```json
// .omo/state/omo-piteam/<team>/task-ids.json
{
  "worker-1": { "pane_id": "piteam-auth-1", "pid": "12345" },
  "worker-2": { "pane_id": "piteam-auth-2", "pid": "12346" }
}
```

---

## Live Dashboard Protocol

### Dashboard Display

Running `dashboard.sh <team>` shows:

```
╔══════════════════════════════════════════════════════════════╗
║ PiTeam Dashboard: auth-analysis | Workers: 3 | Model: nem  ║
╠═══════════╦══════════╦══════════╦══════════╦════════════════╣
║ Worker    ║ Status   ║ Progress ║ Step     ║ Mailbox       ║
╠═══════════╬══════════╬══════════╬══════════╬════════════════╣
║ worker-1  ║ running  ║ 60%      ║ editing  ║ 1 unread      ║
║ worker-2  ║ done     ║ 100%     ║ -        ║ 0 unread      ║
║ worker-3  ║ failed   ║ 30%      ║ error    ║ 0 unread      ║
╚═══════════╩══════════╩══════════╩══════════╩════════════════╝

Last refresh: 22:45:30 | Interval: 15s | Press q to exit
```

### Dashboard Data Sources

- **Status/Progress/Step**: From `.omo/state/omo-piteam/<team>/workers/worker-N/progress.json`
- **Mailbox**: Count unread messages in `mailbox.json`

### Master Dashboard Actions

From the dashboard, the master can:

1. **Send instruction**: Write to `mailbox.json`
2. **Kill worker**: `tmux kill-pane -t <pane_id>`
3. **Respawn worker**: Re-run `spawn-worker.sh` for that worker
4. **Refresh**: Force immediate re-read of progress files

---

## Mailbox Communication Protocol

### Master → Worker

Write to `.omo/state/omo-piteam/<team>/workers/worker-N/mailbox.json`:

```json
{
  "messages": [
    {
      "id": "msg-001",
      "instruction": "redirect",
      "message": "Focus on token validation instead of password hashing",
      "priority": "high",
      "timestamp": "2026-05-12T22:46:00Z",
      "read": false
    }
  ]
}
```

**Instruction types:**

| Instruction | Meaning |
|-------------|---------|
| `redirect` | Change approach/focus |
| `add_context` | Additional information for the worker |
| `stop` | Stop current work and report what you have |
| `escalate` | Report this issue to the master immediately |
| `pause` | Pause work until further notice |
| `resume` | Resume from paused state |

### Worker Mailbox Check

Workers check mailbox every ~5 tool invocations. On finding unread messages:

1. Read `mailbox.json`
2. Process each unread message in order
3. Mark `read: true` after processing
4. Acknowledge in `progress.json` current_step

---

## Worker Self-Reporting Protocol

Workers write to `progress.json` at milestones:

```json
{
  "worker_id": "worker-1",
  "status": "running",
  "progress_pct": 60,
  "current_step": "Editing auth middleware",
  "steps_completed": 3,
  "steps_total": 5,
  "last_update": "2026-05-12T22:45:00Z",
  "errors": [],
  "mailbox_ack": "msg-001 processed"
}
```

**Status values:** `starting` → `running` → `done` | `failed` | `paused`

**Milestone triggers:**
- After reading/analyzing files (25%)
- After making first edit (50%)
- After completing main implementation (75%)
- After writing results (90%)
- After final verification (100%)

---

## Monitoring Protocol

### Efficient Monitoring (Master)

The master uses **efficient prompting** — terse, minimal tokens:

1. **Check interval**: Default 15 seconds (configurable)
2. **Only report changes**: Don't re-print unchanged workers
3. **Single-line status**: `worker-1: 60% editing | worker-2: done | worker-3: 30% error`
4. **Action only on events**: Only intervene on failures, stalls, or completion

### Stall Detection

A worker is **stalled** if:
- `progress.json` hasn't been updated for 2x monitor interval (default: 30s)
- Status is `running` but `progress_pct` unchanged for 3 consecutive checks

### Failure Recovery

1. Read `progress.json` error field
2. Check `result.md` for partial output
3. Decide: respawn or redistribute subtask
4. Log in `errors.json`

---

## Result Aggregation + Validation

### Step 1: Read All Results

Read each worker's `result.md`:
```
.omo/state/omo-piteam/<team>/workers/worker-N/result.md
```

### Step 2: Synthesize

Combine into `final-report.md`:
```markdown
# PiTeam Final Report: <team>

## Summary
<1-2 sentence synthesis>

## Worker Results
### Worker-1: <subtask>
<condensed result>

### Worker-2: <subtask>
<condensed result>

## Validation
<validation command output>

## Recommendations
<actionable next steps>
```

### Step 3: Validate

Run validation command:
- If `--validate` specified: run that command
- Auto-detect: check for `package.json` (npm test), `Makefile` (make test), `pytest.ini` (pytest), etc.
- If no test runner found: skip validation, note in report

### Step 4: Cleanup

```bash
# Kill all worker panes
for pane in $(jq -r '.[] | .pane_id' .omo/state/omo-piteam/<team>/task-ids.json); do
  tmux kill-pane -t "$pane" 2>/dev/null
done

# Update manifest status
jq '.status = "completed"' .omo/state/omo-piteam/<team>/manifest.json
```

---

## Error Handling

### Worker Fails
1. Read `progress.json` → check `errors` field
2. Read `result.md` → check for partial output
3. Log in `errors.json`
4. Decide: respawn or redistribute

### Timeout
1. Default timeout: 5 minutes per worker (configurable)
2. Kill stuck worker: `tmux kill-pane -t <pane_id>`
3. Report partial results with timeout notice

### Spawn Failure
1. Check: `pi` available? `tmux` available? API key set?
2. Check: model accessible? `pi --list-models`
3. Log error, skip worker, continue with available workers

---

## Anti-Patterns (DO NOT)

- **DO NOT** use `task()` or `background_output()` — this skill is platform-agnostic
- **DO NOT** spawn workers without tmux — each worker needs its own pane
- **DO NOT** forget to kill worker panes after completion
- **DO NOT** skip result aggregation — users expect synthesized output
- **DO NOT** use verbose prompts — master must be terse (efficient prompting)
- **DO NOT** poll progress files faster than every 10s — wastes tokens
- **DO NOT** skip mailbox checks in workers — master communication depends on it
- **DO NOT** assume OpenCode environment — must work in Pi Agent too

## Integration with Other Skills

- `/plan` — Plan first, then execute with piteam
- `/ralph` — Use Ralph for verification after piteam completes
- `/ultraqa` — QA cycle after piteam execution
- `/omo-piteam piworker` — Worker protocol loaded in each Pi Agent worker

## Version

- Version: 1.0.0
- Compatible with: Pi Agent 0.74+, OpenCode 1.x, oh-my-opencode 3.x+
- Author: OpenCode Community
