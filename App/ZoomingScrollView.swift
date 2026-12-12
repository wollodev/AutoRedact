import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

// A scroll view that zooms the way the system's document viewers do: the point between the fingers
// stays under them. On iOS the zoom also bounces at its limits, and a double tap zooms in and out.
//
// SwiftUI's own scroll view cannot zoom. Resizing its content during a pinch instead leaves the scroll
// position where it was, so the document slides away under the fingers.

#if os(iOS)
struct ZoomingScrollView<Content: View>: UIViewRepresentable {
    let viewport: Viewport
    /// One finger draws on the page instead of scrolling. Two fingers still scroll and zoom.
    let oneFingerDraws: Bool
    let content: Content

    init(viewport: Viewport, oneFingerDraws: Bool, @ViewBuilder content: () -> Content) {
        self.viewport = viewport
        self.oneFingerDraws = oneFingerDraws
        self.content = content()
    }

    func makeUIView(context: Context) -> ZoomingUIScrollView {
        ZoomingUIScrollView(viewport: viewport)
    }

    func updateUIView(_ view: ZoomingUIScrollView, context: Context) {
        view.host.rootView = AnyView(content)
        view.panGestureRecognizer.minimumNumberOfTouches = oneFingerDraws ? 2 : 1
        view.contentChanged()
    }
}

final class ZoomingUIScrollView: UIScrollView, UIScrollViewDelegate {
    let host = UIHostingController(rootView: AnyView(EmptyView()))
    private let viewport: Viewport
    private let doubleTapDelegate = RecognizesAlongside()
    private var needsMeasuring = true
    private var measuredWidth: CGFloat = 0

    init(viewport: Viewport) {
        self.viewport = viewport
        super.init(frame: .zero)
        // The scroll view keeps the content clear of the bars; the content itself must not do so again.
        host.safeAreaRegions = []
        host.view.backgroundColor = .clear
        addSubview(host.view)

        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = 5
        alwaysBounceVertical = true
        contentInsetAdjustmentBehavior = .always

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(doubleTapped))
        doubleTap.numberOfTapsRequired = 2
        doubleTap.delegate = doubleTapDelegate
        addGestureRecognizer(doubleTap)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// The content may have a different height now, for example after pages were added.
    func contentChanged() {
        needsMeasuring = true
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if needsMeasuring || bounds.width != measuredWidth { measure() }
        reportViewport()
    }

    /// Gives the content the full width and the height it asks for at that width, at any zoom level.
    private func measure() {
        let width = bounds.width
        guard width > 0 else { return }
        needsMeasuring = false
        measuredWidth = width
        let height = host.sizeThatFits(in: CGSize(width: width, height: .infinity)).height
        guard height.isFinite else { return }
        let scale = zoomScale
        host.view.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        host.view.center = CGPoint(x: width * scale / 2, y: height * scale / 2)
        contentSize = CGSize(width: width * scale, height: height * scale)
    }

    /// Tells the pages which part of them is on screen, so they know whether to hold their bitmaps.
    /// Pages keep a margin of a whole screen, so steps of a quarter screen are precise enough and
    /// spare them an update for every frame of scrolling.
    private func reportViewport() {
        let scale = zoomScale
        let visible = CGRect(x: bounds.minX / scale, y: bounds.minY / scale, width: bounds.width / scale, height: bounds.height / scale)
        let step = visible.height / 4
        if abs(visible.minY - viewport.rect.minY) >= step || abs(visible.height - viewport.rect.height) >= step {
            viewport.rect = visible
        }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { host.view }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        viewport.scale = zoomScale
        reportViewport()
    }

    @objc private func doubleTapped(_ recognizer: UITapGestureRecognizer) {
        if zoomScale > minimumZoomScale {
            setZoomScale(minimumZoomScale, animated: true)
        } else {
            let scale: CGFloat = 2.5
            let point = recognizer.location(in: host.view)
            let size = CGSize(width: bounds.width / scale, height: bounds.height / scale)
            zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height), animated: true)
        }
    }
}

/// Lets the double tap be recognized next to the taps on the page: a tap on a marker still toggles it
/// at once, without waiting to see whether a second tap follows.
private final class RecognizesAlongside: NSObject, UIGestureRecognizerDelegate {
    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }
}
#else
struct ZoomingScrollView<Content: View>: NSViewRepresentable {
    let viewport: Viewport
    let content: Content

    init(viewport: Viewport, @ViewBuilder content: () -> Content) {
        self.viewport = viewport
        self.content = content()
    }

    func makeNSView(context: Context) -> ZoomingNSScrollView {
        ZoomingNSScrollView(viewport: viewport)
    }

    func updateNSView(_ view: ZoomingNSScrollView, context: Context) {
        view.show(AnyView(content))
    }
}

/// AppKit's scroll view can magnify its content, but SwiftUI content does not learn of it: a click on
/// a magnified page lands on another spot of it. So the content is scaled within SwiftUI, and with
/// every step of a pinch the scroll view moves it so that the point under the pointer stays there.
final class ZoomingNSScrollView: NSScrollView {
    private let host = NSHostingController(rootView: AnyView(EmptyView()))
    private let viewport: Viewport
    private var content = AnyView(EmptyView())
    private var zoom: CGFloat = 1
    private var needsMeasuring = true
    /// The content's size before it is zoomed.
    private var unzoomedSize = CGSize.zero

    init(viewport: Viewport) {
        self.viewport = viewport
        super.init(frame: .zero)
        // The scroll view keeps the content clear of the toolbar; the content itself must not do so again.
        host.safeAreaRegions = []
        // The content gets its size here, not from constraints of its own.
        host.sizingOptions = []
        documentView = host.view

        drawsBackground = false
        hasVerticalScroller = true
        hasHorizontalScroller = true
        autohidesScrollers = true
        // Zoomed in, the page moves freely in every direction, as in Preview.
        usesPredominantAxisScrolling = false

        contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(reportViewport), name: NSView.boundsDidChangeNotification, object: contentView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Shows new content. It may have a different height, for example after pages were added.
    func show(_ content: AnyView) {
        self.content = content
        needsMeasuring = true
        needsLayout = true
    }

    override func layout() {
        super.layout()
        measureIfNeeded()
    }

    override func tile() {
        super.tile()
        measureIfNeeded()
    }

    /// The width for the content: the part of the scroll view that the sidebar does not cover, less the
    /// vertical scroller where scrollers take room of their own. It leaves that room also while the
    /// scroller is hidden. Otherwise the content could flip forever between needing the scroller and,
    /// made narrower by it, no longer needing it.
    private var availableWidth: CGFloat {
        let width = NSScrollView.contentSize(forFrameSize: frame.size, horizontalScrollerClass: nil, verticalScrollerClass: NSScroller.self,
                                             borderType: borderType, controlSize: .regular, scrollerStyle: scrollerStyle).width
        return width - contentInsets.left - contentInsets.right
    }

    /// Gives the content that width and the height it asks for at that width.
    private func measureIfNeeded() {
        let width = availableWidth
        guard width > 0, needsMeasuring || width != unzoomedSize.width else { return }
        needsMeasuring = false
        unzoomedSize.width = width
        render()
        let height = host.sizeThatFits(in: CGSize(width: width * zoom, height: .infinity)).height / zoom
        guard height.isFinite else { return }
        unzoomedSize.height = height
        resizeContent()
        reportViewport()
    }

    private func render() {
        host.rootView = AnyView(Zoomed(width: unzoomedSize.width, scale: zoom, content: content))
    }

    private func resizeContent() {
        let size = NSSize(width: unzoomedSize.width * zoom, height: unzoomedSize.height * zoom)
        if host.view.frame.size != size { host.view.setFrameSize(size) }
    }

    /// Tells the pages which part of them is on screen, so they know whether to hold their bitmaps.
    /// Pages keep a margin of a whole screen, so steps of a quarter screen are precise enough and
    /// spare them an update for every frame of scrolling.
    @objc private func reportViewport() {
        let visible = documentVisibleRect.applying(CGAffineTransform(scaleX: 1 / zoom, y: 1 / zoom))
        guard visible.height > 0 else { return }
        let step = visible.height / 4
        if abs(visible.minY - viewport.rect.minY) >= step || abs(visible.height - viewport.rect.height) >= step {
            viewport.rect = visible
        }
    }

    override func magnify(with event: NSEvent) {
        zoom(to: zoom * (1 + event.magnification), around: contentView.convert(event.locationInWindow, from: nil))
    }

    /// Zooms and keeps a point of the visible part where it is on screen.
    private func zoom(to target: CGFloat, around point: NSPoint) {
        let target = min(5, max(1, target))
        guard target != zoom else { return }
        let ratio = target / zoom
        let visible = contentView.bounds
        zoom = target
        viewport.scale = target
        render()
        resizeContent()
        // The point is now `ratio` times as far from the content's corner as before.
        let origin = NSPoint(x: point.x * ratio - (point.x - visible.minX), y: point.y * ratio - (point.y - visible.minY))
        contentView.scroll(to: contentView.constrainBoundsRect(NSRect(origin: origin, size: visible.size)).origin)
        reflectScrolledClipView(contentView)
    }
}

/// The content at a given width, scaled up from its top leading corner.
private struct Zoomed: View {
    let width: CGFloat
    let scale: CGFloat
    let content: AnyView

    var body: some View {
        ZoomedLayout(width: width, scale: scale) {
            content.scaleEffect(scale, anchor: .topLeading)
        }
    }
}

/// Scaling a view does not change the room it takes. This layout takes the room the scaled view covers.
private struct ZoomedLayout: Layout {
    let width: CGFloat
    let scale: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let height = content.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        return CGSize(width: width * scale, height: height * scale)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: width, height: nil))
    }
}
#endif
