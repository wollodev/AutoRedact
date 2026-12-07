# Benchmark: finding names

AutoRedact finds addresses, bank details, contact details and numbers with rules. Names are harder,
because a name can stand anywhere. This table compares the ways AutoRedact can find them. Create it
again with `scripts/benchmark.sh`.

| Method | Everything found | Redactions needed | Names found | Name redactions needed | Names found in running text | Names found in the final check | Time per page |
|---|---|---|---|---|---|---|---|
| Rules only |  72.3 % |  99.6 % |  43.2 % |  98.7 % |  26.9 % |  42.4 % | 0.01 s |
| Rules + system name tagger |  80.2 % |  99.4 % |  60.2 % |  98.0 % |  49.4 % |  57.6 % | 0.01 s |
| Rules + own model |  92.0 % |  98.1 % |  85.6 % |  95.1 % |  80.0 % |  88.3 % | 0.01 s |
| Rules + Apple language model |  95.5 % |  99.5 % |  93.3 % |  98.9 % |  92.6 % |  91.8 % | 1.24 s |

62 invented documents in six languages. Percentages count characters, so a half-redacted name counts as half found.
The final check is a set of documents written after the rules and models were finished; nothing was tuned on it.

- **Rules only**: titles, greetings, labels and address blocks.
- **System name tagger**: the small name tagger of macOS and iOS; a last resort when no model can be loaded.
- **Own model**: AutoRedact's own model in `Sources/AutoRedactCore/Resources`, trained with `Training/`.
- **Apple language model**: the on-device language model of Apple Intelligence.

How to read it:

- *Found* is the share of the sensitive text that was redacted. *Needed* is the share of the redacted
  text that was sensitive or harmless to redact. Both count characters.
- The documents are invented and were written by the same people who wrote the rules and the training
  templates. Real documents are messier, and text recognition adds mistakes of its own, so expect lower
  numbers in practice. Use the table to compare the methods, not as a promise.
- The rules and the training data were improved with every group of documents except the final check.
