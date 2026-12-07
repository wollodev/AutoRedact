#!/bin/bash
# Compares the detection methods on the sample corpus and writes the result to docs/benchmark.md.
# Apple's language model is only measured on a Mac where Apple Intelligence is switched on.
set -euo pipefail
cd "$(dirname "$0")/.."

if ! OUTPUT="$(swift test --filter BenchmarkTests 2>&1)"; then
    echo "$OUTPUT" | tail -30
    exit 1
fi
TABLE="$(echo "$OUTPUT" | sed -n '/^BENCHMARK-START$/,/^BENCHMARK-END$/p' | sed '1d;$d')"

cat > docs/benchmark.md <<EOF
# Benchmark: detection methods

AutoRedact always applies its rules. On top of them it can use its own small model or the on-device
language model of Apple Intelligence, which add what the rules miss: names in running text, numbers
with unusual labels, addresses in unusual forms. These tables compare the methods. Create them again
with \`scripts/benchmark.sh\`.

$TABLE

- **Rules only**: fixed formats, labels, titles, greetings and address blocks.
- **System name tagger**: the small name tagger of macOS and iOS; a last resort when no model can be loaded.
- **Own model**: AutoRedact's own model in \`Sources/AutoRedactCore/Resources\`, trained with \`Training/\`.
- **Apple language model**: the on-device language model of Apple Intelligence. It is asked two things
  per page: for names on the lines that could hold one, and for a second look at lines with a number
  that no rule explains.

How to read it:

- *Found* is the share of the sensitive text that was redacted, in total and per kind of information.
  *Needed* is the share of the redacted text that was sensitive or harmless to redact. Both count
  letters and digits.
- Whatever a model proposes, amounts, quantities and dates are never redacted on its word.
- The documents are invented and were written by the same people who wrote the rules and the training
  templates. Real documents are messier, and text recognition adds mistakes of its own, so expect lower
  numbers in practice. Use the tables to compare the methods, not as a promise.
- The rules and the training data were improved with every group of documents except the final check.
EOF
echo "$TABLE"
echo
echo "Written to docs/benchmark.md"
