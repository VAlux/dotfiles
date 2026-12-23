# dotfiles

My terminal, editor and AI assistant setup, installed with one script.

| Tool | What it's for | Config |
| --- | --- | --- |
| [Ghostty](https://ghostty.org) | Terminal | [`ghostty/`](ghostty) |
| [Rex](https://www.superlogical.com/rex/docs) | Terminal sessions, tabs and panes | [`rex/`](rex) |
| [Neovim](https://neovim.io) + [LazyVim](https://www.lazyvim.org) | Editor | [`nvim/`](nvim) |
| [Codex](https://developers.openai.com/codex) | AI coding assistant | [`codex/`](codex) |
| [Claude Code](https://code.claude.com/docs/en/overview) | AI coding assistant | [`claude/`](claude) |

Vim-style keys throughout, dark themes, and one font: Iosevka Nerd Font Mono.

## Quickstart

**1. Install the tools you want.** The script sets them up but doesn't install them, and you can skip any you don't use. Neovim needs to be 0.11.2 or newer.

**2. Clone and run:**

```sh
git clone https://github.com/VAlux/dotfiles.git ~/dotfiles
cd ~/dotfiles
./bootstrap.sh
```

**3. Restart your terminal and open `nvim`.** Its plugins install themselves the first time.

> [!NOTE]
> The Claude Code settings turn off the warning shown before bypassing permission prompts. To keep the warning, delete `skipDangerousModePermissionPrompt` from [`settings.json.template`](claude/settings.json.template) before step 2.

## What the script does

[`bootstrap.sh`](bootstrap.sh) is safe to run again at any time.

- **Links the configs** into `~/.config` and `~/.claude`, so editing a file here changes the live setup.
- **Backs up what it replaces**, as `<name>.bak.<date>` next to the original.
- **Merges Claude Code settings** into yours. It sets the status line and only fills in what's missing elsewhere.
- **Merges Codex settings** when Codex and Python 3.11 or newer are installed. It applies the tracked status line and fills in missing defaults.
- **Installs `jq` and the font** if you don't have them.
- **Sets the Rex theme and layout**, on macOS.

It's made for macOS. On Linux, the Rex app preferences are skipped.

## The tools

### Ghostty

| Keys | Action |
| --- | --- |
| `Ctrl` `Shift` `O` | Drop-down terminal, from any app |
| `Ctrl` `Alt` `H` `J` `K` `L` | New split: left, down, up, right |
| `Ctrl` `Shift` `H` `J` `K` `L` | Move between splits |
| `Ctrl` `0` | Make splits equal |

On a Mac, the left `Option` key works as `Alt`.

### Rex

Dark Ink Meridian theme, with compact panes and vertical tabs on the left.

| Keys | Action |
| --- | --- |
| `Ctrl` `Shift` `Enter` | Drop-down terminal |
| `Ctrl` `Alt` `Shift` `Enter` | New floating pane |
| `Alt` `H` `J` `K` `L` | Move between panes |
| `Alt` `Shift` `Cmd` `H` `J` `K` `L` | Move the pane itself |

### Neovim

LazyVim with the Catppuccin Macchiato theme. Press `Space` and wait to see the available shortcuts.

Languages set up: Docker, Java, JSON, Markdown, Python, Rust, Scala, TypeScript and YAML.

### Claude Code

Vim editing in the prompt, and a status line showing where you are and how much you've used:

```
dotfiles (main) Opus 5.5 high ctx: ████░░░░░░ 37%
▀▀▀▀▀▀▀▀▀▀ 5h 42% →17:05 (2h05m)  7d 71% →15 Dec (4d)
```

- **Top:** folder, branch, model, effort, and how full the conversation's context is.
- **Bottom:** 5-hour and 7-day plan usage, and when each resets.
- **Colors:** green, amber from 60%, red from 85%.

| Keys | Action |
| --- | --- |
| `Alt` `P` | Pick a model |
| `Alt` `T` | Turn thinking on or off |
| `Ctrl` `G` | Write the prompt in your editor |
| `Ctrl` `S` | Set the prompt aside for later |

All shortcuts are in [`keybindings.json`](claude/keybindings.json).

### Codex

[`codex/config.toml`](codex/config.toml) tracks the model, reasoning effort,
personality, and TUI defaults, including the Claude-style footer. Bootstrap merges
these settings into `$CODEX_HOME/config.toml` (normally `~/.codex/config.toml`).
To apply only the Codex configuration, run `python3.11 codex/install-config.py`
or use a newer Python. Start a new Codex CLI session to load the footer.

The installer backs up the user config when it changes. Existing preferences
take precedence except for the status-line settings and provider registration.
