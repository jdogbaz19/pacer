#!/bin/zsh
# Turns the Pacer addresses in a problem report into function names and line numbers.
#   scripts/symbolicate.sh <report.txt> [dSYM or app]
# Reads "Version: 1.0.1 (16)" and "Pacer image: <UUID> at 0x..." from the report, finds the dSYM that
# scripts/release.sh saved in ../../Builds/<version>/dSYMs/<build>/, checks its UUID, then runs atos on every
# backtrace line that's in Pacer. Prints the report with names filled in.
set -e
REPORT=${1:?usage: scripts/symbolicate.sh <report.txt> [dSYM or app]}
REPORT=${REPORT:A}
GIVEN=${2:+${2:A}}
cd "$(dirname "$0")/.."
VERSION_LINE=$(grep -m1 '^Version: ' "$REPORT" | sed 's/^Version: //')
VERSION=${VERSION_LINE%% *}
BUILD=$(echo "$VERSION_LINE" | sed -nE 's/.*\(([0-9]+)\).*/\1/p')
IMAGE_LINE=$(grep -m1 '^Pacer image: ' "$REPORT" || true)
UUID=$(echo "$IMAGE_LINE" | awk '{print $3}')
LOAD=$(echo "$IMAGE_LINE" | awk '{print $5}')
[ -n "$LOAD" ] || { echo "No 'Pacer image:' line (not a crash, or a macOS diagnostic). Showing the report as is."; cat "$REPORT"; exit 0; }

SYMBOLS=${GIVEN:-../../Builds/$VERSION/dSYMs/$BUILD/Pacer.app.dSYM}
[ -e "$SYMBOLS" ] || { echo "No dSYM at $SYMBOLS. Pass one (or the matching Pacer.app) as the second argument."; exit 1; }
if ! dwarfdump --uuid "$SYMBOLS" | grep -qi "$UUID"; then
  echo "Warning: $SYMBOLS doesn't match UUID $UUID, names may be wrong." >&2
fi
ARCH=$(grep -m1 '^Mac: ' "$REPORT" | sed -nE 's/.*\((arm64|x86_64)\).*/\1/p' || true)
ARCH=${ARCH:-arm64}

# The crashing instruction itself.
CRASHED=$(grep -m1 '^Crashed at: ' "$REPORT" | awk '{print $3}')
if [ -n "$CRASHED" ]; then
  echo "Crashed at $CRASHED → $(atos -arch "$ARCH" -o "$SYMBOLS" -l "$LOAD" "$CRASHED" 2>/dev/null) (if it's in Pacer)"
  echo
fi

# backtrace lines look like: "3   Pacer   0x0000000102f1c2a8 $s5Pacer... + 120"
while IFS= read -r line; do
  if [[ "$line" =~ '^[0-9]+ +Pacer +(0x[0-9a-f]+)' ]]; then
    addr=${match[1]}
    name=$(atos -arch "$ARCH" -o "$SYMBOLS" -l "$LOAD" "$addr" 2>/dev/null) || true
    echo "$line"
    echo "      → $name"
  else
    echo "$line"
  fi
done < "$REPORT"
