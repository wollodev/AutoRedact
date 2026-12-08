#if os(iOS)
import SwiftUI
import UIKit

/// A scroll view that zooms the way the system's document viewers do: the point between the fingers
/// stays under them, the zoom bounces at its limits, and a double tap zooms in and out.
///
/// SwiftUI's own scroll view cannot zoom. Resizing its content during a pinch instead leaves the scroll
/// position where it was, so the document slides away under the fingers.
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
#endif
