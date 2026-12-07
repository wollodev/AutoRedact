#!/bin/bash
# Compares the ways of finding names on the sample corpus and writes the result to docs/benchmark.md.
# Apple's language model is only measured on a Mac where Apple Intelligence is switched on.
set -euo pipefail
cd "$(dirname "$0")/.."

if ! OUTPUT="$(swift test --filter BenchmarkTests 2>&1)"; then
    echo "$OUTPUT" | tail -30
    exit 1
fi
TABLE="$(echo "$OUTPUT" | sed -n '/^BENCHMARK-START$/,/^BENCHMARK-END$/p' | sed '1d;$d')"

cat > docs/benchmark.md <<EOF
# Benchmark: finding names

AutoRedact finds addresses, bank details, contact details and numbers with rules. Names are harder,
because a name can stand anywhere. This table compares the ways AutoRedact can find them. Create it
again with \`scripts/benchmark.sh\`.

$TABLE

- **Rules only**: titles, greetings, labels and address blocks.
- **System name tagger**: the small name tagger of macOS and iOS; a last resort when no model can be loaded.
- **Own model**: AutoRedact's own model in \`Sources/AutoRedactCore/Resources\`, trained with \`Training/\`.
- **Apple language model**: the on-device language model of Apple Intelligence.

How to read it:

- *Found* is the share of the sensitive text that was redacted. *Needed* is the share of the redacted
  text that was sensitive or harmless to redact. Both count characters.
- The documents are invented and were written by the same people who wrote the rules and the training
  templates. Real documents are messier, and text recognition adds mistakes of its own, so expect lower
  numbers in practice. Use the table to compare the methods, not as a promise.
- The rules and the training data were improved with every group of documents except the final check.
EOF
echo "$TABLE"
echo
echo "Written to docs/benchmark.md"
