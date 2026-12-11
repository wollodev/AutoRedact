/// One piece of knowledge about what is sensitive on a page.
///
/// Detectors run one after another on the same page. Each adds its hits to `hits` and may read
/// what earlier detectors found, for example to treat the line above a street address as a name.
protocol SpanDetector {
    func detect(in page: TextPage, hits: PageHits)
}
