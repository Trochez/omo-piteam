# OMO-PiTeam: Pi Agent-Based Team Orchestration

**Version**: 1.0.0
**Compatible With**: Pi Agent 0.74+, OpenCode 1.x, oh-my-opencode 3.x+
**Author**: OpenCode Community
**License**: Open Source

---

## What is OMO-PiTeam?

**OMO-PiTeam** is a platform-agnostic parallel execution skill that spawns **Pi Agent** workers in tmux panes with a live dashboard, mailbox-based master-to-worker communication, and efficient token usage.

### Key Difference from OMO-Team

| Aspect | OMO-Team | OMO-PiTeam |
|--------|----------|------------|
| Workers | OpenCode subagents | Pi Agent in tmux |
| Dashboard | None | Live (progress %, status) |
| Communication | Result files only | Result files + mailbox |
| Validation | None | Post-completion |
| Platform | OpenCode only | Agnostic |
| Model | Per-category | Single (nemotron-3-nano) |

---

## Installation

### Prerequisites

- **Pi Agent** 0.74+ (`pi --version`)
- **tmux** 3.x+ (`tmux -V`)
- **jq** 1.7+ (`jq --version`)
- **git** (`git --version`)
- **OPENROUTER_API_KEY** env var set (or relevant provider API key)

### Install from GitHub (Recommended)

```bash
# Clone and install in one step
mkdir -p ~/.agents/skills/omo-piteam
git clone git@github.com:Trochez/omo-piteam.git /tmp/omo-piteam-install
cp /tmp/omo-piteam-install/SKILL.md /tmp/omo-piteam-install/piworker-SKILL.md \
   /tmp/omo-piteam-install/dashboard.sh /tmp/omo-piteam-install/spawn-worker.sh \
   /tmp/omo-piteam-install/monitor.sh /tmp/omo-piteam-install/validate.sh \
   ~/.agents/skills/omo-piteam/
chmod +x ~/.agents/skills/omo-piteam/*.sh
rm -rf /tmp/omo-piteam-install
```

### Install from Local Copy

```bash
mkdir -p ~/.agents/skills/omo-piteam
cp ./omo-piteam/* ~/.agents/skills/omo-piteam/
chmod +x ~/.agents/skills/omo-piteam/*.sh
```

### One-Liner Install (for CI/automation)

```bash
mkdir -p ~/.agents/skills/omo-piteam && \
git clone https://github.com/Trochez/omo-piteam.git /tmp/omo-piteam-install && \
cp /tmp/omo-piteam-install/{SKILL.md,piworker-SKILL.md,dashboard.sh,spawn-worker.sh,monitor.sh,validate.sh} ~/.agents/skills/omo-piteam/ && \
chmod +x ~/.agents/skills/omo-piteam/*.sh && \
rm -rf /tmp/omo-piteam-install && \
echo "omo-piteam skill installed successfully"
```

### Verify Installation

```bash
ls ~/.agents/skills/omo-piteam/
# Should show: SKILL.md  piworker-SKILL.md  dashboard.sh  spawn-worker.sh  monitor.sh  validate.sh

bash -n ~/.agents/skills/omo-piteam/dashboard.sh && echo "dashboard.sh: OK"
bash -n ~/.agents/skills/omo-piteam/spawn-worker.sh && echo "spawn-worker.sh: OK"
bash -n ~/.agents/skills/omo-piteam/monitor.sh && echo "monitor.sh: OK"
bash -n ~/.agents/skills/omo-piteam/validate.sh && echo "validate.sh: OK"
```

### Verify

```bash
ls ~/.agents/skills/omo-piteam/
# SKILL.md  piworker-SKILL.md  dashboard.sh  spawn-worker.sh  monitor.sh  validate.sh  README.md
```

---

## Quick Start

```bash
/omo-piteam "analyze the authentication module"
/omo-piteam 3 "implement user authentication"
/omo-piteam 2 "review code" --validate="npm test"
```

---

## Arguments

| Argument | Required | Default | Description |
|----------|----------|---------|-------------|
| `N` | No | Auto | Worker count (omit for auto-estimation) |
| `"<task>"` | Yes | - | Task description |
| `--model` | No | `nvidia/nemotron-3-nano-30b-a3b` | Worker model |
| `--provider` | No | `openrouter` | Pi provider |
| `--validate` | No | Auto-detect | Validation command |
| `--team` | No | Auto-derived | Team name |
| `--auto` | No | False | Force auto-estimation |
| `--monitor-interval` | No | `15` | Dashboard refresh (seconds) |

---

## File Structure

```
./omo-piteam/
├── SKILL.md              # Skill definition
├── piworker-SKILL.md     # Worker protocol
├── spawn-worker.sh       # Spawns Pi Agent in tmux
├── dashboard.sh          # Live dashboard display
├── monitor.sh            # Background monitoring loop
├── validate.sh           # Post-completion validation
└── README.md             # This file
```

---

## State Directory

```
.omo/state/omo-piteam/<team>/
├── manifest.json
├── task-ids.json
├── status.json
├── errors.json
├── validation-result.txt
├── validation-output.txt
├── final-report.md
└── workers/
    ├── worker-1/
    │   ├── task.json
    │   ├── progress.json
    │   ├── mailbox.json
    │   ├── result.md
    │   └── status.json
    └── worker-N/
        └── ...
```

---

## Scripts

### spawn-worker.sh
```bash
bash ./omo-piteam/spawn-worker.sh <team> <worker-id> [model] [provider]
```

### dashboard.sh
```bash
bash ./omo-piteam/dashboard.sh <team> [interval_seconds]
```

### monitor.sh
```bash
bash ./omo-piteam/monitor.sh <team> [interval_seconds]
```

### validate.sh
```bash
bash ./omo-piteam/validate.sh <team> [custom_command]
```

---

## Mailbox Communication

Master writes to worker's `mailbox.json`:

```json
{
  "messages": [{
    "id": "msg-001",
    "instruction": "redirect",
    "message": "Focus on JWT validation",
    "priority": "high",
    "timestamp": "2026-05-12T22:46:00Z",
    "read": false
  }]
}
```

Instructions: `redirect`, `add_context`, `stop`, `escalate`, `pause`, `resume`

---

## Worker Progress

Workers self-report to `progress.json`:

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
  "mailbox_ack": null
}
```

---

## Version History

| Version | Date | Changes |
|---------|------|---------|
| 1.0.0 | 2026-05-12 | Initial release |
