import AutoRedactCore
import SwiftUI

extension RedactionCategory {
    var color: Color {
        switch self {
        case .name: return .orange
        case .address: return .green
        case .bank: return .red
        case .contact: return .blue
        case .id: return .purple
        case .code: return .brown
        case .face: return .pink
        case .manual: return .gray
        }
    }
}

/// All pages below each other, scrollable and zoomable with a pinch.
struct PagesView: View {
    @Bindable var model: AppModel
    let drawEnabled: Bool
    @State private var zoom: CGFloat = 1
    @State private var pinchStart: CGFloat?

    var body: some View {
        GeometryReader { geo in
            ScrollView([.vertical, .horizontal]) {
                // Not a lazy stack: a lazy stack keeps the rows that have scrolled away alive but stops telling
                // them where they are, so they could never give their bitmaps back. Rows here are cheap
                // (a page without its bitmap is a white sheet with markers) and always know their position.
                VStack(spacing: 16) {
                    ForEach(model.pages.indices, id: \.self) { index in
                        PageView(model: model, index: index, drawEnabled: drawEnabled, viewportHeight: geo.size.height)
                    }
                }
                .padding(12)
                .frame(width: min(geo.size.width, 920) * zoom)
                .frame(minWidth: geo.size.width)
            }
            .coordinateSpace(name: PagesView.viewport)
            .simultaneousGesture(MagnifyGesture()
                .onChanged { value in
                    let base = pinchStart ?? zoom
                    pinchStart = base
                    zoom = min(5, max(1, base * value.magnification))
                }
                .onEnded { _ in pinchStart = nil })
        }
        .background(background)
    }

    /// The visible part of the scroll view. Pages measure their position in it to know whether they are in view.
    static let viewport = "viewport"

    private var background: Color {
        #if os(macOS)
        Color(nsColor: .underPageBackgroundColor)
        #else
        Color(.systemGroupedBackground)
        #endif
    }
}

/// One page with its redaction markers. A click or tap toggles a marker; dragging adds one when drawing is enabled.
struct PageView: View {
    @Bindable var model: AppModel
    let index: Int
    let drawEnabled: Bool
    /// The height of the visible part of the scroll view.
    let viewportHeight: CGFloat
    @State private var dragRect: CGRect?
    /// The page's bitmap, held only while the page is in or near the visible area. A document with
    /// many pages would otherwise keep some 15 MB per page in memory, and as much again for drawing it.
    @State private var bitmap: CGImage?
    @State private var loading: Task<Void, Never>?

    var body: some View {
        let page = model.pages[index]
        // The shadow belongs to a plain white sheet behind the page. A shadow on the picture itself makes
        // the system keep a rendered copy of every page, also of those that have scrolled away.
        Rectangle().fill(Color.white).shadow(radius: 3)
            .aspectRatio(page.pointSize.width / page.pointSize.height, contentMode: .fit)
            .overlay {
                if let bitmap { Image(decorative: bitmap, scale: 1).resizable() }
            }
            .background {
                // The page watches where it is: in view or within one screen of it, it holds its bitmap.
                GeometryReader { proxy in
                    let frame = proxy.frame(in: .named(PagesView.viewport))
                    let isNearViewport = frame.maxY > -viewportHeight && frame.minY < 2 * viewportHeight
                    Color.clear.onChange(of: isNearViewport, initial: true) { _, isNear in
                        if isNear { loadBitmap(of: page) } else { releaseBitmap() }
                    }
                }
            }
            .onDisappear { releaseBitmap() }
            .overlay {
                GeometryReader { geo in
                    let size = geo.size
                    ZStack(alignment: .topLeading) {
                        Color.clear.contentShape(Rectangle())
                            .gesture(drawEnabled ? drawGesture(in: size) : nil)
                        ForEach(model.findings.filter { $0.pageIndex == index }) { finding in
                            marker(finding)
                                .frame(width: finding.rect.width * size.width, height: finding.rect.height * size.height)
                                .contentShape(Rectangle())
                                .onTapGesture { model.toggle(finding.id) }
                                .help(Text(verbatim: "\(finding.category.title): \(finding.text)"))
                                .accessibilityLabel(Text(verbatim: "\(finding.category.title): \(finding.text)"))
                                .offset(x: finding.rect.minX * size.width, y: finding.rect.minY * size.height)
                        }
                        if let r = dragRect {
                            Rectangle().fill(.black.opacity(0.45))
                                .frame(width: r.width * size.width, height: r.height * size.height)
                                .offset(x: r.minX * size.width, y: r.minY * size.height)
                        }
                    }
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
                }
            }
    }

    /// Makes the bitmap off the main thread.
    private func loadBitmap(of page: PageImage) {
        guard bitmap == nil, loading == nil else { return }
        loading = Task {
            let image = await Task.detached(priority: .userInitiated) { page.makeImage() }.value
            if !Task.isCancelled { bitmap = image }
            loading = nil
        }
    }

    private func releaseBitmap() {
        loading?.cancel()
        loading = nil
        bitmap = nil
    }

    private func drawGesture(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 5)
            .onChanged { dragRect = rect(from: $0.startLocation, to: $0.location, in: size) }
            .onEnded { _ in
                if let r = dragRect, r.width * size.width > 6, r.height * size.height > 6 {
                    model.addManual(page: index, rect: r)
                }
                dragRect = nil
            }
    }

    @ViewBuilder
    private func marker(_ finding: Finding) -> some View {
        if finding.enabled {
            if model.previewFinal {
                Rectangle().fill(.black)
            } else {
                Rectangle().fill(finding.category.color.opacity(0.75))
            }
        } else if !model.previewFinal {
            Rectangle().strokeBorder(finding.category.color, style: StrokeStyle(lineWidth: 1, dash: [3]))
        } else {
            Color.clear
        }
    }

    private func rect(from a: CGPoint, to b: CGPoint, in size: CGSize) -> CGRect {
        let x0 = max(0, min(a.x, b.x)), y0 = max(0, min(a.y, b.y))
        let x1 = min(size.width, max(a.x, b.x)), y1 = min(size.height, max(a.y, b.y))
        return CGRect(x: x0 / size.width, y: y0 / size.height, width: (x1 - x0) / size.width, height: (y1 - y0) / size.height)
    }
}
