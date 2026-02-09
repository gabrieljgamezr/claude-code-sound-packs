#!/usr/bin/env bash
# Activate a sound pack by merging hooks into ~/.claude/settings.json

set -euo pipefail
source "$(dirname "$0")/lib/common.sh"

# Events that should use async: true (frequent events that shouldn't block)
ASYNC_EVENTS=("UserPromptSubmit" "Notification" "SubagentStart" "SubagentStop" "TaskCompleted")

usage() {
    echo -e "${BOLD}Usage:${NC} ./activate.sh <pack-name>"
    echo ""
    echo "Activates a sound pack by adding hooks to ~/.claude/settings.json"
    echo "Preserves all existing non-sound hooks and settings."
    echo ""
    echo "Available packs:"
    list_packs
    echo ""
    local active
    active=$(get_active_pack)
    if [[ -n "$active" ]]; then
        echo -e "Currently active: ${CYAN}${active}${NC}"
    else
        echo -e "Currently active: ${YELLOW}none${NC}"
    fi
}

is_async_event() {
    local event="$1"
    for ae in "${ASYNC_EVENTS[@]}"; do
        if [[ "$ae" == "$event" ]]; then
            return 0
        fi
    done
    return 1
}

# --- Main ---
if [[ $# -lt 1 ]]; then
    usage
    exit 1
fi

check_deps jq
if [[ -z "${PLAY_CMD:-}" ]]; then
    error "No audio player found. Install aplay (alsa-utils), paplay (pulseaudio-utils), or ffplay (ffmpeg)."
    exit 1
fi

pack_name="$1"
validate_pack "$pack_name"
ensure_settings

pack_dir="${PACKS_DIR}/${pack_name}"
pack_json="${pack_dir}/pack.json"
install_dir="${SOUNDS_INSTALL_DIR}/${pack_name}"

# Verify sounds are installed
if [[ ! -d "$install_dir" ]] || [[ -z "$(ls -A "$install_dir" 2>/dev/null)" ]]; then
    error "Sounds for '${pack_name}' are not installed."
    echo "Run: ./install.sh ${pack_name}"
    exit 1
fi

display_name=$(jq -r '.displayName' "$pack_json")

# Deactivate current pack if one is active
current_pack=$(get_active_pack)
if [[ -n "$current_pack" ]]; then
    info "Deactivating current pack: ${current_pack}"
    # Remove managed events from settings.json
    if [[ -f "$ACTIVE_MANIFEST" ]]; then
        managed_events=$(jq -r '.events[]' "$ACTIVE_MANIFEST" 2>/dev/null || true)
        if [[ -n "$managed_events" ]]; then
            local_settings=$(cat "$CLAUDE_SETTINGS")
            while IFS= read -r evt; do
                local_settings=$(echo "$local_settings" | jq "del(.hooks.\"${evt}\")")
            done <<< "$managed_events"
            echo "$local_settings" | jq '.' > "$CLAUDE_SETTINGS"
        fi
    fi
fi

echo ""
echo -e "${BOLD}Activating: ${CYAN}${display_name}${NC}"
echo -e "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

# Build hooks JSON for each event
settings=$(cat "$CLAUDE_SETTINGS")
managed_events=()

for event in "${SOUND_EVENTS[@]}"; do
    file_entry=$(jq -r ".sounds.${event}.file // empty" "$pack_json")

    if [[ -z "$file_entry" ]]; then
        continue
    fi

    wav_basename=$(basename "$file_entry")
    wav_path="${install_dir}/${wav_basename}"

    if [[ ! -f "$wav_path" ]]; then
        warn "Missing sound file for ${event}: ${wav_path}"
        continue
    fi

    # Build the hook entry
    async_flag="false"
    if is_async_event "$event"; then
        async_flag="true"
    fi

    if [[ "$async_flag" == "true" ]]; then
        hook_entry=$(jq -n \
            --arg cmd "${PLAY_CMD} ${wav_path}" \
            '[{"hooks": [{"type": "command", "command": $cmd}], "async": true}]')
    else
        hook_entry=$(jq -n \
            --arg cmd "${PLAY_CMD} ${wav_path}" \
            '[{"hooks": [{"type": "command", "command": $cmd}]}]')
    fi

    # Merge into settings - ensure .hooks exists first
    settings=$(echo "$settings" | jq --argjson hook "$hook_entry" --arg event "$event" '
        .hooks //= {} | .hooks[$event] = $hook
    ')

    managed_events+=("$event")
    label=$(jq -r ".sounds.${event}.label // \"\"" "$pack_json")
    echo -e "  ${GREEN}+${NC} ${event}: \"${label}\"$(if [[ $async_flag == "true" ]]; then echo -e " ${YELLOW}(async)${NC}"; fi)"
done

# Write updated settings
echo "$settings" | jq '.' > "$CLAUDE_SETTINGS"

# Write active manifest
mkdir -p "$(dirname "$ACTIVE_MANIFEST")"
jq -n \
    --arg pack "$pack_name" \
    --arg display "$display_name" \
    --argjson events "$(printf '%s\n' "${managed_events[@]}" | jq -R . | jq -s .)" \
    '{pack: $pack, displayName: $display, events: $events, activatedAt: (now | todate)}' \
    > "$ACTIVE_MANIFEST"

echo ""
success "Pack '${display_name}' activated!"
echo -e "  Settings updated: ${CYAN}${CLAUDE_SETTINGS}${NC}"
echo -e "  Manifest written: ${CYAN}${ACTIVE_MANIFEST}${NC}"
echo ""
echo -e "Start a new Claude Code session to hear the sounds."
echo -e "Run ${CYAN}./deactivate.sh${NC} to remove sound hooks."
