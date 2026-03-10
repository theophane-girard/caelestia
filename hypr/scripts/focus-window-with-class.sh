#!/bin/sh

command -v jq >/dev/null 2>&1 || { echo "jq est requis."; exit 1; }
[ -z "$1" ] && { echo "Usage: $0 <class_name> [app_id]"; exit 1; }

# Mode --title : matcher sur le titre au lieu de la class
MATCH_FIELD="class"
if [ "$1" = "--title" ]; then
    MATCH_FIELD="title"
    shift
fi

CLASS_NAME="$1"
shift
APP_CMD="$@"

clients_json=$(hyprctl clients -j)

# Vérifier si un processus existe déjà
has_process=$(echo "$clients_json" | jq --arg val "$CLASS_NAME" --arg field "$MATCH_FIELD" '[.[] | select(.[$field] == $val)] | length')

if [ "$has_process" -eq 0 ] && [ -n "$APP_CMD" ]; then
    app2unit -- $APP_CMD
    exit 0
fi

active_json=$(hyprctl activewindow -j)
active_address=$(echo "$active_json" | jq -r '.address')
active_match=$(echo "$active_json" | jq -r --arg field "$MATCH_FIELD" '.[$field]')

target_address=$(echo "$clients_json" | jq -r \
    --arg val "$CLASS_NAME" \
    --arg field "$MATCH_FIELD" \
    --arg active "$active_address" \
    --arg active_match "$active_match" '
    [.[] | select(.[$field] == $val)] |
    if length == 0 then empty
    elif $active_match == $val then
        # Fenêtre active de la bonne cible : cycler
        sort_by(.address) |
        (to_entries | map(select(.value.address == $active)) | .[0].key // -1) as $idx |
        if $idx == -1 then .[0].address
        else .[(($idx + 1) % length)].address
        end
    else
        # Fenêtre active d une autre cible : prendre celle avec le focusHistoryID le plus élevé
        sort_by(.focusHistoryID) | first | .address
    end
')

[ -n "$target_address" ] && hyprctl dispatch focuswindow address:"$target_address"
