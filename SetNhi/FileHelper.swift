import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Makes files dropped on the robot easy to send: photos become lighter copies, everything else a zip.
/// Originals are never touched and nothing is overwritten.
enum FileHelper {
    struct Result { var made: [URL] = []; var before = 0; var after = 0; var problem: String? }

    static func prepare(_ files: [URL]) -> Result {
        var result = Result()
        let images = files.filter(isImage), others = files.filter { !isImage($0) }
        for image in images {
            if let copy = lighten(image) {
                result.made.append(copy)
                result.before += size(image)
                result.after += size(copy)
            } else { result.problem = "Ảnh \(image.lastPathComponent) không nén được" }
        }
        // One archive for each folder the files come from.
        for (folder, group) in Dictionary(grouping: others, by: { $0.deletingLastPathComponent() }) {
            let total = group.reduce(0) { $0 + size($1) }
            let free = (try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage).flatMap { $0 } ?? .max
            guard Int64(total) < free / 2 else { result.problem = "Ổ đĩa không đủ chỗ để nén"; continue }
            if let archive = zip(group, in: folder) {
                result.made.append(archive)
                result.before += total
                result.after += size(archive)
            } else { result.problem = "Không nén được, có thể folder này không cho ghi" }
        }
        return result
    }

    static func summary(_ r: Result) -> String {
        if r.made.isEmpty { return r.problem ?? "Không có gì để nén" }
        let format = { (n: Int) in ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .file) }
        let name = r.made.count == 1 ? r.made[0].lastPathComponent : "\(r.made.count) file"
        return "Xong \(name): \(format(r.before)) còn \(format(r.after))" + (r.problem.map { ". \($0)" } ?? "")
    }

    private static func isImage(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return [UTType.jpeg, .png, .heic, .tiff, .webP, .bmp].contains { type.conforms(to: $0) }
    }

    /// At most 2000 pixels wide or high. PNG stays PNG when it has transparency, the rest becomes JPEG.
    private static func lighten(_ url: URL) -> URL? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                                                          kCGImageSourceThumbnailMaxPixelSize: 2000] as CFDictionary) else { return nil }
        let isClear = ![.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo) && url.pathExtension.lowercased() != "heic"
        let type: UTType = isClear ? .png : .jpeg
        let target = free(url.deletingPathExtension().lastPathComponent + "-nhe", type == .png ? "png" : "jpg", in: url.deletingLastPathComponent())
        guard let output = CGImageDestinationCreateWithURL(target as CFURL, type.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(output, image, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
        return CGImageDestinationFinalize(output) ? target : nil
    }

    private static func zip(_ files: [URL], in folder: URL) -> URL? {
        let name = files.count == 1 ? files[0].deletingPathExtension().lastPathComponent : "\(folder.lastPathComponent)-\(files.count)-file"
        let target = free(name, "zip", in: folder), task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        task.currentDirectoryURL = folder
        // "./" keeps names that start with a dash from being read as options.
        task.arguments = ["-q", "-r", "-y", target.path] + files.map { "./" + $0.lastPathComponent } + ["-x", "*.DS_Store"]
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        do { try task.run() } catch { return nil }
        task.waitUntilExit()
        return task.terminationStatus == 0 ? target : nil
    }

    private static func free(_ name: String, _ ending: String, in folder: URL) -> URL {
        var url = folder.appendingPathComponent("\(name).\(ending)"), n = 2
        while FileManager.default.fileExists(atPath: url.path) { url = folder.appendingPathComponent("\(name)-\(n).\(ending)"); n += 1 }
        return url
    }

    static func size(_ url: URL) -> Int {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) else { return 0 }
        guard isFolder.boolValue else { return (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).flatMap { $0 } ?? 0 }
        let inside = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey])
        var total = 0
        while let file = inside?.nextObject() as? URL { total += (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize).flatMap { $0 } ?? 0 }
        return total
    }
}
