<img src="docs/icon.png" alt="AutoRedact app icon" width="128">

# AutoRedact

[![Website](https://img.shields.io/badge/website-wollodev.github.io%2FAutoRedact-blue)](https://wollodev.github.io/AutoRedact/)
[![CI](https://github.com/wollodev/AutoRedact/actions/workflows/ci.yml/badge.svg)](https://github.com/wollodev/AutoRedact/actions/workflows/ci.yml)
[![Latest release](https://img.shields.io/github/v/release/wollodev/AutoRedact)](https://github.com/wollodev/AutoRedact/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

AutoRedact is an app for macOS and iOS that automatically blacks out personal information in PDFs and scanned documents. Drop in a utility bill, a statement or a letter, and it hides names, addresses, bank details, contact details and ID numbers, while amounts, dates and cost items stay readable.

Everything runs on your device. No document, text or image ever leaves it.

<table align="center">
  <tr>
    <td align="center">
      <sub>Mac</sub><br>
      <img src="docs/demo-mac.gif" alt="AutoRedact on the Mac: a document is opened, the personal data in it is marked, one marker is switched off with a click, and the preview shows the rest blacked out" width="720">
    </td>
  </tr>
</table>

<table align="center">
  <tr>
    <td align="center">
      <sub>iPhone</sub><br>
      <img src="docs/demo-ios.gif" alt="AutoRedact on iPhone: a photo of a page is chosen, the personal data in it is marked and listed, and the preview shows it blacked out" width="300">
    </td>
  </tr>
</table>

<p align="center"><sub>The document shown here is synthetic test data.</sub></p>

## Features

- **Finds personal data by itself**: names, postal addresses, IBANs and other bank details, phone numbers, e-mail addresses, and labelled numbers such as customer, contract, meter, invoice or tax numbers. Amounts and dates always stay visible.
- **Finds what is not text, too**: QR codes and barcodes, faces on ID cards, and handwritten signatures.
- **Two models to choose from**: Apple Intelligence, which is more accurate, or AutoRedact's own small model, which is faster and works on every device. See the [benchmark](docs/benchmark.md).
- **Works on scans and photos**: text is read with on-device OCR, so photos and image-only PDFs work like digital PDFs. On iPhone and iPad you can scan with the camera or pick photos, and a photo of a page is cropped to the page and straightened.
- **Review before export**: every finding is listed and marked on the page. Click or tap a marker to keep that text visible, click or tap any other text to redact it, or drag on the page to add a redaction of your own.
- **Real redaction**: the exported PDF is made of page images with the black boxes burned in. Nothing of the original file is carried over, neither its metadata nor anything under a black box.
- **Text stays selectable**: if a PDF has text, the text that is not redacted can still be selected, copied and searched in the result. It is written anew, word by word, and only where the page shows that word. You can switch this off to get pictures only.
- **Six document languages**: German, English, French, Spanish, Italian and Dutch. The apps themselves are available in the same six languages.
- **For scripts and for Claude**: a command-line tool, and a local MCP server that lets Claude redact a document before it reads it.

## Limitations

Detection is automatic and will miss things or redact too much now and then. **Always review the result before you share a document.**

- Handwriting and logos are not detected, and a signature only where the document has a word for it nearby. Add a redaction by hand for those.
- Scans and photos are exported as images without text, so nothing in them can be selected or searched. The same goes for text in a PDF that runs from top to bottom.
- Documents in other languages than the six above are not covered yet.

## Download

Get the latest macOS version from the [releases page](https://github.com/wollodev/AutoRedact/releases/latest): download the `.dmg`, open it and drag AutoRedact to Applications. It needs macOS 26 or later, is signed and notarized by Apple, and keeps itself up to date.

The iOS app is not distributed yet. Build it from source, for iOS or iPadOS 26 or later.

## Build from source

Both apps are built from one Xcode project. It needs Xcode 26 or later.

```bash
open AutoRedact.xcodeproj
```

Choose "My Mac", a simulator or your device as the destination and press Run. To run on a real iPhone or iPad, select your development team under Signing & Capabilities first.

## Command line and Claude

The command-line tool takes a PDF or an image and writes the redacted PDF. Add `--no-text` to get pictures of the pages only:

```bash
swift run autoredact-cli input.pdf output.pdf
```

The MCP server lets Claude redact a document on your Mac before it looks at it. Install it and register it in Claude Code:

```bash
./scripts/install-mcp.sh
```

```bash
claude mcp add --scope user autoredact -- ~/.local/bin/autoredact-mcp
```

Then give Claude the path of the file, not the file itself: a file that is attached to the chat is sent to Claude as it is, before any tool can run.

Both tools also come ready to use as a zip with every release.

## Roadmap

- More document languages (Portuguese, Polish, the Scandinavian languages)
- Processing several separate documents in one go, each into its own redacted PDF
- Windows and Linux versions

## Contributing

Contributions are welcome, especially detection rules for more languages and document types. [CONTRIBUTING.md](CONTRIBUTING.md) explains how detection is organized, how to measure it and how releases are made.

Please never attach real personal documents to issues or pull requests. Use synthetic examples.

## License

[MIT](LICENSE)
