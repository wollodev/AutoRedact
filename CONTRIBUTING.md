# Contributing to AutoRedact

Thanks for your interest in improving AutoRedact.

## Getting started

1. Install Xcode 16 or later.
2. Clone the repository.
3. Run the tests with `swift test`.
4. Open `AutoRedact.xcodeproj` and run the app on your Mac or in an iOS simulator.

## Guidelines

- **No real personal data.** Never commit or attach real documents, names, account numbers or addresses. Use made-up examples in tests, issues and pull requests.
- **Everything stays on the device.** AutoRedact must not send documents or text to any server. Pull requests that add network access will not be accepted.
- **Add a test** for every new or changed detection rule in `Tests/AutoRedactCoreTests`. Include a case that shows amounts and other harmless text are still kept.
- **One app for all platforms.** Put shared UI in `App/` and keep platform-specific code behind `#if os(macOS)` or `#if os(iOS)`.
- Code, comments and commit messages are written in English.

## Improving detection

Detection rules live in `Sources/AutoRedactCore/Detector.swift`:

- `rules` holds the patterns for bank details, contact details, IDs, names and addresses.
- `idLabel` and `nameLabel` list the labels that introduce a number or a name, such as "Customer number" or "Tenant:".
- `stopWords` lists ordinary words that must never be treated as a name.

To support another language, add its labels, address formats and common words there, add its code to the OCR languages in `TextRecognizer.swift`, and add tests.

## Translating the app

UI strings are in `App/<language>.lproj/`. The keys are always the English texts used in the source code.

| File | Content |
|---|---|
| `Localizable.strings` | The app's own texts |
| `Core.strings` | Texts from the shared library (category names, error messages) |
| `InfoPlist.strings` | System prompts such as the camera permission |

To add a language, copy `App/en.lproj`, translate the values, and add the language code to `knownRegions` in the Xcode project.

## Releases

Releases are published by the maintainer with the "Release" workflow in the Actions tab, which asks for a version number such as `0.2.0`. It runs the tests, builds the macOS app as a universal disk image and the command-line tools as a zip, and publishes them as GitHub release `v0.2.0`. To build the same files locally, run `scripts/package-release.sh 0.2.0`; they end up in `dist/`.

## Reporting problems

When something is not detected or is redacted by mistake, describe the pattern with a made-up example, for example "a line like `Client ref: AB-12345` is not redacted".
