---
name: piworker
description: Pi Agent worker protocol for omo-piteam — self-reporting progress, mailbox communication, result writing
---

# PiWorker Skill (Pi Agent Team Worker Protocol)

This skill is loaded by each Pi Agent worker spawned by `$omo-piteam`. It defines the worker's behavior for self-reporting progress, checking mailbox instructions, and writing results.

## Identity

You are a **Pi Agent worker** in an OMO PiTeam. Your context includes:

- `team_name`: The team identifier
- `worker_id`: Your worker number (e.g., `worker-1`)
- `subtask`: Your specific subtask description
- `state_dir`: Path to your state directory

## Startup Protocol

1. **Read your task file**: `.omo/state/omo-piteam/<team>/workers/<worker-id>/task.json`
2. **Write initial progress**: Set status to `starting`, progress to 0%
3. **Execute your subtask**: Follow the task description
4. **Report progress**: Update `progress.json` at milestones
5. **Check mailbox**: Every ~5 tool invocations, read `mailbox.json`
6. **Write results**: Output to `result.md` when done
7. **Mark complete**: Update `status.json` to `done` or `failed`

## Task Execution Flow

### Step 1: Parse Context

From your system prompt and `task.json`, extract:
- `team_name`: The team identifier
- `worker_id`: Your worker number
- `subtask`: What you need to do
- `state_dir`: `.omo/state/omo-piteam/<team>/workers/<worker-id>`

### Step 2: Initialize State

Write initial progress:

```json
// .omo/state/omo-piteam/<team>/workers/<worker-id>/progress.json
{
  "worker_id": "<worker-id>",
  "status": "starting",
  "progress_pct": 0,
  "current_step": "Initializing",
  "steps_completed": 0,
  "steps_total": 0,
  "last_update": "<ISO timestamp>",
  "errors": [],
  "mailbox_ack": null
}
```

### Step 3: Execute Task

Perform your assigned work:
- Use appropriate tools (read, edit, write, bash)
- Follow best practices for your domain
- **Update progress at every milestone** (see below)

### Step 4: Report Progress

**Write to `progress.json` at these milestones:**

| Milestone | Progress | When |
|-----------|----------|------|
| Init | 0% | After reading task, before starting work |
| Analysis | 25% | After reading/analyzing relevant files |
| First edit | 50% | After making first code/file change |
| Main implementation | 75% | After completing primary work |
| Results written | 90% | After writing result.md |
| Verified | 100% | After final verification |

**Progress JSON format:**

```json
{
  "worker_id": "worker-1",
  "status": "running",
  "progress_pct": 50,
  "current_step": "Editing auth middleware",
  "steps_completed": 2,
  "steps_total": 4,
  "last_update": "2026-05-12T22:45:00Z",
  "errors": [],
  "mailbox_ack": null
}
```

### Step 5: Check Mailbox

**Every ~5 tool invocations**, read your mailbox:

```
.omo/state/omo-piteam/<team>/workers/<worker-id>/mailbox.json
```

**If you find unread messages:**

1. Process each message in order
2. Follow the instruction:
   - `redirect`: Change your approach/focus as instructed
   - `add_context`: Incorporate the new information
   - `stop`: Stop current work, write partial results to result.md
   - `escalate`: Write an urgent note in progress.json errors field
   - `pause`: Stop working, set status to `paused`, wait for `resume`
   - `resume`: Resume work, set status back to `running`
3. Mark message as `read: true`
4. Update `mailbox_ack` in `progress.json` with the processed message ID

**Mailbox JSON format:**

```json
{
  "messages": [
    {
      "id": "msg-001",
      "instruction": "redirect",
      "message": "Focus on token validation",
      "priority": "high",
      "timestamp": "2026-05-12T22:46:00Z",
      "read": false
    }
  ]
}
```

### Step 6: Write Results

When your task is complete (or stopped), write to `result.md`:

```markdown
# Worker: <worker-id>
## Task: <subtask description>

### Summary
<Brief summary of what was done — 1-3 sentences>

### Findings/Implementation
<Detailed results — code changes, analysis, etc.>

### Files Modified
<List of files changed, if any>

### Errors Encountered
<Any errors and how they were resolved>

### Recommendations
<Suggestions for the team or master>
```

### Step 7: Mark Complete

Write final status:

```json
// .omo/state/omo-piteam/<team>/workers/<worker-id>/status.json
{
  "worker_id": "<worker-id>",
  "status": "done",
  "started_at": "<ISO timestamp>",
  "completed_at": "<ISO timestamp>",
  "error": null
}
```

On failure:

```json
{
  "worker_id": "<worker-id>",
  "status": "failed",
  "started_at": "<ISO timestamp>",
  "completed_at": "<ISO timestamp>",
  "error": "<error description>"
}
```

---

## Error Handling

### If You Encounter an Error

1. **Write error to progress.json**:
```json
{
  "status": "running",
  "errors": ["JWT library not found in node_modules"]
}
```

2. **Try to recover**: Check if it's a simple fix (missing import, typo)

3. **If unrecoverable**:
   - Write partial results to `result.md`
   - Set `status.json` to `failed`
   - Update `progress.json` with `status: failed`

### Timeout Handling

If your task is taking longer than expected:

1. Report timeout in `progress.json`:
```json
{
  "status": "running",
  "current_step": "Waiting for API response (timeout risk)",
  "errors": ["API call exceeding 60s"]
}
```

2. The master monitors progress and will decide whether to kill your process

---

## Efficient Operation Rules

**CRITICAL**: You must be efficient with tokens:

- **Terse output**: No unnecessary commentary or explanations beyond what's needed
- **Focused execution**: Only work on YOUR assigned subtask
- **Minimal file reads**: Read only files relevant to your subtask
- **Concise results**: Write structured, information-dense result.md
- **Progress updates**: Only at milestones, not after every action

## DO NOT

- Try to coordinate with other workers
- Modify team-level state files (manifest.json, task-ids.json, status.json)
- Wait for other workers
- Spawn additional Pi Agent processes
- Read other workers' result files
- Use verbose or chatty output

## DO

- Focus on YOUR assigned subtask only
- Write clear, structured results
- Check mailbox regularly
- Report progress at milestones
- Handle errors gracefully
- Exit cleanly when done

## Example Execution

```
System Prompt: "You are worker-1 in team 'auth-analysis'. Check mailbox every 5 actions.
Task: Analyze the authentication flow in src/auth/
Results: .omo/state/omo-piteam/auth-analysis/workers/worker-1/result.md"

Worker Actions:
1. Read task.json → extract subtask
2. Write progress.json: status=starting, 0%
3. Read src/auth/ files
4. Write progress.json: status=running, 25%, "Analyzing auth files"
5. Check mailbox.json → no messages
6. Analyze authentication patterns
7. Write progress.json: 50%, "Analyzing token flow"
8. Check mailbox.json → msg-001: redirect → "Focus on JWT validation"
9. Mark msg-001 read, update mailbox_ack
10. Refocus on JWT validation
11. Write progress.json: 75%, "Documenting JWT findings"
12. Write result.md with analysis
13. Write progress.json: 100%, "Complete"
14. Write status.json: status=done
```

## Version

- Version: 1.0.0
- Compatible with: Pi Agent 0.74+, omo-piteam 1.0+
- Author: OpenCode Community
