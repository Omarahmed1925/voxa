#!/usr/bin/env bash
# Spec 009 AC12a: the mobile app never holds the Gemini key or calls Gemini directly.
# Fails when mobile/ contains GEMINI_API_KEY, a Google API key shape or the Gemini host.
# Usage: check-mobile-secrets.sh [dir] (default: mobile). This script lives outside mobile/.
# Skipped, and nothing else:
# - <dir>/test/dev/no_ai_provider_test.dart, by its full path: the in-app twin of this gate holds the
#   same patterns. Any other file with that name is still checked.
# - pubspec.lock (the spec allows lockfiles; it lists package hosts only) and the untracked build
#   output folders (build, .dart_tool, .gradle, Pods), which are never committed.
# Generated *.g.dart files are checked like any source: they must not match either.
set -euo pipefail
dir="${1:-mobile}"
dir="${dir%/}"
pattern='GEMINI_API_KEY|AIza[0-9A-Za-z_-]{20,}|generativelanguage'
allowed="$dir/test/dev/no_ai_provider_test.dart"
hits=$(grep -rnIE "$pattern" "$dir" \
    --exclude=pubspec.lock \
    --exclude-dir=build --exclude-dir=.dart_tool --exclude-dir=.gradle --exclude-dir=Pods \
  | grep -v -F "$allowed:" || true)
if [ -n "$hits" ]; then
  echo "::error::Gemini key or host found under $dir/ (the key lives only on the backend):"
  echo "$hits"
  exit 1
fi
echo "OK: no Gemini key or host under $dir/"
