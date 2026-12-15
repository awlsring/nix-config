status=$(timeout 3 airpods-cli status --json 2>/dev/null) || status='{}'
if ! jq -e '.Connected == true' <<< "$status" >/dev/null; then
  echo '{"text":""}'
  exit 0
fi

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
