#!/usr/bin/env bash
#
# Installs this Hyprland desktop on Arch Linux (or an Arch-based distro).
#
#   ./install.sh                  interactive install (recommended)
#   ./install.sh --yes            same, but accept all defaults without asking
#   ./install.sh --dotfiles-only  only put the configs in place, install no packages
#
# Nothing is changed before you've seen the full plan and confirmed it.
# Existing configs are moved to ~/.config-backup-<date>/ first. Safe to re-run.

set -euo pipefail

REPO=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
CONFIG_DIRS=(hypr kitty quickshell rofi theme-switcher waybar)
# Machine-specific files kept from an existing install instead of being replaced
KEEP_FILES=(hypr/monitors.lua theme-switcher/current-theme)
DEFAULT_THEME=Catppuccin/Dark

# ---------------------------------------------------------------------------
# Packages
# ---------------------------------------------------------------------------

# Required: the desktop doesn't work properly without these. "Group|description|packages"
REQUIRED_GROUPS=(
    "Hyprland|Window manager, lock screen, idle daemon, auth dialogs|hyprland hyprlock hypridle hyprpolkitagent xdg-desktop-portal-hyprland xdg-desktop-portal-gtk qt5-wayland qt6-wayland"
    "Desktop shell|Bar, launcher/sidebar/calendar, menus, notifications, wallpapers|waybar quickshell rofi swaync awww"
    "Apps used by shortcuts|Terminal, file manager, screenshots, volume mixer|kitty nemo flameshot grim pavucontrol"
    "Audio & media|PipeWire, media keys, brightness keys, timer sound|pipewire pipewire-pulse wireplumber playerctl brightnessctl sound-theme-freedesktop"
    "Network, Bluetooth, power|Tray applets and the power-profile switch in the bar|networkmanager network-manager-applet bluez bluez-utils blueman power-profiles-daemon"
    "Fonts & icons|Nerd Font used everywhere, CJK + emoji, Papirus icons|ttf-noto-nerd noto-fonts noto-fonts-cjk noto-fonts-emoji papirus-icon-theme"
    "Script helpers|Used by the theme switcher and bar scripts|libnotify libvips pacman-contrib python python-gobject glib2 git xdg-user-dirs"
)

# Optional: "id|default (1/0)|label|description|repo packages|AUR packages|excludes"
# "excludes" names the other half of an either/or pair: ticking one unticks the other.
OPTIONS=(
    "nwg-displays|1|nwg-displays|Arrange monitors with a GUI (saves to hypr/monitors.lua)|nwg-displays|"
    "nwg-look|1|nwg-look|GUI for GTK settings (fonts, cursor)|nwg-look|"
    "zen|1|Zen Browser|Firefox-based browser (from the AUR)||zen-browser-bin|firefox"
    "firefox|0|Firefox|Browser from the official repos (instead of Zen)|firefox||zen"
    "keyring|1|Keyring auto-unlock|gnome-keyring, unlocked by your login password on the TTY (edits /etc/pam.d/login)|gnome-keyring libsecret seahorse|"
    "thunderbird|1|Thunderbird|Mail; its calendar events show up in the bar's calendar|thunderbird|"
    "gtk|1|GTK themes|App themes matching every color theme (downloaded from GitHub)|sassc|"
    "vscode|1|VS Code + themes|Editor that follows the color theme (Microsoft build, from the AUR)||visual-studio-code-bin|codeoss"
    "codeoss|0|Code - OSS + themes|Same editor, open-source build from the official repos (instead of VS Code)|code||vscode"
    "translate|1|Translate & spellcheck|Tools for the sidebar's translate/spelling tabs|translate-shell hunspell hunspell-en_us hunspell-de|"
    "languagetool|0|LanguageTool|Grammar check in the sidebar (needs Java, ~300 MB)|languagetool|"
    "ollama|0|Ollama|Run local AI models in the sidebar|ollama|"
    "korean|0|Korean input|fcitx5 with the Hangul input method|fcitx5 fcitx5-hangul fcitx5-configtool fcitx5-gtk fcitx5-qt|"
    "zsh|0|zsh config|zsh + this prompt as your login shell (backs up ~/.zshrc)|zsh zsh-completions|"
)

GTK_THEMES=(Catppuccin Everforest Gruvbox Tokyonight)
VSCODE_EXTENSIONS=(catppuccin.catppuccin-vsc enkia.tokyo-night jdinhlife.gruvbox sainnhe.everforest zhuangtongfa.material-theme)

# ---------------------------------------------------------------------------
# Output helpers
# ---------------------------------------------------------------------------

if [[ -t 1 ]]; then
    B=$'\e[1m' D=$'\e[2m' R=$'\e[0m' RED=$'\e[31m' GRN=$'\e[32m' YLW=$'\e[33m' BLU=$'\e[34m' MAG=$'\e[35m'
else
    B="" D="" R="" RED="" GRN="" YLW="" BLU="" MAG=""
fi

WARNINGS=()
STEP=0 STEPS=0
header() { printf '\n%s%s━━ %s %s%s\n' "$B" "$MAG" "$1" "$(printf '━%.0s' $(seq 1 $((60 - ${#1}))))" "$R"; }
step()   { STEP=$((STEP + 1)); printf '\n%s%s[%d/%d]%s %s%s%s\n' "$B" "$BLU" "$STEP" "$STEPS" "$R" "$B" "$*" "$R"; }
info()   { printf '  %s\n' "$*"; }
ok()     { printf '  %s✓%s %s\n' "$GRN" "$R" "$*"; }
warn()   { printf '  %s!%s %s\n' "$YLW" "$R" "$*" >&2; WARNINGS+=("$*"); }
die()    { printf '\n%sError:%s %s\n' "$RED" "$R" "$*" >&2; exit 1; }

ASSUME_YES=0
ask_yn() {   # ask_yn "question" default(y/n)
    local answer hint="[Y/n]"
    if [[ $2 == n ]]; then hint="[y/N]"; fi
    if ((ASSUME_YES)); then [[ $2 == y ]]; return; fi
    read -rp "  $1 $hint " answer || answer=""
    answer=${answer:-$2}
    [[ ${answer,,} == y* ]]
}

# ---------------------------------------------------------------------------
# Package helpers
# ---------------------------------------------------------------------------

preflight() {
    [[ $EUID -ne 0 ]] || die "Run this as your normal user, not as root. It asks for sudo when needed."
    command -v pacman >/dev/null || die "pacman not found. This installer is for Arch Linux and Arch-based distros."
    command -v sudo >/dev/null || die "sudo is needed to install packages. Install it and add yourself to the wheel group."
    local dir
    for dir in "${CONFIG_DIRS[@]}"; do
        [[ -d $REPO/$dir ]] || die "The repo looks incomplete: $REPO/$dir is missing."
    done
}

is_installed() { pacman -Qq "$1" &>/dev/null; }

# Prints the packages among "$@" that aren't installed yet.
missing_of() {
    local p
    for p in "$@"; do
        if ! is_installed "$p"; then printf '%s\n' "$p"; fi
    done
}

# remove_pkg <array name> <package>: drops an exact package name from the array.
remove_pkg() {
    local -n arr=$1
    local out=() p
    for p in "${arr[@]}"; do
        if [[ $p != "$2" ]]; then out+=("$p"); fi
    done
    arr=("${out[@]}")
}

aur_helper() {
    if command -v paru >/dev/null; then echo paru
    elif command -v yay >/dev/null; then echo yay
    fi
}

login_shell() { basename "$(getent passwd "$USER" | cut -d: -f7)"; }

# field "<a|b|c>" <index>
field() { local IFS='|'; local -a f; read -ra f <<<"$1"; printf '%s' "${f[$2]:-}"; }

# VS Code and Code - OSS share the theming setup, only their config folders differ.
editor_selected() { [[ ${SELECTED[vscode]:-0} == 1 || ${SELECTED[codeoss]:-0} == 1 ]]; }
editor_settings() {
    if [[ ${SELECTED[vscode]:-0} == 1 ]]; then echo ~/.config/Code/User/settings.json
    else echo ~/".config/Code - OSS/User/settings.json"
    fi
}
editor_cli() {
    if command -v code >/dev/null; then echo code
    elif command -v code-oss >/dev/null; then echo code-oss
    fi
}

# ---------------------------------------------------------------------------
# Interactive part: nothing is changed here
# ---------------------------------------------------------------------------

declare -A SELECTED EXCLUDES

# select_option <id>: ticks it and unticks the other half of its pair.
select_option() {
    SELECTED[$1]=1
    if [[ -n ${EXCLUDES[$1]} ]]; then SELECTED[${EXCLUDES[$1]}]=0; fi
}

show_required() {
    header "Required packages"
    info "The desktop needs these. Already installed ones are skipped."
    echo
    local group name desc pkgs missing total=0
    for group in "${REQUIRED_GROUPS[@]}"; do
        name=$(field "$group" 0) desc=$(field "$group" 1) pkgs=$(field "$group" 2)
        # shellcheck disable=SC2086
        missing=$(missing_of $pkgs | wc -l)
        total=$((total + missing))
        if ((missing == 0)); then
            printf '  %s✓%s %s%-26s%s %s%s%s\n' "$GRN" "$R" "$B" "$name" "$R" "$D" "$desc" "$R"
        else
            printf '  %s•%s %s%-26s%s %s %s(%d to install)%s\n' "$YLW" "$R" "$B" "$name" "$R" "$desc" "$YLW" "$missing" "$R"
        fi
        printf '      %s%s%s\n' "$D" "$pkgs" "$R"
    done
    echo
    if ((total == 0)); then
        ok "Everything required is already installed."
    else
        info "$B$total$R required package(s) will be installed."
    fi
}

choose_options() {
    local opt id
    for opt in "${OPTIONS[@]}"; do
        id=$(field "$opt" 0)
        SELECTED[$id]=$(field "$opt" 1)
        EXCLUDES[$id]=$(field "$opt" 6)
    done
    if ((ASSUME_YES)); then return; fi

    header "Optional extras"
    info "Type numbers to check/uncheck (e.g. ${B}3 5${R}), ${B}a${R} = all, ${B}n${R} = none."
    info "Press Enter when you're done."
    local input token i box
    while true; do
        echo
        i=0
        for opt in "${OPTIONS[@]}"; do
            i=$((i + 1))
            id=$(field "$opt" 0)
            box="[ ]"
            if [[ ${SELECTED[$id]} == 1 ]]; then box="[${GRN}x${R}]"; fi
            printf '  %2d %s %s%-24s%s %s%s%s\n' "$i" "$box" "$B" "$(field "$opt" 2)" "$R" "$D" "$(field "$opt" 3)" "$R"
        done
        echo
        read -rp "  Toggle: " input || input=""
        [[ -n $input ]] || break
        for token in ${input//,/ }; do
            case $token in
                a|A)
                    # Of each pair, the one listed first wins.
                    for opt in "${OPTIONS[@]}"; do SELECTED[$(field "$opt" 0)]=0; done
                    for opt in "${OPTIONS[@]}"; do
                        id=$(field "$opt" 0)
                        if [[ -z ${EXCLUDES[$id]} || ${SELECTED[${EXCLUDES[$id]}]} != 1 ]]; then select_option "$id"; fi
                    done
                    ;;
                n|N) for opt in "${OPTIONS[@]}"; do SELECTED[$(field "$opt" 0)]=0; done ;;
                *)
                    if [[ $token =~ ^[0-9]+$ ]] && ((token >= 1 && token <= ${#OPTIONS[@]})); then
                        id=$(field "${OPTIONS[token - 1]}" 0)
                        if [[ ${SELECTED[$id]} == 1 ]]; then SELECTED[$id]=0; else select_option "$id"; fi
                    else
                        printf '  %s?%s "%s" is not a number from the list\n' "$YLW" "$R" "$token"
                    fi
                    ;;
            esac
        done
    done
}

KB_LAYOUT=us
choose_keyboard() {
    local detected answer
    detected=$(localectl status 2>/dev/null | sed -n 's/.*X11 Layout: *//p' | head -n1)
    if [[ -z $detected || $detected == "(unset)" ]]; then
        # Fall back to the console keymap: "de-latin1" -> "de", "uk" -> "gb"
        detected=$(localectl status 2>/dev/null | sed -n 's/.*VC Keymap: *//p' | head -n1)
        detected=${detected%%-*}
        if [[ $detected == uk ]]; then detected=gb; fi
        if [[ ! $detected =~ ^[a-z]{2,3}$ ]]; then detected=""; fi
    fi
    KB_LAYOUT=${detected:-us}
    if ((ASSUME_YES)); then return; fi
    header "Keyboard layout"
    if [[ -n $detected ]]; then
        info "Hyprland will use the keyboard layout ${B}$KB_LAYOUT${R} (detected from your system)."
    else
        info "Hyprland will use the keyboard layout ${B}$KB_LAYOUT${R}."
    fi
    info "Press Enter to keep it, or type another layout code (e.g. us, de, fr, gb, us,de)."
    read -rp "  Layout: " answer || answer=""
    if [[ -n $answer ]]; then
        [[ $answer =~ ^[a-z,]+$ ]] || die "\"$answer\" doesn't look like a layout code."
        KB_LAYOUT=$answer
    fi
}

REPO_PKGS=() AUR_PKGS=()
collect_packages() {
    local group opt id p
    for group in "${REQUIRED_GROUPS[@]}"; do
        for p in $(field "$group" 2); do REPO_PKGS+=("$p"); done
    done
    for opt in "${OPTIONS[@]}"; do
        id=$(field "$opt" 0)
        [[ ${SELECTED[$id]} == 1 ]] || continue
        for p in $(field "$opt" 4); do REPO_PKGS+=("$p"); done
        for p in $(field "$opt" 5); do AUR_PKGS+=("$p"); done
    done

    # Already installed some other way? Don't add a second one (code and visual-studio-code-bin conflict).
    if command -v code >/dev/null; then
        remove_pkg AUR_PKGS visual-studio-code-bin
        remove_pkg REPO_PKGS code
    fi
    if command -v zen >/dev/null || command -v zen-browser >/dev/null; then remove_pkg AUR_PKGS zen-browser-bin; fi

    # power-profiles-daemon conflicts with these; pacman would abort the whole install.
    local other
    for other in tlp auto-cpufreq tuned-ppd; do
        if is_installed "$other"; then
            remove_pkg REPO_PKGS power-profiles-daemon
            warn "$other is installed, so power-profiles-daemon is skipped (the bar's power-profile switch won't work)."
            break
        fi
    done

    # Catch renamed/unavailable packages before pacman fails halfway.
    local unknown=()
    for p in "${REPO_PKGS[@]}"; do
        if ! is_installed "$p" && ! pacman -Si "$p" &>/dev/null; then unknown+=("$p"); fi
    done
    if ((${#unknown[@]})); then
        warn "Not found in your package database, skipped: ${unknown[*]} (running 'sudo pacman -Syu' first may help)"
        for p in "${unknown[@]}"; do remove_pkg REPO_PKGS "$p"; done
    fi
}

show_plan() {
    header "The plan"
    local missing_repo missing_aur
    if ((DOTFILES_ONLY)); then
        info "• No packages (--dotfiles-only)"
    else
        missing_repo=$(missing_of "${REPO_PKGS[@]}" | wc -l)
        missing_aur=$(missing_of "${AUR_PKGS[@]}" | wc -l)
        info "• Update the system and install ${B}$missing_repo${R} package(s) with pacman"
        info "  ${D}(sudo pacman -Syu --needed …: Arch needs a full update when installing packages)${R}"
        if ((missing_aur)); then
            info "• Install ${B}$missing_aur${R} AUR package(s): $(missing_of "${AUR_PKGS[@]}" | tr '\n' ' ')"
            if [[ -z $(aur_helper) ]]; then info "  ${D}(no AUR helper found: paru gets installed first)${R}"; fi
        fi
        info "• Enable Bluetooth, power profiles and NetworkManager (if no other network service runs)"
        if [[ ${SELECTED[keyring]} == 1 ]] && ! grep -q pam_gnome_keyring /etc/pam.d/login 2>/dev/null; then
            info "• Add pam_gnome_keyring to /etc/pam.d/login so a TTY login unlocks the keyring"
            info "  ${D}(the old file is kept as /etc/pam.d/login.bak)${R}"
        fi
    fi

    local d existing=()
    for d in "${CONFIG_DIRS[@]}"; do
        if [[ -e ~/.config/$d ]]; then existing+=("~/.config/$d"); fi
    done
    if [[ ${SELECTED[zsh]} == 1 && -e ~/.zshrc ]]; then existing+=("~/.zshrc"); fi
    if ((${#existing[@]})); then
        info "• Move your current configs to ${B}$BACKUP${R}:"
        info "  ${D}${existing[*]}${R}"
    fi
    info "• Install the configs: ${D}${CONFIG_DIRS[*]}${R}"
    info "• Keyboard layout: ${B}$KB_LAYOUT${R}"
    info "• Create a gradient wallpaper for every theme that has none yet"
    if [[ ${SELECTED[gtk]} == 1 ]] && ! ((DOTFILES_ONLY)); then info "• Download and install the GTK themes: ${D}${GTK_THEMES[*]}${R}"; fi
    if editor_selected && ! ((DOTFILES_ONLY)); then info "• Install VS Code theme extensions"; fi
    if [[ ${SELECTED[zsh]} == 1 ]]; then info "• Install ~/.zshrc and make zsh your login shell"; fi
    echo
    info "${D}Personal apps (Spotify, Discord, Steam, …) are not installed: pick your own.${R}"
}

# ---------------------------------------------------------------------------
# Install steps
# ---------------------------------------------------------------------------

install_repo_packages() {
    step "Installing packages"
    if is_installed pulseaudio && [[ " ${REPO_PKGS[*]} " == *" pipewire-pulse "* ]]; then
        info "${YLW}pacman will offer to replace pulseaudio with pipewire-pulse: answer y.${R}"
    fi
    sudo pacman -Syu --needed "${REPO_PKGS[@]}"
    ok "Packages installed"
}

install_aur_packages() {
    local missing helper tmp
    mapfile -t missing < <(missing_of "${AUR_PKGS[@]}")
    ((${#missing[@]})) || return 0
    step "Installing AUR packages"
    helper=$(aur_helper)
    if [[ -z $helper ]]; then
        info "Installing the AUR helper paru first…"
        sudo pacman -S --needed base-devel git
        tmp=$(mktemp -d)
        git clone --depth 1 https://aur.archlinux.org/paru-bin.git "$tmp/paru-bin"
        (cd "$tmp/paru-bin" && makepkg -si)
        rm -rf "$tmp"
        helper=paru
    fi
    if "$helper" -S --needed "${missing[@]}"; then
        ok "AUR packages installed"
    else
        warn "Some AUR packages failed to install: ${missing[*]}"
    fi
}

enable_services() {
    step "Enabling services"
    local svc other
    for svc in bluetooth power-profiles-daemon; do
        systemctl cat "$svc.service" &>/dev/null || continue
        if sudo systemctl enable --now "$svc.service" &>/dev/null; then ok "$svc enabled"; else warn "Couldn't enable $svc"; fi
    done

    # Only switch to NetworkManager if nothing else manages the network: two managers fight.
    if systemctl is-enabled NetworkManager.service &>/dev/null; then
        ok "NetworkManager already enabled"
        return 0
    fi
    for other in systemd-networkd iwd connman netctl dhcpcd wicd; do
        if systemctl is-enabled "$other.service" &>/dev/null; then
            warn "$other manages your network, so NetworkManager stays off (the network tray icon won't work)."
            return 0
        fi
    done
    # Enabled for the next boot only: starting it now could drop a manually set up connection.
    if sudo systemctl enable NetworkManager.service &>/dev/null; then
        ok "NetworkManager enabled (starts on next boot)"
    else
        warn "Couldn't enable NetworkManager"
    fi
}

# Unlocks gnome-keyring with the password typed at the TTY login. Display managers (gdm, sddm,
# lightdm) already do this in their own PAM files; greetd and ly don't, see the warning below.
setup_keyring_pam() {
    step "Setting up keyring auto-unlock"
    local pam=/etc/pam.d/login tmp
    if grep -q pam_gnome_keyring "$pam" 2>/dev/null; then
        ok "pam_gnome_keyring already in $pam"
    else
        [[ -f $pam ]] || { warn "$pam not found, keyring auto-unlock not set up."; return 0; }
        tmp=$(mktemp)
        # Each line goes after the last line of its type, so it runs after the normal login.
        awk '
            { line[NR] = $0; t = $1; sub(/^-/, "", t); if (t ~ /^(auth|session|password)$/) last[t] = NR }
            END {
                add["auth"]     = "auth       optional     pam_gnome_keyring.so"
                add["session"]  = "session    optional     pam_gnome_keyring.so auto_start"
                add["password"] = "password   optional     pam_gnome_keyring.so"
                for (t in add) if (!(t in last)) missing[t] = 1
                for (i = 1; i <= NR; i++) {
                    print line[i]
                    for (t in add) if (!(t in missing) && last[t] == i) print add[t]
                }
                for (t in missing) print add[t]
            }' "$pam" >"$tmp"
        if [[ $(grep -c pam_gnome_keyring "$tmp") -eq 3 ]] &&
            sudo cp -a "$pam" "$pam.bak" &&
            sudo install -m 644 -o root -g root "$tmp" "$pam"; then
            ok "pam_gnome_keyring added to $pam (backup: $pam.bak)"
        else
            warn "Couldn't edit $pam, keyring auto-unlock not set up."
        fi
        rm -f "$tmp"
    fi

    local dm
    for dm in greetd ly; do
        if systemctl is-enabled "$dm.service" &>/dev/null; then
            warn "$dm is your login manager: add the pam_gnome_keyring lines to /etc/pam.d/$dm too, or the keyring stays locked."
        fi
    done
    if compgen -G ~/.local/share/keyrings/'*.keyring' >/dev/null; then
        info "${D}An existing keyring is only unlocked if its password equals your login password${R}"
        info "${D}(change it in seahorse: right-click the keyring → Change Password).${R}"
    fi
}

deploy_configs() {
    step "Installing configs"
    mkdir -p "$BACKUP" ~/.config
    local d f backed_up=0
    for d in "${CONFIG_DIRS[@]}"; do
        if [[ -e ~/.config/$d || -L ~/.config/$d ]]; then
            mv ~/.config/"$d" "$BACKUP/"
            backed_up=1
        fi
        cp -a "$REPO/$d" ~/.config/"$d"
    done
    for f in "${KEEP_FILES[@]}"; do
        if [[ -f $BACKUP/$f ]]; then cp -a "$BACKUP/$f" ~/.config/"$f"; fi
    done
    find ~/.config/theme-switcher ~/.config/rofi ~/.config/waybar/custom-scripts ~/.config/quickshell \
        -type f \( -name '*.sh' -o -name '*.py' \) -exec chmod +x {} +
    chmod +x ~/.config/waybar/custom-scripts/*

    if [[ ${SELECTED[zsh]} == 1 ]]; then
        if [[ -e ~/.zshrc ]]; then cp -a ~/.zshrc "$BACKUP/.zshrc"; backed_up=1; fi
        cp "$REPO/zsh/.zshrc" ~/.zshrc
    fi

    if ((backed_up)); then ok "Old configs moved to $BACKUP"; else rmdir "$BACKUP" 2>/dev/null || true; fi
    ok "Configs installed to ~/.config"

    sed -i "s/^\([[:space:]]*kb_layout[[:space:]]*=[[:space:]]*\)\"[^\"]*\"/\1\"$KB_LAYOUT\"/" ~/.config/hypr/hyprland.lua
    ok "Keyboard layout set to $KB_LAYOUT"
}

# ensure_ini_key <file> <key> <value>: apply-theme.sh only edits existing lines, so they must exist.
ensure_ini_key() {
    local file=$1 key=$2 value=$3
    if [[ ! -f $file ]]; then printf '[Settings]\n' >"$file"; fi
    if ! grep -q '^\[Settings\]' "$file"; then printf '\n[Settings]\n' >>"$file"; fi
    if ! grep -q "^$key=" "$file"; then sed -i "/^\[Settings\]/a $key=$value" "$file"; fi
}

prepare_theming() {
    step "Preparing the theme switcher"
    local v s
    for v in 3.0 4.0; do
        mkdir -p ~/.config/gtk-$v
        ensure_ini_key ~/.config/gtk-$v/settings.ini gtk-theme-name Adwaita
        ensure_ini_key ~/.config/gtk-$v/settings.ini gtk-icon-theme-name Papirus-Dark
        ensure_ini_key ~/.config/gtk-$v/settings.ini gtk-application-prefer-dark-theme 1
    done

    # VS Code / Code - OSS: apply-theme.sh rewrites an existing "workbench.colorTheme" line.
    if editor_selected; then
        s=$(editor_settings)
        mkdir -p "$(dirname "$s")"
        if [[ ! -s $s ]]; then
            printf '{\n    "workbench.colorTheme": "Catppuccin Frappé"\n}\n' >"$s"
        elif ! grep -q '"workbench.colorTheme"' "$s"; then
            sed -i '0,/{/s//{\n    "workbench.colorTheme": "Catppuccin Frappé",/' "$s"
        fi
    fi

    xdg-user-dirs-update 2>/dev/null || true
    info "Wallpapers:"
    bash "$REPO/setup/make-wallpapers.sh" | sed 's/^/  /'

    # Starting theme: the saved one on a re-install, else the default theme's first wallpaper.
    local state=~/.config/theme-switcher/current-theme wall=""
    if [[ -s $state && -f $(cat "$state") ]]; then
        wall=$(cat "$state")
    else
        wall=$(find ~/Pictures/Wallpaper/$DEFAULT_THEME -maxdepth 1 -type f \
            \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) -print -quit 2>/dev/null || true)
        if [[ -n $wall ]]; then printf '%s\n' "$wall" >"$state"; fi
    fi
    local theme=$DEFAULT_THEME
    if [[ -n $wall ]]; then
        theme="$(basename "$(dirname "$(dirname "$wall")")")/$(basename "$(dirname "$wall")")"
    fi
    local bundle=~/.config/theme-switcher/themes/$theme
    if [[ ! -d $bundle ]]; then theme=$DEFAULT_THEME bundle=~/.config/theme-switcher/themes/$DEFAULT_THEME; fi

    # Hyprland, waybar, rofi and kitty read files that apply-theme.sh creates. That needs a
    # running Hyprland, so link the starting theme now; the first login applies the rest.
    ln -sfn "$bundle/waybar.css" ~/.config/waybar/current.css
    ln -sfn "$bundle/rofi-colors.rasi" ~/.config/rofi/colors.rasi
    ln -sfn "$bundle/kitty.conf" ~/.config/kitty/current-theme.conf
    ln -sfn "$bundle/hypr-colors.lua" ~/.config/hypr/colors.lua
    cat >~/.config/hypr/hyprlock-theme.conf <<EOF
# Placeholder until the first login; apply-theme.sh regenerates this file.
\$wallpaper = $wall
\$base      = rgb(303446)
\$text      = rgb(c6d0f5)
\$accent    = rgb(8caaee)
\$accent2   = rgb(ca9ee6)
\$check     = rgb(e5c890)
\$fail      = rgb(e78284)
EOF
    ok "Starting theme: $theme"
}

install_gtk_themes() {
    step "Installing GTK themes"
    local theme tmp
    tmp=$(mktemp -d)
    for theme in "${GTK_THEMES[@]}"; do
        if [[ -d ~/.themes/$theme-Dark && -d ~/.themes/$theme-Light ]]; then
            ok "$theme already installed"
            continue
        fi
        info "Downloading $theme…"
        if git clone --quiet --depth 1 "https://github.com/Fausto-Korpsvart/$theme-GTK-Theme.git" "$tmp/$theme" &&
            (cd "$tmp/$theme/themes" && BATCH_MODE=true ./install.sh </dev/null >/dev/null 2>&1) &&
            [[ -d ~/.themes/$theme-Dark ]]; then
            ok "$theme installed"
        else
            warn "GTK theme $theme failed to install (the rest of that color theme still works)."
        fi
    done
    rm -rf "$tmp"
    if python3 ~/.config/theme-switcher/make-gtk-variant.py >/dev/null 2>&1; then
        ok "Catppuccin Frappé and OneDark variants built"
    else
        warn "Couldn't build the Catppuccin Frappé / OneDark GTK variants (those keep the default GTK theme)."
    fi
}

install_vscode_extensions() {
    step "Installing VS Code theme extensions"
    local ext cli
    cli=$(editor_cli)
    for ext in "${VSCODE_EXTENSIONS[@]}"; do
        if "$cli" --install-extension "$ext" --force >/dev/null 2>&1; then ok "$ext"; else warn "Couldn't install VS Code extension $ext"; fi
    done
}

set_login_shell() {
    step "Making zsh your login shell"
    if chsh -s "$(command -v zsh)"; then
        ok "zsh is your login shell from the next login"
    else
        warn "Couldn't change the login shell (try: chsh -s /bin/zsh)"
    fi
}

apply_now() {
    step "Applying to the running Hyprland session"
    if ~/.config/theme-switcher/apply-theme.sh --restore >/dev/null 2>&1; then
        ok "Theme applied"
    else
        warn "Couldn't apply the theme now, it applies on the next login."
    fi
    hyprctl reload >/dev/null 2>&1 || true
}

finish() {
    header "Done"
    if ((${#WARNINGS[@]})); then
        printf '  %sThings to look at:%s\n' "$YLW" "$R"
        local w
        for w in "${WARNINGS[@]}"; do printf '   - %s\n' "$w"; done
        echo
    fi
    if [[ -d $BACKUP ]]; then
        info "Your old configs are in ${B}$BACKUP${R}. To go back, move its folders back into ~/.config."
    fi
    cat <<EOF

  ${B}Next${R}
   1. Log out and start Hyprland: pick "Hyprland" in your login manager,
      or type ${B}Hyprland${R} after logging in on a TTY.
   2. Press ${B}SUPER+T${R} and pick a wallpaper: the whole desktop takes on its colors.
      Your own wallpapers go in ~/Pictures/Wallpaper/<Theme>/<Dark|Light>/.
   3. More than one screen? Arrange them with ${B}nwg-displays${R}.

  ${B}Essential shortcuts${R}
   SUPER+Enter  terminal     SUPER+Space  apps       SUPER+E  files     SUPER+Q  close window
   SUPER+T      themes       SUPER+I      sidebar    SUPER+L  lock      SUPER+M  log out

  The sidebar's AI tab uses the Claude Code CLI (https://claude.ai/code) or local Ollama models.
EOF
}

# ---------------------------------------------------------------------------

main() {
    DOTFILES_ONLY=0
    local arg
    for arg in "$@"; do
        case $arg in
            -y|--yes) ASSUME_YES=1 ;;
            --dotfiles-only) DOTFILES_ONLY=1 ;;
            -h|--help) sed -n '3,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
            *) die "Unknown option: $arg (see --help)" ;;
        esac
    done

    preflight
    BACKUP=~/.config-backup-$(date +%Y%m%d-%H%M%S)

    cat <<EOF

  ${B}${MAG}Hyprland dotfiles${R}
  ${D}Hyprland · Quickshell · Waybar · one theme switcher that recolors everything${R}

  You'll see the full plan before anything changes.
EOF

    if ! ((DOTFILES_ONLY)); then show_required; fi
    choose_options
    choose_keyboard
    if ! ((DOTFILES_ONLY)); then collect_packages; fi
    show_plan
    echo
    if ! ask_yn "Go ahead?" y; then info "Nothing changed."; exit 0; fi

    local do_aur=0 do_gtk=0 do_vscode=0 do_zsh=0 do_apply=0 do_keyring=0
    if ! ((DOTFILES_ONLY)); then
        if (($(missing_of "${AUR_PKGS[@]}" | wc -l))); then do_aur=1; fi
        if [[ ${SELECTED[gtk]} == 1 ]]; then do_gtk=1; fi
        if editor_selected; then do_vscode=1; fi
        if [[ ${SELECTED[keyring]} == 1 ]]; then do_keyring=1; fi
    fi
    if [[ ${SELECTED[zsh]} == 1 && $(login_shell) != zsh ]]; then do_zsh=1; fi
    if [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then do_apply=1; fi
    STEPS=$((2 + do_aur + do_gtk + do_vscode + do_zsh + do_apply + do_keyring))
    if ! ((DOTFILES_ONLY)); then STEPS=$((STEPS + 2)); fi

    if ! ((DOTFILES_ONLY)); then
        install_repo_packages
        install_aur_packages
        enable_services
        if ((do_keyring)); then setup_keyring_pam; fi
    fi
    deploy_configs
    prepare_theming
    if ((do_gtk)); then install_gtk_themes; fi
    if ((do_vscode)); then
        if [[ -n $(editor_cli) ]]; then install_vscode_extensions; else warn "VS Code isn't installed, skipped its theme extensions."; fi
    fi
    if ((do_zsh)); then
        if command -v zsh >/dev/null; then set_login_shell; else warn "zsh isn't installed, login shell unchanged."; fi
    fi
    if ((do_apply)); then apply_now; fi
    finish
}

main "$@"
