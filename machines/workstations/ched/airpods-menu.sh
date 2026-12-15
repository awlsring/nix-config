status=$(timeout 3 airpods-cli status --json 2>/dev/null) || status='{}'
if ! jq -e '.Connected == true' <<< "$status" >/dev/null; then
  echo '{"text":""}'
  exit 0
fi

if [[ "$1" == status ]]; then
  jq -c '
    def level($n; $charging):
      if ($n | type) != "number" or $n < 0 or $n > 100 then "—"
      else "\($n)%" + (if $charging then " ⚡" else "" end) end;
    def mode: {noise:"Noise cancellation", transparency:"Transparency",
               adaptive:"Adaptive", off:"Off"}[.AncMode // ""] // "Connected";
    {text:"󱡏",
     class: (if any(.BatteryLeft,.BatteryRight,.BatteryCase; type == "number" and . >= 0 and . <= 15)
             then "low" else "connected" end),
     tooltip: ("AirPods · " + mode +
       "\nLeft     " + level(.BatteryLeft; .ChargingLeft) +
       "\nRight  " + level(.BatteryRight; .ChargingRight) +
       "\nCase   " + level(.BatteryCase; .ChargingCase) +
       "\n\nClick for listening modes · Right-click for settings")}' <<< "$status"
  exit 0
fi

current=$(jq -r '.AncMode // ""' <<< "$status")
modes=(noise transparency adaptive off)
labels=("Noise cancellation" "Transparency" "Adaptive" "Off")
for i in "${!modes[@]}"; do
  if [[ "${modes[i]}" == "$current" ]]; then labels[i]="✓  ${labels[i]}"; fi
done
choice=$(printf '%s\n' "${labels[@]}" | pick) || exit 0
[[ "$choice" =~ ^[0-3]$ ]] || exit 0
[[ "${modes[choice]}" != "$current" ]] || exit 0
timeout 6 airpods-cli anc "${modes[choice]}" ||
  notify-send "AirPods" "Could not change listening mode. Check your connection."
