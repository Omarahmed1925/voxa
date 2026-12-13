#!/usr/bin/env bash
# Spec 009 AC12c: every docs/screenshots/* path the README references exists, and the folder
# holds at most 6 JPEGs under 250 KB each (AC11).
set -euo pipefail
readme="${1:-README.md}"
status=0
for path in $(grep -oE 'docs/screenshots/[A-Za-z0-9._/-]+' "$readme" | sort -u); do
  if [ ! -f "$path" ]; then
    echo "::error::$readme references a missing file: $path"
    status=1
  fi
done
count=0
for file in docs/screenshots/*; do
  [ -e "$file" ] || continue
  case "$file" in
    *.jpg) count=$((count + 1)) ;;
    *) echo "::error::not a JPEG: $file"; status=1 ;;
  esac
  size=$(wc -c < "$file")
  if [ "$size" -ge 256000 ]; then
    echo "::error::$file is $size bytes (limit 250 KB)"
    status=1
  fi
done
if [ "$count" -gt 6 ]; then
  echo "::error::docs/screenshots holds $count JPEGs (at most 6)"
  status=1
fi
[ "$status" -eq 0 ] && echo "OK: README screenshots exist ($count JPEGs, each under 250 KB)"
exit "$status"
