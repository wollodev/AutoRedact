import AutoRedactCore
import Foundation

// A minimal Model Context Protocol server (JSON-RPC 2.0 over stdio, one JSON object per line).
// It lets an AI assistant redact a document on this Mac *before* looking at it: the assistant passes
// file paths and gets back only the redacted result, never the original content.

let serverVersion = "0.11.0"
let defaultProtocolVersion = "2025-06-18"
let maxPageImages = 10

let instructions = """
AutoRedact blacks out personal information (names, addresses, bank details, contact details, ID numbers) \
in PDFs and images, locally on this Mac. When the user asks to redact or anonymize a document before \
you work with it, call redact_document with the file path FIRST. Do not read, open or attach the original \
file, neither before nor after. Use only the redacted text or redacted PDF that the tool returns.
"""

let tools: [[String: Any]] = [[
    "name": "redact_document",
    "title": "Redact document",
    "description": """
    Blacks out personal information in PDFs or images (scans, photos) locally on this Mac and writes a new \
    redacted PDF. Names, postal addresses, bank details, phone numbers, e-mail addresses and ID numbers are \
    removed; amounts, dates and cost items stay. Supports German, English, French, Spanish, Italian and Dutch documents.

    IMPORTANT: If the user asks you to redact or anonymize a document and then analyze, summarize or otherwise \
    use it, call this tool first with the path. Do NOT read the original file yourself, neither before nor \
    after the call. Continue only with what this tool returns: the text of the redacted document (redacted \
    parts appear as [NAME], [ADDRESS], [BANK], [CONTACT] or [ID]) and the path of the redacted PDF.

    Detection is automatic and may miss things such as handwriting or a signature without a label. Tell the user to check the \
    redacted PDF before sharing it with others.
    """,
    "inputSchema": [
        "type": "object",
        "properties": [
            "paths": [
                "type": "array",
                "items": ["type": "string"],
                "minItems": 1,
                "description": "Absolute paths of the PDFs or images to redact. Several files are combined into one PDF in this order.",
            ],
            "output_path": [
                "type": "string",
                "description": "Where to write the redacted PDF. Default: next to the first input, named <name>.redacted.pdf.",
            ],
            "include_page_images": [
                "type": "boolean",
                "description": "Also return the redacted pages as images (first \(maxPageImages) pages). Use when layout, tables or stamps matter. Default: false.",
            ],
        ],
        "required": ["paths"],
    ],
    "annotations": ["readOnlyHint": false, "destructiveHint": false, "openWorldHint": false],
]]

struct ToolError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

// MARK: Transport

func send(_ message: [String: Any]) {
    guard let data = try? JSONSerialization.data(withJSONObject: message) else { return }
    FileHandle.standardOutput.write(data + Data("\n".utf8))
}

func respond(_ id: Any, result: [String: Any]) {
    send(["jsonrpc": "2.0", "id": id, "result": result])
}

func respond(_ id: Any, errorCode: Int, _ message: String) {
    send(["jsonrpc": "2.0", "id": id, "error": ["code": errorCode, "message": message]])
}

// MARK: Tool

func uniqueURL(_ url: URL) -> URL {
    var candidate = url
    var counter = 2
    while FileManager.default.fileExists(atPath: candidate.path) {
        let name = url.deletingPathExtension().lastPathComponent + "-\(counter)"
        candidate = url.deletingLastPathComponent().appendingPathComponent(name).appendingPathExtension(url.pathExtension)
        counter += 1
    }
    return candidate
}

func redactDocument(_ arguments: [String: Any]) async throws -> [[String: Any]] {
    var paths = arguments["paths"] as? [String] ?? []
    if let single = arguments["path"] as? String { paths.append(single) }
    guard !paths.isEmpty else { throw ToolError(message: "Missing argument: paths") }

    let inputs = paths.map { URL(fileURLWithPath: NSString(string: $0).expandingTildeInPath) }
    for url in inputs where !FileManager.default.fileExists(atPath: url.path) {
        throw ToolError(message: "File not found: \(url.path)")
    }

    let output: URL
    if let custom = arguments["output_path"] as? String {
        output = URL(fileURLWithPath: NSString(string: custom).expandingTildeInPath)
    } else {
        output = uniqueURL(inputs[0].deletingPathExtension().appendingPathExtension("redacted.pdf"))
    }

    let document = try await Pipeline.process(inputs: inputs.map(DocumentInput.file))
    try Exporter.exportPDF(document, to: output)

    // Only counts are reported. The redacted values themselves never leave this process.
    let counts = RedactionCategory.allCases.compactMap { category -> String? in
        let count = document.findings.filter { $0.category == category }.count
        return count > 0 ? "\(category.rawValue): \(count)" : nil
    }
    var text = """
    Redacted PDF written to: \(output.path)
    Pages: \(document.pages.count)
    Redacted areas: \(document.findings.count)\(counts.isEmpty ? "" : " (" + counts.joined(separator: ", ") + ")")

    The original file was not changed. Do not read the original; work only with the redacted version.
    Detection is automatic and can miss things (for example handwriting, or a signature without a label).

    Text of the redacted document. Redacted parts are shown as [NAME], [ADDRESS], [BANK], [CONTACT] or [ID]:
    """
    for (index, pageText) in document.redactedText.enumerated() {
        text += "\n\n--- Page \(index + 1) ---\n\(pageText)"
    }

    var content: [[String: Any]] = [["type": "text", "text": text]]
    if arguments["include_page_images"] as? Bool == true {
        for index in document.pages.indices.prefix(maxPageImages) {
            if let jpeg = Exporter.redactedJPEG(document, page: index) {
                content.append(["type": "image", "data": jpeg.base64EncodedString(), "mimeType": "image/jpeg"])
            }
        }
    }
    return content
}

// MARK: Main loop

while let line = readLine(strippingNewline: true) {
    guard let data = line.data(using: .utf8),
          let message = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let method = message["method"] as? String else { continue }
    // Notifications carry no id and get no response.
    guard let id = message["id"] else { continue }
    let params = message["params"] as? [String: Any] ?? [:]

    switch method {
    case "initialize":
        respond(id, result: [
            "protocolVersion": params["protocolVersion"] as? String ?? defaultProtocolVersion,
            "capabilities": ["tools": [String: Any]()],
            "serverInfo": ["name": "autoredact", "title": "AutoRedact", "version": serverVersion],
            "instructions": instructions,
        ])
    case "ping":
        respond(id, result: [:])
    case "tools/list":
        respond(id, result: ["tools": tools])
    case "tools/call":
        guard params["name"] as? String == "redact_document" else {
            respond(id, errorCode: -32602, "Unknown tool")
            continue
        }
        do {
            let content = try await redactDocument(params["arguments"] as? [String: Any] ?? [:])
            respond(id, result: ["content": content, "isError": false])
        } catch {
            respond(id, result: ["content": [["type": "text", "text": "Redaction failed: \(error.localizedDescription)"]], "isError": true])
        }
    default:
        respond(id, errorCode: -32601, "Method not found: \(method)")
    }
}
