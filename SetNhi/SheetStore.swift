import AppKit
import ImageIO

/// Sprite sheets, decoded and shrunk to the size they are shown at, always off the main thread.
/// Decoding a sheet takes several frames' time, so a window keeps its last picture until the next is ready.
@MainActor
final class SheetStore {
    static let shared = SheetStore()
    /// Pixels a cell has in the PNG files.
    nonisolated static let sourceCell = 240

    private let cache = NSCache<NSString, CGImage>()
    private var loading: Set<String> = []
    private var cell = 240
    private var kept: [String: CGImage] = [:]
    private var keep: Set<String> = []
    /// A few at a time: every sheet needs much more memory while it is being decoded.
    private let queue = OperationQueue()

    private init() {
        cache.totalCostLimit = 64 * 1024 * 1024
        queue.maxConcurrentOperationCount = 3
        queue.qualityOfService = .userInitiated
    }

    /// Called when characters change size or move to a sharper screen.
    func fit(points: CGFloat, backing: CGFloat) {
        let wanted = points * backing
        let next = [48, 60, 80, 120, 160, 240].first { CGFloat($0) >= wanted } ?? Self.sourceCell
        guard next != cell else { return }
        cell = next
        cache.removeAllObjects()
        kept = [:]
        loading = []
        keep.forEach(prepare)
    }

    /// Movement sheets of whoever is on the desktop stay in memory.
    func keep(_ names: Set<String>) {
        guard names != keep else { return }
        keep = names
        kept = kept.filter { names.contains($0.key) }
        names.forEach(prepare)
    }

    /// The sheet if it is ready; otherwise nil, and it is on its way.
    func sheet(_ name: String) -> CGImage? {
        if let image = kept[name] ?? cache.object(forKey: name as NSString) { return image }
        prepare(name)
        return nil
    }

    func prepare(_ name: String) {
        guard kept[name] == nil, cache.object(forKey: name as NSString) == nil, loading.insert(name).inserted else { return }
        let cell = cell
        queue.addOperation {
            let image = autoreleasepool { Self.load(name, cell: cell) }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard cell == self.cell else { return }     // the size changed meanwhile
                    self.loading.remove(name)
                    guard let image else { return }
                    if self.keep.contains(name) { self.kept[name] = image }
                    else { self.cache.setObject(image, forKey: name as NSString, cost: image.bytesPerRow * image.height) }
                }
            }
        }
    }

    nonisolated static func load(_ name: String, cell: Int) -> CGImage? {
        guard let source = decode(name) else { return nil }
        return cell >= sourceCell ? copy(source, CGRect(x: 0, y: 0, width: source.width, height: source.height), width: source.width, height: source.height)
            : copy(source, CGRect(x: 0, y: 0, width: source.width, height: source.height), width: source.width * cell / sourceCell, height: source.height * cell / sourceCell)
    }

    /// One row of a sheet in full size, for the control panel.
    nonisolated static func row(_ name: String, _ row: Int) -> CGImage? {
        guard let source = decode(name) else { return nil }
        return copy(source, CGRect(x: 0, y: row * sourceCell, width: source.width, height: sourceCell), width: source.width, height: sourceCell)
    }

    nonisolated static func decode(_ name: String) -> CGImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"), let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            NSLog("SetNhi: missing sprite sheet \(name).png")
            return nil
        }
        return image
    }

    /// Draws a part into a bitmap of its own, in the format the screen uses; the big original can go.
    private nonisolated static func copy(_ image: CGImage, _ part: CGRect, width: Int, height: Int) -> CGImage? {
        guard let piece = part.width == CGFloat(image.width) && part.height == CGFloat(image.height) ? image : image.cropping(to: part),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(piece, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }
}

/// Small stills for the control panel: one strip each for robot, corgi and cat.
@MainActor
enum Stills {
    private static var strips: [String: CGImage] = [:]
    private static func still(_ strip: String, _ index: Int) -> CGImage? {
        if strips[strip] == nil { strips[strip] = SheetStore.decode(strip) }
        return strips[strip]?.cropping(to: CGRect(x: index * SheetStore.sourceCell, y: 0, width: SheetStore.sourceCell, height: SheetStore.sourceCell))
    }

    static func of(_ form: RobotForm) -> CGImage? { still("bot_thumbs", RobotForm.allCases.firstIndex(of: form)!) }
    /// In the order of Trick.menu.
    static func of(_ trick: Trick, _ species: Species) -> CGImage? { Trick.menu.firstIndex(of: trick).flatMap { still(species == .cat ? "cat_thumbs" : "thumbs", $0) } }
    static func portrait(_ species: Species) -> CGImage? { still(species == .cat ? "cat_thumbs" : "thumbs", 0) }
    private static func icons(_ strip: String) -> CGImage? { if strips[strip] == nil { strips[strip] = SheetStore.decode(strip) }; return strips[strip] }
    /// Puts an effect icon into a layer.
    static func show(_ kind: FXKind, in layer: CALayer) {
        let image = icons(kind.isExtra ? "fx_more" : "fx"), span = kind.span
        if let image, layer.contents as AnyObject? !== image { layer.contents = image }
        layer.contentsRect = CGRect(x: span.start, y: 0, width: span.width, height: 1)
    }
    static func forget() { strips = strips.filter { $0.key.hasPrefix("fx") } }
}
