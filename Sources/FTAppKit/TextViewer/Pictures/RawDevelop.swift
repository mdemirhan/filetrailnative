// How a RAW is rendered: as macOS renders it, with the edits another app saved for it, or auto-adjusted
import CoreImage
import FTFileSystem
import FTFoundation

/// What a RAW's rendering applies over macOS's own: the edits Lightroom or Capture One saved for it, or Core Image's
/// auto adjustment of it, or nothing. Worked out once, as the picture at the screen's size is rendered, and kept with
/// the file's pictures (`PictureVersions.develop`): the part shown at 100% and the whole are rendered with the same,
/// so zooming in shows the picture zoomed, never another one.
struct RawDevelop: @unchecked Sendable {
    /// The saved edits applied, where there are some.
    let edits: FoundEdits?
    /// The auto adjustment applied, where it is.
    let auto: AutoAdjustment?
    /// The tables the edits map the picture's tones and colors through, made once.
    private let toneData: Data?
    private let colorData: Data?

    /// The cube's size: 33 on each side, as fine as Core Image's own looks are.
    static let colorDimension = 33

    /// Nothing applied.
    static let plain = RawDevelop(edits: nil, auto: nil)

    init(edits: FoundEdits?, auto: AutoAdjustment?) {
        self.edits = edits
        self.auto = auto
        if let saved = edits?.edits, saved.changesTones {
            let tables = saved.toneTables(count: 256)
            let interleaved = zip(zip(tables.red, tables.green), tables.blue).flatMap {
                [Float($0.0), Float($0.1), Float($1)]
            }
            toneData = interleaved.withUnsafeBufferPointer { Data(buffer: $0) }
        } else {
            toneData = nil
        }
        if let saved = edits?.edits, saved.changesColors {
            colorData = saved.colorTable(dimension: Self.colorDimension).withUnsafeBufferPointer { Data(buffer: $0) }
        } else {
            colorData = nil
        }
    }

    /// What the bar's badge says was applied.
    var applied: RawApplied {
        if let edits { return .edits(edits.edits.app) }
        return auto == nil ? .nothing : .auto
    }

    /// Whether a rendering applies anything.
    var isPlain: Bool { edits == nil && auto == nil }

    /// The saved edits for `adjustments` of the RAW at `path`, read off the main thread: nil where Use Saved Edits is
    /// off or none are found.
    static func savedEdits(ofPicture path: String, for adjustments: RawAdjustments) -> FoundEdits? {
        adjustments.savedEdits ? SavedEditsLookup.edits(ofPicture: path) : nil
    }

    /// What the RAW at `path` rendered for `adjustments` applies, worked out where no rendering of it says so: its
    /// saved edits looked for, or, with none applied and Auto-Adjust on, the adjustment found in it rendered
    /// `longestSide` long, as the loader renders it for the screen. Off the main thread.
    static func workedOut(
        ofPicture path: String, header: PictureHeader, adjustments: RawAdjustments, longestSide: Int
    ) -> RawDevelop {
        let edits = savedEdits(ofPicture: path, for: adjustments)
        guard edits == nil, adjustments.autoAdjust else { return RawDevelop(edits: edits, auto: nil) }
        return PictureReader.developed(
            DiskPath(path).url(isDirectory: false), header: header, longestSide: longestSide, hdr: false, edits: nil,
            autoAdjust: true
        ).develop
    }

    // MARK: Rendering

    /// Sets what the RAW filter itself applies: the exposure, the white balance, sharpening and noise reduction.
    /// Before its output is read.
    func prepare(_ filter: CIRAWFilter) {
        guard let saved = edits?.edits else { return }
        if saved.exposure != 0 { filter.exposure += Float(saved.exposure) }
        if case .temperature(let kelvin, let tint) = saved.whiteBalance {
            filter.neutralTemperature = Float(kelvin)
            filter.neutralTint = Float(tint)
        }
        func relative(_ amount: Float, _ change: Double) -> Float {
            let first = Double(amount)
            let next = change >= 0 ? first + (1 - first) * change : first * (1 + change)
            return Float(min(max(next, 0), 1))
        }
        if saved.sharpening != 0, filter.isSharpnessSupported {
            filter.sharpnessAmount = relative(filter.sharpnessAmount, saved.sharpening)
        }
        if saved.luminanceNoiseReduction != 0, filter.isLuminanceNoiseReductionSupported {
            filter.luminanceNoiseReductionAmount = relative(
                filter.luminanceNoiseReductionAmount, saved.luminanceNoiseReduction)
        }
        if saved.colorNoiseReduction != 0, filter.isColorNoiseReductionSupported {
            filter.colorNoiseReductionAmount = relative(filter.colorNoiseReductionAmount, saved.colorNoiseReduction)
        }
    }

    /// `image`, the RAW filter's output, with what is applied after the filter: the edits' tone, local contrast, color
    /// and vignette, or the auto adjustment. `scale` is the share of the picture's pixels it was rendered at, and
    /// `longestSide` the picture's longest side at all its pixels, so an adjustment that looks around each pixel
    /// covers the same part of the picture at any size.
    func apply(to image: CIImage, scale: CGFloat, longestSide: CGFloat) -> CIImage {
        if let saved = edits?.edits { return applyEdits(saved, to: image, scale: scale, longestSide: longestSide) }
        if let auto { return auto.apply(to: image) }
        return image
    }

    private func applyEdits(_ saved: SavedEdits, to image: CIImage, scale: CGFloat, longestSide: CGFloat) -> CIImage {
        let extent = image.extent
        var output = image
        // Capture One's white balance, against the camera's, and its Color Balance over every tone: gains of the
        // channels in the working space, which is linear.
        var gains = (red: saved.balance.red, green: saved.balance.green, blue: saved.balance.blue)
        if case .gains(let red, let blue) = saved.whiteBalance {
            gains.red *= red
            gains.blue *= blue
        }
        if gains != (1, 1, 1) {
            output = output.applyingFilter(
                "CIColorMatrix",
                parameters: [
                    "inputRVector": CIVector(x: gains.red, y: 0, z: 0, w: 0),
                    "inputGVector": CIVector(x: 0, y: gains.green, z: 0, w: 0),
                    "inputBVector": CIVector(x: 0, y: 0, z: gains.blue, w: 0),
                ])
        }
        // A pixel's surroundings, at the picture's own scale.
        let pixels = longestSide * scale
        if saved.highlights < 0 || saved.shadows != 0 {
            output = output.applyingFilter(
                "CIHighlightShadowAdjust",
                parameters: [
                    "inputHighlightAmount": 1 + 0.75 * min(saved.highlights, 0),
                    "inputShadowAmount": 0.8 * saved.shadows, "inputRadius": 0.008 * pixels,
                ])
        }
        if let toneData {
            output = output.applyingFilter(
                "CIColorCurves",
                parameters: [
                    "inputCurvesData": toneData, "inputCurvesDomain": CIVector(x: 0, y: 1),
                    "inputColorSpace": Self.tablesSpace,
                ])
        }
        if saved.texture != 0 {
            output = Self.localContrast(output, radius: 0.0015 * pixels, intensity: 0.6 * saved.texture)
        }
        if saved.clarity != 0 {
            output = Self.localContrast(output, radius: 0.01 * pixels, intensity: 0.5 * saved.clarity)
        }
        if saved.vibrance != 0 {
            output = output.applyingFilter("CIVibrance", parameters: ["inputAmount": saved.vibrance])
        }
        if saved.saturation != 0 {
            output = output.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1 + saved.saturation])
        }
        if let colorData {
            output = output.applyingFilter(
                "CIColorCubeWithColorSpace",
                parameters: [
                    "inputCubeDimension": Self.colorDimension, "inputCubeData": colorData,
                    "inputColorSpace": Self.tablesSpace,
                ])
        }
        if saved.vignette != 0 {
            output = output.applyingFilter(
                "CIVignetteEffect",
                parameters: [
                    kCIInputCenterKey: CIVector(x: extent.midX, y: extent.midY),
                    kCIInputRadiusKey: hypot(extent.width, extent.height) * 0.5,
                    kCIInputIntensityKey: -saved.vignette, "inputFalloff": 0.5,
                ])
        }
        return output.cropped(to: extent)
    }

    /// Local contrast at `radius`: more where `intensity` is positive, softened where negative. The picture's edges
    /// carry on past it so none darkens.
    private static func localContrast(_ image: CIImage, radius: CGFloat, intensity: Double) -> CIImage {
        guard radius >= 0.5 else { return image }
        return image.clampedToExtent()
            .applyingFilter("CIUnsharpMask", parameters: [kCIInputRadiusKey: radius, kCIInputIntensityKey: intensity])
            .cropped(to: image.extent)
    }

    /// The space the tables are made in: gamma-encoded, as the apps' curves and HSL work.
    private static let tablesSpace = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
}

/// What a RAW shown was rendered with, as the bar's badge says it.
enum RawApplied: Equatable {
    case nothing
    case edits(SavedEdits.App)
    case auto
}

/// Core Image's auto adjustment of a picture: its filters and their values, worked out once from the picture rendered
/// at the screen's size and applied the same way to its part shown at 100% and to its whole.
struct AutoAdjustment: @unchecked Sendable {
    /// Each filter's name and the values it was given, the image apart.
    let filters: [(name: String, parameters: [String: Any])]

    /// The adjustment Core Image works out for `image`, with its faces looked for (their skin is balanced), and no
    /// red-eye fix; nil where it finds nothing to adjust.
    static func analyzing(_ image: CIImage) -> AutoAdjustment? {
        let found = image.autoAdjustmentFilters(options: [.redEye: false])
        let filters = found.map { filter in
            (
                name: filter.name,
                parameters: Dictionary(
                    uniqueKeysWithValues: filter.inputKeys.filter { $0 != kCIInputImageKey }.compactMap { key in
                        filter.value(forKey: key).map { (key, $0) }
                    })
            )
        }
        return filters.isEmpty ? nil : AutoAdjustment(filters: filters)
    }

    func apply(to image: CIImage) -> CIImage {
        filters.reduce(image) { image, filter in image.applyingFilter(filter.name, parameters: filter.parameters) }
            .cropped(to: image.extent)
    }
}
