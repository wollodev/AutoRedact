# Contributing to Caviardo

Thanks for your interest in improving Caviardo.

## Getting started

1. Install Xcode 16 or later.
2. Clone the repository.
3. Run the tests with `swift test`.
4. Open `Caviardo.xcodeproj` and run the app on your Mac or in an iOS simulator.
5. To run it on an iPhone or iPad, put your Apple developer team into `Config/Local.xcconfig`, as described in `Config/Signing.xcconfig`. That file is not committed, so the project file stays free of team IDs.

## Guidelines

- **No real personal data.** Never commit or attach real documents, names, account numbers or addresses. Use made-up examples in tests, issues and pull requests.
- **Everything stays on the device.** Caviardo must not send documents or text to any server. Pull requests that add network access will not be accepted.
- **Add a test** for every new or changed detection rule in `Tests/CaviardoCoreTests`. Include a case that shows amounts and other harmless text are still kept.
- **One app for all platforms.** Put shared UI in `App/` and keep platform-specific code behind `#if os(macOS)` or `#if os(iOS)`.
- Code, comments and commit messages are written in English.

## How detection is organized

The detection code lives in `Sources/CaviardoCore/Detection` and separates what is language-specific from the logic that uses it.

| Part | Role |
|---|---|
| `Detector.swift` | The public entry point. Runs the detectors in order and turns their hits into findings and redacted text. |
| `Languages/` | One `Vocabulary` per language: labels, titles, formats and ordinary words. Pure data, no logic. |
| `Vocabulary.swift` | The `Vocabulary` type, and `Lexicon`, which merges all active vocabularies. |
| `Detectors/` | Small detectors, each with one job. They read the lexicon and add hits. |
| `Patterns.swift` | Named regular-expression building blocks, such as a house number or a person's name. |
| `TextPage.swift`, `PageHits.swift` | The page layout (neighbouring lines, table rows) and the hits collected so far. |

The detectors, in the order they run:

| Detector | Finds |
|---|---|
| `LabeledValueDetector` (bank labels) | Bank details after a label, on the same line or in the next cell of a table: "BLZ 370 400 44", "Sort code 20-45-77", "BIC COBADEFFXXX". They run first, because an account number often looks like a phone number |
| `PatternDetector` | Fixed formats from the vocabularies: IBANs, phone numbers, national IDs, street addresses |
| `LabeledValueDetector` | Other values after a label: "Kundennummer: 4711", "Tel. 0221 123456", "geb. 12.03.1980" |
| `SplitIBANDetector` | An IBAN that OCR returned in two pieces |
| `ShortPostcodeDetector` | Four-digit postcodes, only in an address context |
| `NamePhraseDetector` | Names after a title, a letter opening or a label |
| `AddressBlockNameDetector` | The name line of an address block |
| `SuggestionDetector` | What Caviardo's own model (`TrainedModel`) or the system's on-device language model (`SystemModel`) proposes, after strict checks: full names only, numbers and codes without plain words, and nothing that touches an amount, a date or a time |
| `NameTaggerDetector` | Full names known to the system's small name tagger; the last resort when no model could be asked |
| `RepeatedNameDetector` | Every further occurrence of a name that was found once |

## Improving detection

- **A label or word is missing** (for example "Teilnehmernummer" or a salutation): add it to the matching list in the language file under `Languages/`.
- **A format is missing** (a phone or ID format, a street type): add a `PatternRule` to the `rules` of the language, with a comment showing an example.
- **Something harmless is redacted**: if it is an ordinary capitalized word, add it to `stopWords`. Otherwise tighten the rule that matched.
- **A new kind of reasoning is needed**: add a detector in `Detectors/` and list it in `Detector.swift`.

Patterns are written as raw strings (`#"..."#`), so backslashes appear exactly as in any regex reference.

## Measuring detection

`Tests/CaviardoCoreTests/Corpus/` holds invented sample documents in every supported language. In them, everything sensitive is marked:

```
Herrn {name:Jonas Wiedemann}
Kundennummer: {id:300 4471 882} | Rechnungsdatum: 14.01.2026
Fragen? Rufen Sie an: {contact?:0800 555 0199}
```

- `{category:text}` must be redacted. The categories are `name`, `address`, `bank`, `contact` and `id`.
- `{category?:text}` may be redacted but need not be, such as the sender's own phone number.
- ` | ` separates the cells of one row, as in a table or a form.
- A line starting with `#` begins a new document. The file name starts with the language code.

Run the measurement with:

```bash
swift test --filter CorpusTests
```

It prints how much of the sensitive text was found and how much of the redacted text needed redacting, per language and category, followed by every miss and every needless redaction. The test fails when the totals drop below the limits in `CorpusTests.swift`.

When you write new sample documents, measure first and fix rules afterwards: the score on documents the rules have never seen is the honest one. A language model is a good tool for drafting such documents, as long as every name, number and address in them is made up.

## The model

Caviardo's own model is a small word tagger (a conditional random field of about 3 MB). It gives every piece
of a line a label: part of a name, an address, a bank detail, a contact detail, an identifying number, or nothing.
It lives in `Sources/CaviardoCore/Resources/CaviardoModel.mlmodelc` and is trained with the package in
`Training/`, which needs a Mac because it uses Create ML.

- `Training/Data/names.txt` holds first names and surnames per language.
- `Training/Data/templates.txt` holds lines as they appear in documents. `<...>` marks a name, `<a:...>` an address,
  `<b:...>` a bank detail, `<c:...>` a contact detail and `<i:...>` an identifying number. Placeholders such as
  `{first}`, `{street}`, `{iban}`, `{blz}`, `{phone}`, `{id}`, `{amount}` or `{date}` are filled with generated values.
  Lines without marks teach the model what is not personal: amounts, dates, quantities, headings, company names.
  Word lists for towns, streets, companies, months and labels are at the end of the file.
- A date is never marked in a template, not even a date of birth: the rule for birth labels finds that one. `{date}`,
  `{month}`, `{years}` and `{time}` produce dates in every form a document uses ("14.01.2026", "14 January 2026",
  "01/2026", "2025/26", "09:41"), so the model learns to leave all of them alone.
- Four lines in nine have a person's name in them, however many templates there are for other things. New
  templates for dates or numbers therefore do not leave the model with fewer names to learn from.
- Every fourth name is an invented word, so the model learns from the position and shape of a name and not only
  from the list. One name in seven is kept out of training to measure how well it finds names it has never seen.

To train and install a new model:

```bash
cd Training && swift run -c release train-model crf 20000
```

```bash
rm -rf Sources/CaviardoCore/Resources/CaviardoModel.mlmodelc && cp -R Training/Output/CaviardoModel.mlmodelc Sources/CaviardoCore/Resources/
```

Then compare it with the other methods:

```bash
scripts/benchmark.sh
```

To try a model without installing it, set `CAVIARDO_MODEL` to the path of its `.mlmodelc` and it appears in the
benchmark as "candidate model". Set `CAVIARDO_BENCHMARK_DETAILS` to a folder to get every miss and needless
redaction per method as a text file, and `CAVIARDO_SKIP_SYSTEM_MODEL` to leave out Apple's model, which is slow.

Four things to keep in mind:

- A model only proposes. `SuggestionDetector` decides, and it never redacts an amount, a quantity, a date or a
  time on a model's word. Keep it that way: the point of Caviardo is that costs and dates stay readable.
  `TrainedModelTests.testDatesStayInEveryFormAndPlace` checks it with several thousand lines in all languages,
  for the rules alone and with the model. When you add a form of date, add it to that test as well.
- The only date that is redacted is a date of birth after its label ("geb.", "date of birth"), by a rule.
- The model's answers for borderline lines differ a little between system versions. Tests must not depend on
  one particular answer; `TrainedModelTests` shows how to check it tolerantly.
- Do not tune rules, templates or name lists on the documents in `Corpus/*-final-check.txt`. They exist to show
  how the methods do on documents nobody optimized for. When they have been looked at too often, write a new set.

## Adding a language

1. Copy an existing file in `Languages/`, for example `French.swift`, and fill in the lists for the new language.
2. Add the new vocabulary to `Vocabulary.all` in `Vocabulary.swift`.
3. Add a test with a typical document and a test that shows amounts and ordinary text are kept.

All vocabularies are active at the same time, so a rule must not misfire on text in the other languages. Run the whole test suite before you open a pull request.

## Translating the app

UI strings are in `App/<language>.lproj/`. The keys are always the English texts used in the source code.

| File | Content |
|---|---|
| `Localizable.strings` | The app's own texts |
| `Localizable.stringsdict` | The plural forms of the line "3 pages · 19 redactions" |
| `Core.strings` | Texts from the shared library (category names, error messages) |
| `InfoPlist.strings` | System prompts such as the camera permission |

To add a language, copy the folder of another translation such as `App/de.lproj`, translate the values, and add the language code to `knownRegions` in the Xcode project.

## Releases

Releases are published by the maintainer with the "Release" workflow in the Actions tab, which asks for a version number such as `0.2.0`. It runs the tests, builds the macOS app as a universal disk image and the command-line tools as a zip, and publishes them as GitHub release `v0.2.0`. To build the same files locally, run `scripts/package-release.sh 0.2.0`; they end up in `dist/`.

The workflow signs the app and the tools with a Developer ID certificate and has Apple notarize them, so they open without a warning. It takes what it needs from six repository secrets:

| Secret | What it holds |
|---|---|
| `MACOS_CERTIFICATE_P12` | The "Developer ID Application" certificate with its private key, exported as `.p12` and base64-encoded |
| `MACOS_CERTIFICATE_PASSWORD` | The password of that `.p12` |
| `NOTARY_KEY_P8` | An App Store Connect API key (the `.p8` file) for the notary service |
| `NOTARY_KEY_ID` | The ID of that key |
| `NOTARY_ISSUER_ID` | The issuer ID shown above the keys in App Store Connect |
| `SPARKLE_PRIVATE_KEY` | The private key that signs updates, as Sparkle's `generate_keys -x` exports it |

Without the certificate the release is signed ad hoc, without the key it is not notarized; the release notes then say how to open the app anyway. Built locally, the files are always signed ad hoc unless the same values are in the environment (see the top of the script).

### Updates of the Mac app

The Mac app updates itself with [Sparkle](https://sparkle-project.org). The release script writes `appcast.xml`, a small feed that names the new version, its build number and the disk image, and publishes it with the other release files. An installed app reads the feed of the latest release (`releases/latest/download/appcast.xml`) about once a day at launch. If the build number there is higher than its own, it offers the update, downloads the disk image and replaces itself.

- The build number is the number of the workflow run, so it grows with every release. A release built by hand needs a build number above the last one: `scripts/package-release.sh 0.9.0 120`.
- The feed holds a signature of the disk image, made with `SPARKLE_PRIVATE_KEY`. The app checks it against the public key in `Config/Info.plist` (`SUPublicEDKey`) before it installs anything. Without the secret the app is built without its updater and no feed is written, so installed apps do not hear about that release.
- Only the release script gives the app the address of the feed. An app built from source, in Xcode or with `scripts/build-app.sh`, has no updater and no "Check for Updates…" menu item.
- A prerelease is not the "latest" release on GitHub, so installed apps do not see it.
- The Mac app's bundle ID is still `app.autoredact.AutoRedact`, from the name the app had up to version 0.11.0. Do not change it: an app installed under the old name finds its update in the disk image by this ID, and its settings are stored under it. Such an app also keeps its old file name on disk after the update, and still asks for the feed at the repository's old address, which GitHub forwards as long as no other repository takes that name.

### The app for iPhone and iPad

The iOS app goes to the App Store, not to the GitHub release, and is built on the maintainer's Mac: `scripts/release-ios.sh` archives it and exports `build/ios/export/Caviardo.ipa`, signed for the App Store. With `--upload` it sends the build to App Store Connect instead, where it appears under TestFlight and can be submitted for review.

- Signing is left to Xcode: it needs the team in `Config/Local.xcconfig` and that team's Apple account under Settings > Accounts.
- On iOS the bundle ID is `eu.wolfgangkluth.Caviardo`. The Mac app has a different one, see the updates of the Mac app above.
- The build number is the number of commits, so it grows by itself. Apple refuses a second upload with the same version and build number; pass a higher one as the last argument if needed.
- `App/PrivacyInfo.xcprivacy` is the privacy manifest the App Store asks for. Add to it when the app starts to use another API that Apple wants a reason for.

## Reporting problems

When something is not detected or is redacted by mistake, describe the pattern with a made-up example, for example "a line like `Client ref: AB-12345` is not redacted".
