import CoreGraphics

/// Layout chosen from the space offered to a page, in points.
/// A page may require additional width for a particular two-column composition.
public enum BioScanLayoutMode: Equatable, Sendable {
    case compact
    case shortLandscape
    case expanded

    public init(size: CGSize) {
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else {
            self = .compact
            return
        }
        if size.width >= 620 && size.height >= 560 {
            self = .expanded
        } else if size.width > size.height && size.height < 600 {
            self = .shortLandscape
        } else {
            self = .compact
        }
    }
}
