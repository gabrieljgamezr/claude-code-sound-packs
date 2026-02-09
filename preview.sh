#!/usr/bin/env bash
# Play all sounds in a pack to preview them

set -euo pipefail
source "$(dirname "$0")/lib/common.sh"

usage() {
    echo -e "${BOLD}Usage:${NC} ./preview.sh <pack-name>"
    echo ""
    echo "Plays all sounds in a pack with event labels."
    echo ""
    echo "Available packs:"
    list_packs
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

pack_dir="${PACKS_DIR}/${pack_name}"
install_dir="${SOUNDS_INSTALL_DIR}/${pack_name}"
pack_json="${pack_dir}/pack.json"

display_name=$(jq -r '.displayName' "$pack_json")

echo ""
echo -e "${BOLD}Previewing: ${CYAN}${display_name}${NC}"
echo -e "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

# Check if sounds are installed
if [[ ! -d "$install_dir" ]] && [[ ! -d "${pack_dir}/sounds" ]]; then
    error "Sounds not installed. Run ./install.sh ${pack_name} first."
    exit 1
fi

# Determine which directory has the sounds
if [[ -d "$install_dir" ]] && [[ -n "$(ls -A "$install_dir" 2>/dev/null)" ]]; then
    sounds_base="$install_dir"
else
    sounds_base="${pack_dir}"
fi

for event in "${SOUND_EVENTS[@]}"; do
    local_file=$(jq -r ".sounds.${event}.file // empty" "$pack_json")
    label=$(jq -r ".sounds.${event}.label // empty" "$pack_json")

    if [[ -z "$local_file" ]]; then
        echo -e "  ${YELLOW}${event}${NC}: (no sound mapped)"
        continue
    fi

    # Try install dir first, then pack dir
    wav_file="${sounds_base}/$(basename "$local_file")"
    if [[ ! -f "$wav_file" ]]; then
        wav_file="${pack_dir}/${local_file}"
    fi

    if [[ -f "$wav_file" ]]; then
        echo -ne "  ${CYAN}${event}${NC}: \"${label}\" "
        $PLAY_CMD "$wav_file"
        echo -e "${GREEN}played${NC}"
    else
        echo -e "  ${YELLOW}${event}${NC}: \"${label}\" ${RED}(file missing)${NC}"
    fi
done

echo ""
success "Preview complete!"
