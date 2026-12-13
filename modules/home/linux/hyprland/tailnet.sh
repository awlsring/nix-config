set -eo pipefail
if [[ "$1" == status ]]; then
  # Read saved nicknames as the desktop user, without prompting for privileges.
  {
    tailscale status --json --peers=false 2>/dev/null || true
    tailscale switch --list --json 2>/dev/null || true
  } | jq -cs '
    (.[1] // []) as $profiles |
    (.[0] | objects // {}) | (.BackendState // "Unavailable") as $state |
    (.CurrentTailnet.Name // "Tailscale") as $name |
    (first($profiles[] | select(.selected) |
      .nickname | select(. != null and . != "")) // $name) as $label |
    {text: (if $state != "Running" then "Offline"
            elif ($label | length) > 18 then $label[:17] + "…"
            else $label end),
     class: (if $state == "Running" then "connected" else "offline" end),
     tooltip: ("Tailscale · " + $state + "\n" + $name + "\nClick to switch tailnets")}'
  exit 0
fi

# Only profile operations need elevated access. Never prompt from the bar.
profiles=$(sudo -n "$(command -v tailscale)" switch --list --json) || {
  notify-send Tailscale "Could not list accounts. Check Tailscale and sudo access."
  exit 1
}
if ! jq -e 'length > 0' <<< "$profiles" >/dev/null; then
  notify-send Tailscale "No saved accounts. Run sudo tailscale login in a terminal."
  exit 0
fi
rows=$(jq -r '.[] |
  (if .selected then "✓  " else "   " end) +
  (if (.nickname // "") != "" then .nickname else .account end) +
  "   ·   " + .tailnet | gsub("[[:cntrl:]]"; " ")' <<< "$profiles")
choice=$(fuzzel --dmenu --index --anchor=top-right \
  --x-margin=12 --y-margin=6 --width=38 --lines=8 --minimal-lines \
  --line-height=32 \
  --horizontal-pad=14 --vertical-pad=10 --inner-pad=6 --prompt="Tailscale  " \
  --background-color=181825ff --text-color=cdd6f4ff --input-color=cdd6f4ff \
  --prompt-color=89b4faff --selection-color=313244ff --selection-text-color=cdd6f4ff \
  --border-color=45475aff --border-radius=10 <<< "$rows") || exit 0
[[ "$choice" =~ ^[0-9]+$ ]] || exit 0
id=$(jq -r --argjson i "$choice" '.[$i] | select(.selected != true) | .id // empty' <<< "$profiles")
[[ -n "$id" ]] || exit 0
sudo -n "$(command -v tailscale)" switch -- "$id" ||
  notify-send Tailscale "Switch failed. Check your login with tailscale status."
