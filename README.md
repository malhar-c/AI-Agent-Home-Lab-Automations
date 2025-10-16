# Home Lab Automations

A collection of PowerShell scripts and configuration guides for managing Windows home lab environments, with a focus on WSL 2 integration and AI agent automation.

## Table of Contents

- [Overview](#overview)
- [Automation Architecture (n8n + EDITH)](#automation-architecture-n8n--edith)
- [Scripts](#scripts)
  - [Start-WSL.ps1](#start-wslps1)
  - [Remote-ComputerLock.ps1](#remote-computerlockps1)
  - [Remote-LockCheck.ps1](#remote-lockcheckps1)
- [Guides](#guides)
  - [SSH Default Shell Configuration](#ssh-default-shell-configuration)
  - [WSL 2 Auto-Shutdown Solution](#wsl-2-auto-shutdown-solution)
- [Prerequisites](#prerequisites)
- [Installation](#installation)
- [Contributing](#contributing)

## Overview

This repository contains PowerShell automation scripts and configuration guides designed to simplify home lab management on Windows systems. It is part of an n8n-based automation stack where a primary AI agent manager (EDITH) orchestrates other agents and tools, with Telegram used as a conversational interface.

Focus areas:

- n8n workflows that route requests to the right agent (Simple vs Fixer)
- EDITH agent manager system prompt and JSON I/O contract
- WSL 2 lifecycle management and keep-alive configuration
- Remote SSH optimization for AI agents and LLMs
- Automated system monitoring and control scripts

## Scripts

### Start-WSL.ps1

**Location:** `Useful Remote SSH Scripts/Start-WSL.ps1`

**Purpose:** Starts WSL 2 distributions with clear status reporting, designed for AI agent integration.

**Features:**

- Automatic distribution detection (default or specified)
- Status reporting with clear SUCCESS/ERROR/WARNING messages
- WSL timeout configuration detection and reporting
- Handles Unicode encoding issues from WSL output

**Usage:**

```powershell
# Start the default WSL distribution
.\Start-WSL.ps1

# Start a specific distribution
.\Start-WSL.ps1 -DistributionName "Ubuntu-24.04"
```

**Example Output:**

```
[INFO] Checking WSL status...
[INFO] Target distribution: Ubuntu-24.04
[INFO] WSL timeouts: Instance=4h, VM=4h
[SUCCESS] WSL distribution 'Ubuntu-24.04' is already running
```

## Automation Architecture (n8n + EDITH)

This repo is part of a larger n8n-based automation for a home lab. At the center is EDITH — an AI assistant and Agent Manager — that receives requests (from users or systems), validates them, and routes them to the correct downstream agent.

- EDITH system prompt: see `AI Agent Manager sys Prompt.txt`
- Messaging interface: Telegram (via n8n Telegram nodes/webhooks)
- Execution layer: PowerShell scripts (this repo) and OS tools (WSL, OpenSSH)

Message types EDITH handles:

- automatic — Triggered by monitoring or other systems; EDITH must validate via HTTP tools and route without asking questions.
- manual — Triggered by a person; EDITH can ask clarifying questions if needed.
- agent — Response from a downstream agent; EDITH summarizes and reports back.

Agent routing:

- Simple Agent — Read-only or simple actions like checking PC health, GPU/RAM usage, lock status, or Home Assistant status; may also lock the desktop.
- Fixer Agent — Advanced diagnosis and remediation; can run commands with approval or via predefined safe automations and reports detailed outcomes.

EDITH output contract (JSON):
{
"whichAgent": "simple | fixer | none",
"message": "Short message for the end user",
"problem": "Concise description for the selected agent"
}

Validation-first principle:

- If EDITH can verify a service via HTTP (e.g., Ollama or Firecrawl health), it responds with whichAgent = "none" and a summary, avoiding unnecessary agent calls.
- If a service is down or a fix is needed, EDITH selects the appropriate agent and passes along the problem context.

This design keeps routine checks lightweight while enabling robust, permissioned fixes when needed.

## Guides

### SSH Default Shell Configuration

When using remote SSH from the AI agent, the default Windows command prompt (`cmd.exe`) is difficult to work with, especially for LLMs. To set Git Bash as the default shell for OpenSSH, run the following command in an **Administrator PowerShell**:

```powershell
New-ItemProperty -Path "HKLM:\SOFTWARE\OpenSSH" -Name DefaultShell -Value "C:\Program Files\Git\bin\bash.exe" -PropertyType String -Force
```

---

### Remote-ComputerLock.ps1

**Description:**  
Remote-compatible PowerShell script to lock a Windows computer. Designed to work over SSH/remote connections where traditional lock methods (like `rundll32.exe user32.dll,LockWorkStation`) may fail.

**Location:** `Useful Remote SSH Scripts/Remote-ComputerLock.ps1`

**Features:**

- Works over remote SSH sessions
- Multiple fallback methods for reliability
- Checks if computer is already locked before attempting
- Uses `tsdiscon.exe` to disconnect the active session
- Provides clear status messages

**Usage:**

```powershell
.\Useful Remote SSH Scripts\Remote-ComputerLock.ps1
```

**Example Output:**

```
Attempting to lock computer remotely...
Computer locked successfully using tsdiscon.
```

---

### Remote-LockCheck.ps1

**Description:**  
Remote-compatible PowerShell script to check if a Windows computer is currently locked. Returns clear status even when run over SSH/remote connections.

**Location:** `Useful Remote SSH Scripts/Remote-LockCheck.ps1`

**Features:**

- Works over remote SSH sessions
- Multiple detection methods (session state, lock screen processes, registry)
- Returns simple LOCKED/UNLOCKED status
- No admin rights required for basic checks

**Usage:**

```powershell
.\Useful Remote SSH Scripts\Remote-LockCheck.ps1
```

**Example Output:**

```
LOCKED
```

or

```
UNLOCKED
```

---

## Guides

**Problem:**

By design, WSL 2 will automatically shut down when there are no active terminal sessions or running processes. This can cause issues for automations or agents that expect WSL to always be available, since tools that run individual commands do not keep an active session alive.

**References:**

- [Microsoft WSL FAQ](https://learn.microsoft.com/en-us/windows/wsl/faq#will-wsl-shut-down-when-i-close-my-terminal)
- [GitHub WSL Issue #4150](https://github.com/microsoft/WSL/issues/4150)

**Workarounds:**

- **Background Process Method:** Run a persistent background process inside WSL to keep it alive:
  - `sleep infinity` - Keep WSL running indefinitely
  - `sleep 4h` - Keep WSL running for 4 hours, then allow auto-shutdown
  - `sleep 8h` - Keep WSL running for 8 hours (useful for work days)
  - `while true; do sleep 3600; done` - Sleep for 1 hour intervals in a loop
- **Scheduled Task Method:** Use a scheduled task or automation on Windows to periodically start WSL or check its status.

**Recommended Fix (Preferred): Configure WSL Idle Timeouts**

WSL now supports native idle timeouts via `%USERPROFILE%\.wslconfig` on recent versions (WSL 2.5.4+). This is more reliable than background sleeps.

- Time-limited keep-alive (4 hours) used here:

  ```ini
  [general]
  instanceIdleTimeout=14400000

  [wsl2]
  vmIdleTimeout=14400000
  ```

  - `instanceIdleTimeout` controls per-distro shutdown after idle (ms). Place under `[general]`.
  - `vmIdleTimeout` controls the WSL2 VM shutdown after all instances exit (ms). Place under `[wsl2]`.
  - Special values: `-1` never shut down; `0` shut down immediately; positive integer = milliseconds.

Steps:

1. Ensure a recent WSL: `wsl --version` should be 2.5.4 or later (you're on 2.5.10.0).
2. Create `%USERPROFILE%\.wslconfig` with the config above.
3. Restart WSL: `wsl --shutdown` and then start your distro.
4. Verify: `wsl -l -v` should show your distro Running and it will remain for up to 4 hours of idle.

Notes:

- If you see "Unknown key" errors, update WSL (`wsl --update`).
- You can change 4 hours to another duration by adjusting the milliseconds.
- Background sleep hacks are no longer necessary with supported WSL versions.

---

## Prerequisites

- **Windows 10/11** with WSL 2 installed
- **WSL Version**: 2.5.4 or later (for timeout configuration support)
  - Check your version: `wsl --version`
  - Update if needed: `wsl --update`
- **PowerShell**: Version 5.1 or later
- **Git**: For cloning the repository (optional)
- **Python**: For pre-commit hooks (optional, but recommended for contributors)
  - Install Python 3.6+ from [python.org](https://python.org)
  - Install pre-commit: `pip install pre-commit`

---

## Installation

1. **Core Scripts Installation:**

    ```powershell
    git clone https://github.com/yourusername/home-lab-automations.git
    cd home-lab-automations
    ```

2. **Pre-commit Hooks Setup (Recommended for Contributors):**

    Pre-commit hooks automatically scan for secrets before commits to prevent accidental exposure of sensitive data.

    ```bash
    # Install pre-commit framework
    pip install pre-commit

    # Install the hooks in this repository
    pre-commit install

    # Optional: Run hooks on all files to verify setup
    pre-commit run --all-files
    ```

    **What this does:**
    - Scans staged files for secrets (API keys, passwords, tokens, etc.) before each commit
    - Uses TruffleHog, the same tool as our GitHub Actions CI/CD pipeline
    - Blocks commits containing detected secrets
    - Runs automatically on `git commit` (no manual intervention needed)

2. **n8n + EDITH Setup:**

   - Install n8n as per [official docs](https://docs.n8n.io/hosting/)
   - Create Telegram bot and configure webhooks in n8n
   - Load EDITH AI Agent Manager prompt from `AI Agent Manager sys Prompt.txt`
   - Configure n8n workflows:
     - Telegram message ingestion
     - EDITH request processing
     - Simple Agent script access
     - Fixer Agent script access with safeguards
   - Do NOT store sensitive keys in the script repository

3. **Configure WSL timeouts (recommended):**

   - Create or edit `%USERPROFILE%\.wslconfig`
   - Add the timeout configuration from the "WSL 2 Auto-Shutdown Issue" guide above
   - Restart WSL: `wsl --shutdown`

4. **Test the scripts and agent response:**

   ```powershell
   # Test scripts directly
   .\Start-WSL.ps1

   # Test through Telegram (if configured)
   # Send: "Check if WSL is running"
   # EDITH should validate & respond via Simple Agent
   ```

---

## Contributing

Contributions are welcome! If you have improvements, bug fixes, or additional automation scripts:

1. Fork this repository
2. Create a feature branch (`git checkout -b feature/your-feature-name`)
3. **Set up pre-commit hooks** (see Installation section above)
4. Commit your changes (`git commit -am 'Add new feature'`)
5. Push to the branch (`git push origin feature/your-feature-name`)
6. Open a Pull Request

Please ensure your code:

- Includes clear comments and documentation
- Follows PowerShell best practices
- Is tested in your environment before submitting
- **Does not contain secrets** (pre-commit hooks will prevent commits with detected secrets)

**Note:** If you need to commit files that legitimately contain secret-like patterns (e.g., test fixtures, documentation examples), you can bypass the hook for that specific commit using `git commit --no-verify`. However, ensure these are not real secrets and consider adding them to `.gitignore` or marking them appropriately.

## Acknowledgments

- WSL timeout solution inspired by [this Reddit discussion](https://www.reddit.com/r/bashonubuntuonwindows/comments/1lj47pf/wsl_timeouts_what_is_the_difference_between/)
- Built for seamless integration with AI agents and automation tools
