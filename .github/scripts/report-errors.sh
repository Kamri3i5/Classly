#!/bin/bash
# Usage: report-errors.sh <log file> <title>
# Turns compiler errors and failed test assertions in a log into one GitHub
# error annotation, so they are visible on the run page without signing in.
log="$1"
title="$2"
[ -f "$log" ] || exit 0
lines=$(grep -E "error:|failed \(|: failed|XCTAssert|Fatal error|\*\* BUILD FAILED" "$log" \
  | grep -vE "^warning|error: emit-module command failed|error: fatalError$" \
  | sed -E 's#/Users/runner/work/[^ ]*/Classly/##g' \
  | awk '!seen[$0]++' | head -60)
[ -z "$lines" ] && lines=$(tail -40 "$log")
encoded=$(printf '%s\n' "$lines" | sed 's/%/%25/g' | awk '{printf "%s%%0A", $0}')
echo "::error title=${title}::${encoded}"
