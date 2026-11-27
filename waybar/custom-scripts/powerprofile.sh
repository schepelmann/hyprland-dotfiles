#!/usr/bin/env bash
# Rofi menu to switch the power profile (power-profiles-daemon), bound to a
# right-click on waybar's cpu module. See waybar/config -> "cpu".

dir="$HOME/.config/rofi"
theme='powerprofile'

if ! command -v powerprofilesctl >/dev/null; then
	notify-send -u critical "Power profile" "powerprofilesctl not found"
	exit 1
fi

# Available profiles, in the order power-profiles-daemon reports them.
mapfile -t profiles < <(powerprofilesctl list | grep -oP '^\s*\*?\s*\K[a-z-]+(?=:)')
if [[ ${#profiles[@]} -eq 0 ]]; then
	notify-send -u critical "Power profile" "power-profiles-daemon is not running"
	exit 1
fi

active="$(powerprofilesctl get)"

icon_for() {
	case "$1" in
		performance) echo '󰓅' ;;
		balanced)    echo '󰾅' ;;
		power-saver) echo '󰌪' ;;
		*)           echo '󰋙' ;;
	esac
}

label_for() {
	# power-saver -> Power Saver
	echo "$1" | tr '-' ' ' | sed -e 's/\b\(.\)/\u\1/g'
}

entries=()
selected=0
for i in "${!profiles[@]}"; do
	p="${profiles[$i]}"
	if [[ "$p" == "$active" ]]; then
		entries+=("$(icon_for "$p")  $(label_for "$p")  ")
		selected=$i
	else
		entries+=("$(icon_for "$p")  $(label_for "$p")")
	fi
done

chosen=$(printf '%s\n' "${entries[@]}" | rofi -dmenu \
	-format i \
	-selected-row "$selected" \
	-p "Power profile" \
	-theme "${dir}/${theme}.rasi")

[[ -z "$chosen" ]] && exit 0

profile="${profiles[$chosen]}"
if powerprofilesctl set "$profile" 2>/tmp/powerprofile-err; then
	notify-send -i battery "Power profile" "$(label_for "$profile")"
else
	notify-send -u critical "Power profile" "$(cat /tmp/powerprofile-err)"
fi
