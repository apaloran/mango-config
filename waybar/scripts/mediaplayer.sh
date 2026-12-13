#!/usr/bin/env bash
# Waybar media module: shows the active player, hides when none exist.
# Empty "text" makes waybar hide the module.
#
# Browsers (Helium/Chromium) keep a stale MPRIS player after a tab closes,
# so for them we only show it while its playback position is advancing.

ICON_PLAYING=$'\U000F040A'   # 󰐊
ICON_PAUSED=$'\U000F03E4'    # 󰏤
STATE="${XDG_RUNTIME_DIR:-/tmp}/waybar-media.pos"
touch "$STATE"

is_browser() {
    case "$1" in *.instance*|chromium*|chrome*|helium*|brave*) return 0 ;; esac
    return 1
}

# True if the player's position moved since the last poll (or can't be told).
advancing() {
    local p=$1 pos prev
    pos=$(playerctl -p "$p" position 2>/dev/null)
    [[ "$pos" =~ ^[0-9]+(\.[0-9]+)?$ ]] || return 0
    prev=$(grep -m1 -F "$p " "$STATE" | cut -d' ' -f2)
    grep -vF "$p " "$STATE" > "$STATE.tmp"; echo "$p $pos" >> "$STATE.tmp"; mv "$STATE.tmp" "$STATE"
    [ -z "$prev" ] && return 0
    awk -v a="$pos" -v b="$prev" 'BEGIN{d=a-b; if(d<0)d=-d; exit !(d>0.5)}'
}

pick=""; fallback=""
while read -r p; do
    [ -z "$p" ] && continue
    [ "$p" = "playerctld" ] && continue
    s=$(playerctl -p "$p" status 2>/dev/null)
    if is_browser "$p"; then
        # Browsers: only count as live while actually playing and moving
        if [ "$s" = "Playing" ] && advancing "$p"; then pick=$p; break; fi
        continue
    fi
    if [ "$s" = "Playing" ]; then pick=$p; break; fi
    if [ "$s" = "Paused" ] && [ -z "$fallback" ]; then fallback=$p; fi
done < <(playerctl -l 2>/dev/null)
[ -z "$pick" ] && pick=$fallback

if [ -z "$pick" ]; then
    echo '{"text":""}'
    exit 0
fi

status=$(playerctl -p "$pick" status 2>/dev/null)
title=$(playerctl -p "$pick" metadata title 2>/dev/null)
artist=$(playerctl -p "$pick" metadata artist 2>/dev/null)

if [ -z "$title" ]; then
    echo '{"text":""}'
    exit 0
fi

text="$title"
[ -n "$artist" ] && text="$artist - $title"

esc() { local s=$1; s=${s//\\/\\\\}; s=${s//\"/\\\"}; echo -n "$s"; }

if [ "$status" = "Playing" ]; then icon=$ICON_PLAYING; class=playing
else icon=$ICON_PAUSED; class=paused; fi

printf '{"text":"%s %s","class":"%s","tooltip":"%s"}\n' \
    "$icon" "$(esc "$text")" "$class" "$(esc "$pick")"
