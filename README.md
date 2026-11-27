# Hyprland dotfiles

A complete Hyprland desktop for Arch Linux: Waybar, a Quickshell launcher/sidebar/calendar,
and a **theme switcher that recolors everything at once** (wallpaper, bar, launcher, terminal,
window borders, lock screen, GTK apps, folder icons and VS Code) when you pick a wallpaper.

<!-- Add a screenshot: save it as screenshot.png in the repo root and uncomment the next line. -->
<!-- ![Desktop](screenshot.png) -->

## Install

```bash
git clone https://github.com/schepelmann/hyprland-dotfiles.git
cd hyprland-dotfiles
./install.sh
```

The installer walks you through everything and changes nothing before you confirm:

1. **Required packages.** Shows what the desktop needs (Hyprland, Waybar, Quickshell, fonts, …)
   and which of those you already have.
2. **Optional extras.** A checklist you can tick and untick: nwg-displays, Zen Browser or
   Firefox, Thunderbird, keyring auto-unlock, GTK themes, VS Code or Code - OSS, sidebar tools,
   Korean input, zsh config. Zen and VS Code come from the AUR; pick Firefox and Code - OSS
   instead if you'd rather use only the official repos (no AUR helper is installed then).
3. **Keyboard layout.** Detected from your system; change it if you like.
4. **The plan.** A summary of everything that will happen. Confirm, and it runs.

Your existing configs are **moved to `~/.config-backup-<date>/`** first, so nothing is lost.
Personal apps (Spotify, Discord, Steam, …) are deliberately not installed.

Options:

| | |
|---|---|
| `./install.sh --yes` | accept all defaults, no questions |
| `./install.sh --dotfiles-only` | only install the configs, no packages |

Then log out, start **Hyprland** (from your login manager, or `Hyprland` on a TTY) and press
<kbd>SUPER</kbd>+<kbd>T</kbd> to pick a theme.

## Themes

Catppuccin, Everforest, Gruvbox, OneDark and Tokyonight, each in Dark and Light.
The theme comes from the **folder a wallpaper is in**:

```
~/Pictures/Wallpaper/<Theme>/<Dark|Light>/your-image.jpg
```

The installer creates a simple gradient wallpaper for each theme so it works right away.
Drop your own images into those folders and they show up in the picker.

## Shortcuts

| Keys | Action |
|---|---|
| <kbd>SUPER</kbd>+<kbd>Enter</kbd> | Terminal (kitty) |
| <kbd>SUPER</kbd>+<kbd>Space</kbd> | App launcher |
| <kbd>SUPER</kbd>+<kbd>E</kbd> | File manager (Nemo) |
| <kbd>SUPER</kbd>+<kbd>T</kbd> | Wallpaper & theme picker |
| <kbd>SUPER</kbd>+<kbd>I</kbd> | Sidebar: AI chat, translate, spell check |
| <kbd>SUPER</kbd>+<kbd>L</kbd> | Lock |
| <kbd>SUPER</kbd>+<kbd>Q</kbd> | Close window |
| <kbd>SUPER</kbd>+<kbd>F</kbd> | Fullscreen |
| <kbd>SUPER</kbd>+<kbd>V</kbd> | Toggle floating |
| <kbd>SUPER</kbd>+<kbd>1</kbd>…<kbd>0</kbd> | Go to workspace |
| <kbd>SUPER</kbd>+<kbd>SHIFT</kbd>+<kbd>1</kbd>…<kbd>0</kbd> | Move window to workspace |
| <kbd>SUPER</kbd>+<kbd>S</kbd> | Scratchpad |
| <kbd>Print</kbd> | Screenshot (Flameshot) |
| <kbd>SUPER</kbd>+<kbd>M</kbd> | Log out |

Click the clock for the calendar, media controls and a timer.

## Good to know

- **Monitors:** arrange them with `nwg-displays`. Without it, every screen uses its preferred
  resolution and automatic placement.
- **Laptop lid:** closing it locks the screen (and the laptop sleeps). With an external screen
  connected, the laptop screen just turns off and its workspaces move over.
- **Idle:** locks after 10 minutes, screens turn off after 15.
- **AI sidebar:** uses the [Claude Code CLI](https://claude.ai/code) if installed and logged in,
  or local models through Ollama (optional in the installer).
- **Libadwaita apps** (GNOME apps) follow dark/light mode but not the theme colors; that's a
  libadwaita limitation.

## Uninstall

Move the folders from your `~/.config-backup-<date>/` back into `~/.config`.
