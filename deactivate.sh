#!/usr/bin/env bash
# Remove sound hooks from ~/.claude/settings.json using the active manifest

set -euo pipefail
source "$(dirname "$0")/lib/common.sh"

# --- Main ---
check_deps jq
ensure_settings

current_pack=$(get_active_pack)
if [[ -z "$current_pack" ]]; then
    info "No sound pack is currently active."
    exit 0
fi

display_name=$(jq -r '.displayName // .pack' "$ACTIVE_MANIFEST")

echo ""
echo -e "${BOLD}Deactivating: ${CYAN}${display_name}${NC}"
echo -e "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

# Read managed events from manifest
settings=$(cat "$CLAUDE_SETTINGS")
while IFS= read -r event; do
    settings=$(echo "$settings" | jq "del(.hooks.\"${event}\")")
    echo -e "  ${RED}-${NC} ${event}"
done < <(jq -r '.events[]' "$ACTIVE_MANIFEST")

# Clean up empty hooks object
settings=$(echo "$settings" | jq 'if .hooks == {} then del(.hooks) else . end')

# Write updated settings
echo "$settings" | jq '.' > "$CLAUDE_SETTINGS"

# Remove manifest
rm -f "$ACTIVE_MANIFEST"

echo ""
success "Sound pack deactivated!"
echo -e "  Settings updated: ${CYAN}${CLAUDE_SETTINGS}${NC}"
echo -e "  Non-sound hooks preserved."
