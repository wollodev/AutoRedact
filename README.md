<img src="docs/icon.png" alt="AutoRedact app icon" width="128">

# AutoRedact

[![CI](https://github.com/wollodev/AutoRedact/actions/workflows/ci.yml/badge.svg)](https://github.com/wollodev/AutoRedact/actions/workflows/ci.yml)
[![Latest release](https://img.shields.io/github/v/release/wollodev/AutoRedact)](https://github.com/wollodev/AutoRedact/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

AutoRedact is an app for macOS and iOS that automatically blacks out personal information in PDFs and scanned documents. Drop in a utility bill, a statement or a letter, and it hides names, addresses, bank details, contact details and ID numbers, while amounts, dates and cost items stay readable.

Everything runs on your device. No document, text or image ever leaves it.

![AutoRedact on the Mac: a document is opened, the personal data in it is marked, one marker is switched off with a click, and the preview shows the rest blacked out](docs/demo-mac.gif)

| Original | Redacted |
|---|---|
| ![Sample document before redaction](docs/example-original.jpg) | ![Sample document after redaction](docs/example-redacted.jpg) |

The documents shown here are synthetic test data.

## Features

- **Automatic detection** of names, postal addresses, IBANs and other bank details, phone numbers, e-mail addresses, and labelled numbers such as customer, contract, meter, invoice or tax numbers.
- **QR codes, barcodes and faces**: payment codes repeat the name and IBAN in machine-readable form, and ID cards carry a photo. Both are found with the on-device image models built into macOS and iOS.
- **Signatures**: a handwritten signature is found where a document asks for one: next to a word like "Signature" or "Unterschrift", or below the closing of a letter.
- **Rules plus a model**: fixed rules find what has a fixed form or a label. What they miss (names in running text, numbers with unusual labels, addresses in unusual forms) is found by a model. There are two to choose from, and the app asks which one the first time it is opened: Apple Intelligence, Apple's on-device language model, which is more accurate and takes a few seconds per page, or AutoRedact AI, AutoRedact's own small model, which is faster, less accurate and works on every device. Amounts and dates stay visible whatever a model says. See the [benchmark](docs/benchmark.md).
- **Works on scans and photos**: text is read with the on-device OCR built into macOS and iOS, so image files and image-only PDFs work like digital PDFs.
- **Scan with the iPhone or iPad camera**: capture one or more pages, or pick photos and files, and get a single redacted PDF to share with any app.
- **Photos are cropped to the page**: on iPhone and iPad, a photo of a page on a table is cropped to the page and straightened automatically, with the document detection built into iOS. It can be switched off in the settings.
- **Review before export**: every finding is listed and marked on the page. Click a marker to keep that text visible, click any other text to redact it, or drag on the page to add your own redaction.
- **Boxes that fit**: every box is fitted to the ink of the words it covers, so it does not reach into the line above or below, also on a photo taken at an angle.
- **Real redaction**: the exported PDF contains only flattened page images with the black boxes burned in. There is no hidden text layer, and the original's metadata is not carried over.
- **Six document languages**: German, English, French, Spanish, Italian and Dutch, including the address, phone and ID formats of Germany, Austria, Switzerland, the UK, the US, France, Spain, Italy and the Netherlands. The apps themselves are available in English and German.
- **Works with Claude**: a local MCP server lets Claude redact a document before reading it.
- **Command-line tool** for scripting and batch use.

## Limitations

- Detection is automatic and will miss things or redact too much now and then. **Always review the result before you share a document.**
- Handwriting and logos are not detected, and a signature only where the document has a word for it nearby. Add a manual redaction for those.
- Because pages are exported as images, text in the redacted PDF can no longer be selected or searched.
- Documents in other languages than German, English, French, Spanish, Italian and Dutch are not covered yet.

## Download

Get the latest macOS version from the [releases page](https://github.com/wollodev/AutoRedact/releases/latest): download the `.dmg`, open it and drag AutoRedact to Applications.

The app is signed and notarized by Apple, so it opens without a warning.

From then on the Mac app keeps itself up to date: about once a day, when it starts, it asks GitHub whether a newer version exists and offers to download and install it. You can also check yourself with **AutoRedact > Check for Updates…**. The request says nothing about you or your documents. An app built from source does not update itself.

The release also contains a zip with the command-line tool and the MCP server. The iOS app is not distributed yet; build it from source with Xcode.

## Requirements

- macOS 26 or later, or iOS / iPadOS 26 or later
- To build: Xcode 26 or later (the Command Line Tools alone cannot build the apps)

## Build and run

Both apps are built from one Xcode project with a single app target for Mac, iPhone and iPad.

<img src="docs/demo-ios.gif" alt="AutoRedact on iPhone: a photo of a page is chosen, the personal data in it is marked and listed, and the preview shows it blacked out" width="300">

Open the project:

```bash
open AutoRedact.xcodeproj
```

Choose "My Mac", a simulator or your device as the destination and press Run. To run on a real iPhone or iPad, select your development team under Signing & Capabilities first. The document camera is only available on real devices.

To build the macOS app from the command line instead:

```bash
./scripts/build-app.sh
```

This writes `build/AutoRedact.app`. It is signed to run locally, which is enough for the Mac that built it.

On the Mac, drop files on the window or choose them. On iPhone and iPad, scan a document, choose photos or choose files. Several pages or files are combined into one document, and you can keep adding pages to an open document with the plus button or by dropping more files. Click or tap a marker to keep that text visible, click or tap any other text to redact it, add your own redactions by dragging on the page (on iOS, switch on the draw button first), pinch to zoom, and export or share the redacted PDF.

## Command-line use

```bash
swift run autoredact-cli input.pdf output.pdf
```

The input can be a PDF or an image (JPEG, PNG, TIFF, HEIC). The tool writes the redacted PDF and prints how many areas were redacted per category. If you leave out the output path, it writes `<input>.redacted.pdf` next to the input.

## Use with Claude

AutoRedact includes a local [MCP](https://modelcontextprotocol.io) server, so Claude can redact a document on your Mac before it looks at it. Claude passes the file path to the `redact_document` tool and gets back only the redacted text and the path of the redacted PDF. The redacted values never leave the AutoRedact process.

Install the server:

```bash
./scripts/install-mcp.sh
```

Register it in Claude Code:

```bash
claude mcp add --scope user autoredact -- ~/.local/bin/autoredact-mcp
```

For the Claude desktop app, add the server to `~/Library/Application Support/Claude/claude_desktop_config.json` and restart the app (replace `YOU` with your user name):

```json
{
  "mcpServers": {
    "autoredact": { "command": "/Users/YOU/.local/bin/autoredact-mcp" }
  }
}
```

Then ask, for example: "Redact ~/Documents/utility-bill.pdf and tell me which cost items went up."

Keep in mind:

- **Give Claude the path, not the file.** A file that you attach to the chat, drag into it or reference with `@` is sent to Claude as it is, before any tool can run.
- The tool description tells Claude not to read the original. That is an instruction, not a technical barrier.
- Detection is automatic and can miss things. Check the redacted PDF before you share it with other people.
- The command-line tool prints only counts by default. `--verbose` also prints the redacted values, and `--method apple|model` chooses which model supports the rules.

## How it works

1. **Load**: every PDF page or image is rendered to a bitmap (`DocumentLoader`).
2. **Read**: Apple's Vision framework recognizes the text and the position of every word (`TextRecognizer`). The box of every word is then fitted to its ink on the page (`InkMap`).
3. **Detect**: a chain of small detectors decides what is sensitive (`Detector`). They take their labels, formats and word lists from one vocabulary per language. A name found once is redacted everywhere in the document. What no rule catches is suggested by AutoRedact's own model (`TrainedModel`) or by the system's on-device language model (`SystemModel`), and checked before it counts. Vision also looks at the page itself for QR codes, barcodes and faces (`VisualDetector`), and the ink that is not printed text is searched for signatures (`SignatureDetector`).
4. **Export**: the selected areas are painted black on the bitmap, and the pages are written to a new PDF (`Exporter`).

The repository is laid out like this:

| Path | Purpose |
|---|---|
| `AutoRedact.xcodeproj` | Xcode project with the app target for macOS, iOS and iPadOS |
| `App/` | The app: SwiftUI views, app icon and translations. Platform differences are behind `#if os(...)` |
| `Config/` | Info.plist additions for the app |
| `Package.swift`, `Sources/AutoRedactCore` | Shared library: loading, OCR, detection and export |
| `Sources/autoredact-cli` | Command-line front end |
| `Sources/autoredact-mcp` | Local MCP server for Claude and other assistants |
| `Tests/` | Unit tests, the labelled sample documents and the benchmark |
| `Training/` | Separate package that trains AutoRedact's own model with Create ML |
| `scripts/make-icon.swift` | Draws the app icons and the icon at the top of this page |
| `docs/benchmark.md` | How the detection methods compare |

The library, the command-line tool and the MCP server build with Swift Package Manager alone (`swift build`). The app needs Xcode.

## Tests

```bash
swift test
```

## Roadmap

- More document languages (Portuguese, Polish, the Scandinavian languages)
- Processing several separate documents in one go, each into its own redacted PDF
- Optional text-preserving redaction for digital PDFs
- Windows and Linux versions

## Contributing

Contributions are welcome, especially detection rules for more languages and document types. See [CONTRIBUTING.md](CONTRIBUTING.md).

Please never attach real personal documents to issues or pull requests. Use synthetic examples.

## License

[MIT](LICENSE)
