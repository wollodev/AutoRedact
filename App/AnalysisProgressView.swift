import AutoRedactCore
import SwiftUI

/// Shown while a document is analyzed: a small redaction animation, what the analysis is doing right
/// now, and a bar that fills up.
struct AnalysisProgressView: View {
    let progress: PipelineProgress?

    var body: some View {
        VStack(spacing: 22) {
            RedactionAnimation()
            VStack(spacing: 10) {
                ProgressView(value: progress?.fraction ?? 0).frame(maxWidth: 280)
                Text(label).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var label: LocalizedStringKey {
        switch progress?.step {
        case .readingText(let page, let count): return "Reading text, page \(page) of \(count)"
        case .askingModel(let page, let count): return "Looking for personal data, page \(page) of \(count)"
        case .lookingAtImages(let page, let count): return "Looking for codes, faces and signatures, page \(page) of \(count)"
        case .loading, nil: return "Loading…"
        }
    }
}

/// A small page on which the sensitive parts are found one after another, marked in the colour of
/// their kind, and then blacked out. It repeats for as long as it is on screen.
struct RedactionAnimation: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A line of "text" on the page. Widths and positions are fractions of the page's text width.
    private struct Line {
        let width: CGFloat
        var marker: (start: CGFloat, length: CGFloat, category: RedactionCategory)?
    }

    private let lines: [Line] = [
        Line(width: 0.55, marker: (0, 0.55, .name)),
        Line(width: 0.70, marker: (0, 0.48, .address)),
        Line(width: 0.40),
        Line(width: 1.00, marker: (0.62, 0.38, .id)),
        Line(width: 0.90),
        Line(width: 1.00, marker: (0.30, 0.45, .bank)),
        Line(width: 0.75),
        Line(width: 0.85, marker: (0.50, 0.35, .contact)),
    ]

    // One round, in seconds: the markers appear one by one, turn black, stay, and fade.
    private let firstMarker = 0.3, markerGap = 0.32, wipe = 0.3
    private let turnBlack = 2.2, blackening = 0.35, fadeOut = 3.3, round = 3.8

    // Sizes in points. The page is as tall as its lines need, with the same margin on all sides.
    private let textWidth: CGFloat = 78, margin: CGFloat = 11
    private let lineHeight: CGFloat = 8, lineSpacing: CGFloat = 7, strokeHeight: CGFloat = 4

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            // Without motion: the finished state, everything blacked out.
            let time = reduceMotion ? fadeOut : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: round)
            page(at: time)
        }
        .accessibilityHidden(true)
    }

    private func page(at time: Double) -> some View {
        let markerIndices = lines.indices.filter { lines[$0].marker != nil }
        return VStack(alignment: .leading, spacing: lineSpacing) {
            ForEach(lines.indices, id: \.self) { index in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.black.opacity(0.16)).frame(width: textWidth * lines[index].width, height: strokeHeight)
                    if let marker = lines[index].marker, let order = markerIndices.firstIndex(of: index) {
                        let appeared = fraction(of: time, from: firstMarker + Double(order) * markerGap, lasting: wipe)
                        let blackness = fraction(of: time, from: turnBlack, lasting: blackening)
                        let opacity = 1 - fraction(of: time, from: fadeOut, lasting: round - fadeOut)
                        ZStack {
                            Rectangle().fill(marker.category.color.opacity(0.75))
                            Rectangle().fill(Color.black.opacity(blackness))
                        }
                        .frame(width: textWidth * marker.length * appeared, height: lineHeight)
                        .offset(x: textWidth * marker.start)
                        .opacity(opacity)
                    }
                }
                .frame(width: textWidth, height: lineHeight, alignment: .leading)
            }
        }
        .padding(margin)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
    }

    /// How far a step that starts at `start` and takes `duration` has come at `time`, from 0 to 1, eased.
    private func fraction(of time: Double, from start: Double, lasting duration: Double) -> Double {
        let linear = min(max((time - start) / duration, 0), 1)
        return linear * linear * (3 - 2 * linear)
    }
}
