// The demo project's photos for the README: each .jpg in the folder given becomes the picture of that name in the
// folder of photos given second (tools/capture/readme/photos, public-domain pictures: SOURCES.md there says where each
// came from), and its PDF a real photographic contact sheet built from those pictures. Each file keeps its date. Run by
// scripts/readme-screenshots.sh on its copy of the project. A .jpg with no picture of its name stops the run.
// The pictures have no camera details of their own, so each copy is given made-up ones (a camera, a lens, an exposure
// and the time it was taken, a few minutes before its date), for the captions, the viewer's info and Date Taken to
// show.
//
// Extra modes used by scripts/readme-screenshots.sh for individual scenes:
//   --burst <dest-folder> <src-folder>   copy every .jpg in <src-folder> into <dest-folder> with consecutive-second EXIF
//   --tag <tag-name> <file...>           attach a macOS Finder tag to each given file
import AppKit
import ImageIO

func contactSheet(from pictures: URL, names: [String]) -> Data {
    let data = NSMutableData()
    var box = CGRect(x: 0, y: 0, width: 612, height: 792)
    guard let consumer = CGDataConsumer(data: data), let pdf = CGContext(consumer: consumer, mediaBox: &box, nil)
    else { return Data() }
    pdf.beginPDFPage(nil)

    // Warm white paper background
    pdf.setFillColor(NSColor(white: 0.985, alpha: 1).cgColor)
    pdf.fill(box)

    let graphics = NSGraphicsContext(cgContext: pdf, flipped: false)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = graphics

    // Header bar
    let titleAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 15, weight: .semibold),
        .foregroundColor: NSColor(white: 0.14, alpha: 1),
    ]
    let subAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 10, weight: .regular),
        .foregroundColor: NSColor(white: 0.45, alpha: 1),
    ]
    ("LIGHTHOUSE" as NSString).draw(at: NSPoint(x: 44, y: 742), withAttributes: titleAttrs)
    let subtitle = "Field Photos · Contact Sheet" as NSString
    let subSize = subtitle.size(withAttributes: subAttrs)
    subtitle.draw(at: NSPoint(x: 612 - 44 - subSize.width, y: 745), withAttributes: subAttrs)

    pdf.setStrokeColor(NSColor(white: 0.84, alpha: 1).cgColor)
    pdf.setLineWidth(0.75)
    pdf.move(to: CGPoint(x: 44, y: 730))
    pdf.addLine(to: CGPoint(x: 568, y: 730))
    pdf.strokePath()

    // 3 columns x 4 rows of real thumbnails from tools/capture/readme/photos
    let cols = 3
    let rows = 4
    let marginX: CGFloat = 44
    let topY: CGFloat = 710
    let gapX: CGFloat = 18
    let gapY: CGFloat = 22
    let cellW: CGFloat = (612 - marginX * 2 - gapX * CGFloat(cols - 1)) / CGFloat(cols)
    let imgH: CGFloat = 114
    let labelH: CGFloat = 18

    let captionStyle = NSMutableParagraphStyle()
    captionStyle.alignment = .center
    captionStyle.lineBreakMode = .byTruncatingTail
    let captionAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 8.5, weight: .medium),
        .foregroundColor: NSColor(white: 0.30, alpha: 1),
        .paragraphStyle: captionStyle,
    ]

    for (idx, name) in names.prefix(cols * rows).enumerated() {
        let col = idx % cols
        let row = idx / cols
        let x = marginX + CGFloat(col) * (cellW + gapX)
        let imgBottomY = topY - CGFloat(row + 1) * imgH - CGFloat(row) * (labelH + gapY)
        let frame = CGRect(x: x, y: imgBottomY, width: cellW, height: imgH)

        // Subtle matte card behind each photo
        pdf.setFillColor(NSColor(white: 0.94, alpha: 1).cgColor)
        pdf.fill(frame)

        let url = pictures.appendingPathComponent(name)
        if let src = CGImageSourceCreateWithURL(url as CFURL, nil),
            let cg = CGImageSourceCreateThumbnailAtIndex(
                src, 0,
                [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceThumbnailMaxPixelSize: 480,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                ] as CFDictionary)
        {
            let iw = CGFloat(cg.width)
            let ih = CGFloat(cg.height)
            let scale = min(frame.width / iw, frame.height / ih)
            let dw = iw * scale
            let dh = ih * scale
            let dest = CGRect(
                x: frame.midX - dw / 2,
                y: frame.midY - dh / 2,
                width: dw,
                height: dh
            )
            pdf.draw(cg, in: dest)
        }

        pdf.setStrokeColor(NSColor(white: 0.80, alpha: 1).cgColor)
        pdf.setLineWidth(0.5)
        pdf.stroke(frame)

        let stem = (name as NSString).deletingPathExtension as NSString
        stem.draw(in: CGRect(x: x, y: imgBottomY - labelH + 3, width: cellW, height: 13), withAttributes: captionAttrs)
    }

    // Footer
    let footStyle = NSMutableParagraphStyle()
    footStyle.alignment = .center
    let footAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 8.5, weight: .regular),
        .foregroundColor: NSColor(white: 0.55, alpha: 1),
        .paragraphStyle: footStyle,
    ]
    ("Page 1 of 1" as NSString).draw(in: CGRect(x: 44, y: 28, width: 524, height: 14), withAttributes: footAttrs)

    NSGraphicsContext.restoreGraphicsState()
    pdf.endPDFPage()
    pdf.closePDF()
    return data as Data
}

/// The made-up camera details of the `index`th picture, taken at `taken`.
func cameraDetails(_ index: Int, taken: Date) -> [CFString: Any] {
    let cameras = [
        ("FUJIFILM", "X-T5", "XF16-55mmF2.8 R LM WR"), ("SONY", "ILCE-7M4", "FE 24-70mm F2.8 GM II"),
        ("Canon", "Canon EOS R6m2", "RF24-105mm F4 L IS USM"),
        ("NIKON CORPORATION", "NIKON Z 6_3", "NIKKOR Z 24-120mm f/4 S"),
    ]
    let exposures: [(time: Double, fNumber: Double, iso: Int, focal: Double)] = [
        (1.0 / 250, 8, 100, 24), (1.0 / 125, 5.6, 200, 35), (1.0 / 500, 11, 100, 50), (1.0 / 60, 4, 800, 28),
        (1.0 / 1000, 8, 160, 70), (1.0 / 30, 2.8, 1600, 24), (1.0 / 320, 9, 125, 40),
    ]
    let camera = cameras[index % cameras.count]
    let exposure = exposures[index % exposures.count]
    return exifProperties(camera: camera, exposure: exposure, taken: taken)
}

func exifProperties(
    camera: (String, String, String),
    exposure: (time: Double, fNumber: Double, iso: Int, focal: Double),
    taken: Date
) -> [CFString: Any] {
    let stamp = DateFormatter()
    stamp.locale = Locale(identifier: "en_US_POSIX")
    stamp.dateFormat = "yyyy:MM:dd HH:mm:ss"
    let when = stamp.string(from: taken)
    return [
        kCGImagePropertyTIFFDictionary: [
            kCGImagePropertyTIFFMake: camera.0, kCGImagePropertyTIFFModel: camera.1,
            kCGImagePropertyTIFFDateTime: when,
        ],
        kCGImagePropertyExifDictionary: [
            kCGImagePropertyExifExposureTime: exposure.time, kCGImagePropertyExifFNumber: exposure.fNumber,
            kCGImagePropertyExifISOSpeedRatings: [exposure.iso], kCGImagePropertyExifFocalLength: exposure.focal,
            kCGImagePropertyExifLensModel: camera.2, kCGImagePropertyExifDateTimeOriginal: when,
            kCGImagePropertyExifDateTimeDigitized: when, kCGImagePropertyExifExposureProgram: 3,
        ],
    ]
}

/// The picture in `file`, written with the given EXIF/TIFF properties at high quality.
func withProperties(_ file: URL, properties base: [CFString: Any]) throws -> Data {
    let source = try CGImageSourceCreateWithURL(file as CFURL, nil).orThrow(file)
    let data = NSMutableData()
    let type = try CGImageSourceGetType(source).orThrow(file)
    let destination = try CGImageDestinationCreateWithData(data, type, 1, nil).orThrow(file)
    var properties = base
    properties[kCGImageDestinationLossyCompressionQuality] = 0.95
    CGImageDestinationAddImageFromSource(destination, source, 0, properties as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    return data as Data
}

/// The picture in `file`, with the camera details of the `index`th picture, taken a few minutes before `date`. Written
/// as a JPEG again at a high quality: copied as it was, the details' fractions (1/125 s, f/5.6) came out whole numbers.
func withCameraDetails(_ file: URL, index: Int, date: Date) throws -> Data {
    let taken = date.addingTimeInterval(-Double(7 + index * 3) * 60)
    return try withProperties(file, properties: cameraDetails(index, taken: taken))
}

extension Optional {
    func orThrow(_ file: URL) throws -> Wrapped {
        guard let self else { throw CocoaError(.fileReadCorruptFile, userInfo: [NSFilePathErrorKey: file.path]) }
        return self
    }
}

let args = Array(CommandLine.arguments.dropFirst())
if args.first == "--tag" {
    let tagName = args[1]
    for path in args.dropFirst(2) {
        let url = URL(fileURLWithPath: path)
        var existing = (try? url.resourceValues(forKeys: [.tagNamesKey]).tagNames) ?? []
        if !existing.contains(tagName) { existing.append(tagName) }
        try (url as NSURL).setResourceValue(existing, forKey: .tagNamesKey)
    }
} else if args.first == "--clear-tags" {
    for path in args.dropFirst(1) {
        let url = URL(fileURLWithPath: path)
        try (url as NSURL).setResourceValue([] as [String], forKey: .tagNamesKey)
    }
} else if args.first == "--burst" {
    let dest = URL(fileURLWithPath: args[1])
    let src = URL(fileURLWithPath: args[2])
    try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
    let names = try FileManager.default.contentsOfDirectory(atPath: src.path)
        .filter { $0.hasSuffix(".jpg") }.sorted()
    let baseDate = ISO8601DateFormatter().date(from: "2026-09-24T18:14:22Z") ?? Date()
    let camera = ("SONY", "ILCE-7M4", "FE 24-70mm F2.8 GM II")
    let shutters = [1.0 / 640, 1.0 / 800, 1.0 / 640, 1.0 / 500]
    for (index, name) in names.enumerated() {
        let taken = baseDate.addingTimeInterval(Double(index))
        let exposure = (time: shutters[index % shutters.count], fNumber: 8.0, iso: 100, focal: 50.0)
        let data = try withProperties(
            src.appendingPathComponent(name),
            properties: exifProperties(camera: camera, exposure: exposure, taken: taken)
        )
        let target = dest.appendingPathComponent(name)
        try data.write(to: target)
        try FileManager.default.setAttributes([.modificationDate: taken], ofItemAtPath: target.path)
    }
} else {
    let folder = URL(fileURLWithPath: args[0])
    let pictures = URL(fileURLWithPath: args[1])
    let files = try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    func replace(_ name: String, with data: Data?) throws {
        guard let data else { return }
        let file = folder.appendingPathComponent(name)
        let date = try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate]
        try data.write(to: file)
        try FileManager.default.setAttributes([.modificationDate: date as Any], ofItemAtPath: file.path)
    }
    let jpgs = files.filter { $0.hasSuffix(".jpg") }
    for (index, name) in jpgs.enumerated() {
        let date =
            try FileManager.default.attributesOfItem(atPath: folder.appendingPathComponent(name).path)[
                .modificationDate] as? Date ?? Date()
        try replace(name, with: withCameraDetails(pictures.appendingPathComponent(name), index: index, date: date))
    }
    for name in files where name.hasSuffix(".pdf") {
        try replace(name, with: contactSheet(from: pictures, names: jpgs))
    }
}
