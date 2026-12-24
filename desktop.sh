#!/bin/bash
desktop_user() {
 local sid props name found=''
 command -v loginctl >/dev/null || return 0
 while read -r sid _; do
  [[ -n $sid ]] || continue
  props=$(loginctl show-session "$sid" -p Active -p Remote -p Type -p Name -p Class 2>/dev/null) || continue
  grep -qx Active=yes <<<"$props" || continue
  grep -qx Remote=no <<<"$props" || continue
  grep -Eq '^Type=(x11|wayland)$' <<<"$props" || continue
  grep -qx Class=user <<<"$props" || continue
  name=$(sed -n 's/^Name=//p' <<<"$props")
  [[ $name =~ ^[a-zA-Z_][a-zA-Z_0-9-]*$ && $name != root ]] || continue
  if [[ -n $found && $name != "$found" ]]; then return 0; fi
  found=$name
 done < <(loginctl list-sessions --no-legend --no-pager 2>/dev/null || :)
 printf '%s' "$found"
}
