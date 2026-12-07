# Benchmark: detection methods

AutoRedact always applies its rules. On top of them it can use its own small model or the on-device
language model of Apple Intelligence, which add what the rules miss: names in running text, numbers
with unusual labels, addresses in unusual forms. These tables compare the methods. Create them again
with `scripts/benchmark.sh`.

All 62 documents:

| Method | Found | Needed | Names | Addresses | Bank | Contact | Numbers | Time per page |
|---|---|---|---|---|---|---|---|---|
| Rules only |  72.0 % |  99.7 % |  43.2 % |  96.9 % | 100.0 % | 100.0 % |  94.3 % | 0.01 s |
| Rules + system name tagger |  80.0 % |  99.4 % |  60.3 % |  96.9 % | 100.0 % | 100.0 % |  94.3 % | 0.01 s |
| Rules + own model |  94.1 % |  98.2 % |  88.4 % |  98.6 % | 100.0 % | 100.0 % |  98.6 % | 0.01 s |
| Rules + Apple language model |  96.3 % |  99.5 % |  93.7 % |  96.9 % | 100.0 % | 100.0 % | 100.0 % | 1.50 s |

Only the final check, a set of documents written after the rules and models were finished:

| Method | Found | Needed | Names | Addresses | Bank | Contact | Numbers |
|---|---|---|---|---|---|---|---|
| Rules only |  61.2 % |  98.6 % |  42.4 % | 100.0 % | 100.0 % | 100.0 % |  50.0 % |
| Rules + system name tagger |  70.9 % |  97.1 % |  57.6 % | 100.0 % | 100.0 % | 100.0 % |  50.0 % |
| Rules + own model |  93.1 % |  95.2 % |  89.3 % | 100.0 % | 100.0 % | 100.0 % | 100.0 % |
| Rules + Apple language model |  94.8 % |  99.0 % |  91.8 % | 100.0 % | 100.0 % | 100.0 % | 100.0 % |

- **Rules only**: fixed formats, labels, titles, greetings and address blocks.
- **System name tagger**: the small name tagger of macOS and iOS; a last resort when no model can be loaded.
- **Own model**: AutoRedact's own model in `Sources/AutoRedactCore/Resources`, trained with `Training/`.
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
