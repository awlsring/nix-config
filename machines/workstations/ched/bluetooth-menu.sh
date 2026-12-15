# Select by row index so a device name never becomes a command or address.
controller=$(bluetoothctl show 2>/dev/null || true)
rows=()
actions=()
addresses=()
add_row() {
  rows+=("$1")
  actions+=("$2")
  addresses+=("${3:-}")
}

if [[ "$controller" == *"Powered: yes"* ]]; then
  connected=$(bluetoothctl devices Connected)
  while read -r kind address label; do
    [[ "$kind" == Device && "$address" =~ ^([[:xdigit:]]{2}:){5}[[:xdigit:]]{2}$ ]] || continue
    label=${label//[[:cntrl:]]/ }
    if [[ "$connected" == *"Device $address "* ]]; then
      add_row "✓  $label  ·  Disconnect" disconnect "$address"
    else
      add_row "   $label  ·  Connect" connect "$address"
    fi
  done < <(bluetoothctl devices Paired)
  add_row "Pair or manage devices…" manage
  add_row "Turn Bluetooth off" off
elif [[ "$controller" == *"Powered: no"* ]]; then
  add_row "Turn Bluetooth on" on
  add_row "Turn on and pair a device…" pair
else
  add_row "Open Bluetooth settings…" manage
fi

choice=$(printf '%s\n' "${rows[@]}" | pick) || exit 0
[[ "$choice" =~ ^[0-9]+$ && "$choice" -lt ${#rows[@]} ]] || exit 0
action=${actions[choice]}
case "$action" in
  manage) exec overskride ;;
  pair|on|off)
    power=$action
    if [[ "$action" == pair ]]; then power=on; fi
    if ! timeout 10 bluetoothctl power "$power"; then
      notify-send Bluetooth "Could not turn Bluetooth $power. Check the adapter in settings."
      exit 1
    fi
    if [[ "$action" == pair ]]; then exec overskride; fi
    ;;
  connect|disconnect)
    if ! timeout 25 bluetoothctl "$action" "${addresses[choice]}"; then
      notify-send Bluetooth "Could not $action. Check the device in Bluetooth settings."
      exit 1
    fi
    ;;
esac
