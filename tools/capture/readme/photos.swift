// The demo project's photos for the README: each .jpg in the folder given becomes the picture of that name in the
// folder of photos given second (tools/capture/readme/photos, public-domain pictures: SOURCES.md there says where each
// came from), and its PDF a contact sheet. Each file keeps its date. Run by scripts/readme-screenshots.sh on its copy
// of the project. A .jpg with no picture of its name stops the run.
// The pictures have no camera details of their own, so each copy is given made-up ones (a camera, a lens, an exposure
// and the time it was taken, a few minutes before its date), for the captions, the viewer's info and Date Taken to
// show.
import AppKit
import ImageIO

func contactSheet() -> Data {
    let data = NSMutableData()
    var box = CGRect(x: 0, y: 0, width: 612, height: 792)
    guard let consumer = CGDataConsumer(data: data), let pdf = CGContext(consumer: consumer, mediaBox: &box, nil)
    else { return Data() }
    pdf.beginPDFPage(nil)
    pdf.setFillColor(NSColor(white: 0.14, alpha: 1).cgColor)
    pdf.fill(CGRect(x: 0, y: 500, width: 612, height: 292))
    pdf.setFillColor(NSColor.white.cgColor)
    pdf.fill(CGRect(x: 50, y: 700, width: 300, height: 34))
    pdf.setFillColor(NSColor(white: 0.7, alpha: 1).cgColor)
    pdf.fill(CGRect(x: 50, y: 670, width: 180, height: 12))
    pdf.setFillColor(NSColor(white: 0.85, alpha: 1).cgColor)
    for row in 0..<9 { pdf.fill(CGRect(x: 50, y: 430 - row * 42, width: 512, height: 14)) }
    pdf.endPDFPage()
    pdf.closePDF()
    return data as Data
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let files = try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
func replace(_ name: String, with data: Data?) throws {
    guard let data else { return }
    let file = folder.appendingPathComponent(name)
    let date = try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate]
    try data.write(to: file)
    try FileManager.default.setAttributes([.modificationDate: date as Any], ofItemAtPath: file.path)
}
let pictures = URL(fileURLWithPath: CommandLine.arguments[2])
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

/// The picture in `file`, with the camera details of the `index`th picture, taken a few minutes before `date`. Written
/// as a JPEG again at a high quality: copied as it was, the details' fractions (1/125 s, f/5.6) came out whole numbers.
func withCameraDetails(_ file: URL, index: Int, date: Date) throws -> Data {
    let source = try CGImageSourceCreateWithURL(file as CFURL, nil).orThrow(file)
    let data = NSMutableData()
    let type = try CGImageSourceGetType(source).orThrow(file)
    let destination = try CGImageDestinationCreateWithData(data, type, 1, nil).orThrow(file)
    let taken = date.addingTimeInterval(-Double(7 + index * 3) * 60)
    var properties = cameraDetails(index, taken: taken)
    properties[kCGImageDestinationLossyCompressionQuality] = 0.95
    CGImageDestinationAddImageFromSource(destination, source, 0, properties as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    return data as Data
}

extension Optional {
    func orThrow(_ file: URL) throws -> Wrapped {
        guard let self else { throw CocoaError(.fileReadCorruptFile, userInfo: [NSFilePathErrorKey: file.path]) }
        return self
    }
}

for (index, name) in files.filter({ $0.hasSuffix(".jpg") }).enumerated() {
    let date =
        try FileManager.default.attributesOfItem(atPath: folder.appendingPathComponent(name).path)[
            .modificationDate] as? Date ?? Date()
    try replace(name, with: withCameraDetails(pictures.appendingPathComponent(name), index: index, date: date))
}
for name in files where name.hasSuffix(".pdf") { try replace(name, with: contactSheet()) }
