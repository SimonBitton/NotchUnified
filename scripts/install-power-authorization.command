#!/bin/bash
set -euo pipefail
# This optional installer is needed only when macOS has no existing authorization.
if [ "$(/usr/bin/id -u)" != 0 ]; then
  printf 'Notch demande uniquement le droit de bloquer et restaurer la veille système.\n'
  exec /usr/bin/osascript -e 'on run argv' -e 'do shell script quoted form of (item 1 of argv) & " " & quoted form of (item 2 of argv) with administrator privileges' -e 'end run' "$0" "$(/usr/bin/id -un)"
fi
notch_user="${1:?Nom utilisateur requis}"
case "$notch_user" in ''|*[!a-zA-Z0-9_.-]*) exit 64;; esac
/usr/bin/id "$notch_user" >/dev/null
notch_rule="$(/usr/bin/mktemp /private/tmp/notch-authorization.XXXXXX)"
trap '/bin/rm -f "$notch_rule"' EXIT
printf '%s ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -a disablesleep 0\n' "$notch_user" > "$notch_rule"
/usr/sbin/visudo -cf "$notch_rule"
/usr/bin/install -d -o root -g wheel -m 0755 /etc/sudoers.d
/usr/bin/install -o root -g wheel -m 0440 "$notch_rule" /etc/sudoers.d/notch-unified
