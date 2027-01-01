# bgrun

[![CI](https://github.com/bethropolis/bgrun/actions/workflows/release.yml/badge.svg)](https://github.com/bethropolis/bgrun/actions/workflows/release.yml)
[![License: MIT](https://img.shields.io/github/license/bethropolis/bgrun)](LICENSE)

> **Run long-running background tasks easily. Perfect for development servers, test suites, and AI agent automation loops.**

`bgrun` manages your background tasks so you can keep working without terminal lockups. Start servers, track their readiness, tail logs, and shut them down; all over an automatic background daemon using structured JSON payloads.

bgrun is written in Blood.

## Install

```bash
# Quick install (Linux)
curl -fsSL https://bethropolis.github.io/bgrun/install.sh | sh

# AUR (Arch Linux)
yay -S bgrun-bin

# Homebrew (Linux)
brew tap bethropolis/tap && brew install --cask bethropolis/tap/bgrun

# From source (requires the Blood compiler 0.0.30+)
curl -fsSL https://github.com/anomalyco/blood/raw/v0.0.30/tools/install/install.sh -o /tmp/blood-install.sh
sh /tmp/blood-install.sh --version 0.0.30
export PATH="$HOME/.blood/bin:$PATH"
./install.sh
```

## Quick start

### 1. Run a Process
Launch a process in the background and tell `bgrun` exactly when it is ready to handle traffic:
```bash
bgrun run --name dev-server --ready-when-port 3000 "npm run dev"
```

Jobs use a PTY by default; pass `--piped` to opt out.

### 2. Coordinate Your Workflow
Block execution only until the server is actually ready, inspect its logs, or terminate it cleanly:
```bash
# Block until ready (not a must!)
bgrun wait dev-server --timeout 30s

# Check on-demand logs
bgrun tail dev-server --lines 10

# Clean up
bgrun kill dev-server
```

### 3. Interactive TUI
Prefer a full-screen view over typing commands? Launch the TUI with `bgrun tui` or `bgrun -i`. It shows a live job rail and an embedded terminal, lets you type straight into any live PTY, and exposes a `Ctrl+K` command palette. Press `,` to choose from 30 built-in themes (including Catppuccin, Dracula, Tokyo Night, Nord, Gruvbox, Solarized, and Rosé Pine), change the layout, rail width, mouse support, and polling interval with a live preview; preferences persist in `~/.config/bgrun/tui.toml`. Quitting the TUI leaves the daemon and jobs running.

![bgrun interactive TUI](docs/preview.png)

---

## Commands

| Command | Purpose |
|---------|---------|
| `bgrun run [flags] <cmd...>` | Start a background job |
| `bgrun tui` | Launch the full-screen interactive TUI |
| `bgrun list [--workspace <ws>]` | List all jobs |
| `bgrun status <id>` | Get job state |
| `bgrun wait <id> --timeout <d>` | Block until ready |
| `bgrun tail <id> [--digest] [--level <l>]` | Show logs |
| `bgrun diff <id>` | New log lines since last call |
| `bgrun send <id> <data>` | Write to stdin |
| `bgrun stats <id>` | Show CPU/RSS/uptime |
| `bgrun kill <id> [--workspace <ws>]` | Terminate job(s) |
| `bgrun attach <id>` | Attach to PTY job interactively |
| `bgrun expect <id> <pattern>` | Wait for log line matching pattern |
| `bgrun schema <command>` | Print JSON Schema for command args |
| `bgrun run-group <name> [name...]` | Start multiple named jobs in parallel |
| `bgrun screen <id> [--lines N]` | Show last N lines from in-memory ring buffer |
| `bgrun clean [--workspace <ws>]` | Remove all terminated jobs |
| `bgrun skill install <dir>` | Install embedded skill bundle |

## Docs

- [Command Reference](docs/commands.md)
- [bgrun.toml](docs/bgrun-toml.md)
- [Architecture](docs/architecture.md)
- [Development Guide](docs/development.md)
- [Testing](docs/testing.md)
- [Release Notes](docs/release-notes.md)
- [OpenCode Skill](docs/bgrun/SKILL.md)

## Package layout

| Package | Role |
|---------|------|
| `proto` | Shared wire/model types and JSON codecs |
| `core` | Job state machine, config parser, paths |
| `daemon` | Spawns/monitors process trees, logs, readiness, limits |
| `cli` | User-facing CLI, daemon client, MCP server |
| `tui` | Full-screen interactive terminal UI |
| `static` | Checked-in man page, shell completions, and skill/docs assets |

## Development

Requires the Blood compiler 0.0.30+. From the repository root:

```bash
./build.sh          # fetch deps, check, test, build target/bgrun and target/bgrun-daemon
blood lint
```

See the [Development Guide](docs/development.md) and [Testing](docs/testing.md).

## License

MIT
