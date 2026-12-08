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

/// The part of the pages that is on screen, in the coordinates of `PagesView.pages`.
@Observable
final class Viewport {
    var rect = CGRect.zero
    /// How much the pages are magnified: 1 unless the reader has zoomed in.
    var scale: CGFloat = 1

    /// Whether a page is on screen or within one screen of it.
    func isNear(_ frame: CGRect) -> Bool {
        frame.maxY > rect.minY - rect.height && frame.minY < rect.maxY + rect.height
    }
}

/// All pages below each other, scrollable and zoomable with a pinch.
struct PagesView: View {
    @Bindable var model: AppModel
    let drawEnabled: Bool
    @State private var viewport = Viewport()
    #if os(macOS)
    @State private var zoom: CGFloat = 1
    @State private var pinchStart: CGFloat?
    #endif

    var body: some View {
        #if os(iOS)
        // The scroll view reaches under the bars and keeps the pages clear of them itself.
        ZoomingScrollView(viewport: viewport, oneFingerDraws: drawEnabled) {
            pageStack
                .frame(maxWidth: 920)
                .frame(maxWidth: .infinity)
                // The height the pages need at this width, whatever height is on offer.
                .fixedSize(horizontal: false, vertical: true)
                .coordinateSpace(name: PagesView.pages)
        }
        .ignoresSafeArea()
        .background(background)
        #else
        GeometryReader { geo in
            ScrollView([.vertical, .horizontal]) {
                pageStack
                    .frame(width: min(geo.size.width, 920) * zoom)
                    .frame(minWidth: geo.size.width)
            }
            .coordinateSpace(name: PagesView.pages)
            .onChange(of: geo.size, initial: true) { _, size in viewport.rect = CGRect(origin: .zero, size: size) }
            .simultaneousGesture(MagnifyGesture()
                .onChanged { value in
                    let base = pinchStart ?? zoom
                    pinchStart = base
                    zoom = min(5, max(1, base * value.magnification))
                }
                .onEnded { _ in pinchStart = nil })
        }
        .background(background)
        #endif
    }

    // Not a lazy stack: a lazy stack keeps the rows that have scrolled away alive but stops telling
    // them where they are, so they could never give their bitmaps back. Rows here are cheap
    // (a page without its bitmap is a white sheet with markers) and always know their position.
    private var pageStack: some View {
        // Each row gets its page as a value. A row that looked its page up by index would crash when
        // the document is closed: it is asked to draw once more after the pages are gone.
        let pages = model.pages
        return VStack(spacing: 16) {
            ForEach(pages.indices, id: \.self) { index in
                PageView(model: model, page: pages[index], index: index, drawEnabled: drawEnabled, viewport: viewport)
            }
        }
        .padding(12)
    }

    /// The coordinates in which the pages and the viewport are measured: the scroll view's visible part
    /// on the Mac, the unzoomed content on iOS.
    static let pages = "pages"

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
    let page: PageImage
    let index: Int
    let drawEnabled: Bool
    let viewport: Viewport
    @State private var dragRect: CGRect?
    /// The page's bitmap, held only while the page is in or near the visible area. A document with
    /// many pages would otherwise keep some 15 MB per page in memory, and as much again for drawing it.
    @State private var bitmap: CGImage?
    @State private var loading: Task<Void, Never>?

    var body: some View {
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
                    let isNearViewport = viewport.isNear(proxy.frame(in: .named(PagesView.pages)))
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
                            #if os(iOS)
                            // A tap that lands next to a marker rather than on it.
                            .onTapGesture { point in toggleMarker(near: point, in: size) }
                            #endif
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

    #if os(iOS)
    /// Toggles the marker next to a tap. A marker is often only a few points high, far too small for
    /// a finger, so each one counts as at least 44 points wide and high on screen, the smallest target
    /// a finger hits reliably. Where the targets of several markers overlap, the closest marker wins.
    private func toggleMarker(near point: CGPoint, in size: CGSize) {
        // Zoomed in, the same finger covers fewer points of the page.
        let target = 44 / viewport.scale
        var closest: (id: Finding.ID, distance: CGFloat)?
        for finding in model.findings where finding.pageIndex == index {
            let rect = CGRect(x: finding.rect.minX * size.width, y: finding.rect.minY * size.height,
                              width: finding.rect.width * size.width, height: finding.rect.height * size.height)
            let reach = rect.insetBy(dx: min(0, (rect.width - target) / 2), dy: min(0, (rect.height - target) / 2))
            guard reach.contains(point) else { continue }
            let distance = hypot(max(rect.minX - point.x, 0, point.x - rect.maxX), max(rect.minY - point.y, 0, point.y - rect.maxY))
            if distance < closest?.distance ?? .infinity { closest = (finding.id, distance) }
        }
        if let closest { model.toggle(closest.id) }
    }
    #endif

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
