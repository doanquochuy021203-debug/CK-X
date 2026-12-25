#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 30

conf=$(k -n exercise-30 get cm tls-config -o json | jq -er '.data["default.conf"]')
# Strip comments and collapse newlines so multi-line ssl_protocols directives are handled.
directives=$(sed 's/#.*//' <<<"$conf" | tr '\n' ' ' | grep -Eo 'ssl_protocols[[:space:]]+[^;]+;' || true)
[[ -n "$directives" ]]

tokens=$(sed 's/ssl_protocols//g; s/;//g' <<<"$directives" | tr -s '[:space:]' '\n' | sed '/^$/d')
grep -Fxq "TLSv1.2" <<<"$tokens"
grep -Fxq "TLSv1.3" <<<"$tokens"
if grep -Evxq 'TLSv1\.[23]' <<<"$tokens"; then
  exit 1
fi
