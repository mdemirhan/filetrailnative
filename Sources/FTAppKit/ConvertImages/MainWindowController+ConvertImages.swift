import AppKit
import FTFileSystem
import FTFoundation

extension MainWindowController {
    /// Starts the conversion the sheet settled; tests swap it to see what was asked.
    static var runConvertImages:
        @MainActor (WindowWriteActions, [String], ImageConversionOptions, String?) async -> Void = {
            actions, paths, options, destination in
            _ = await actions.convertImages(paths, options: options, destination: destination)
        }

    /// Whether a folder takes the new images (`lookAtConvertDestination`); tests swap it.
    static var checkConvertDestination: @Sendable (String, String) async -> ConvertImagesSheet.DestinationProblem? =
        lookAtConvertDestination

    /// Whether a folder takes the new images: there, writable, and not in the Trash, nor a link into it. Read off the
    /// main thread, as a share or a slow disk may take a while to answer.
    static let lookAtConvertDestination: @Sendable (String, String) async -> ConvertImagesSheet.DestinationProblem? = {
        folder, home in
        if Paths.isInsideTrash(folder, homePath: home) { return .inTrash }
        return await BlockingWork.run(qos: .userInitiated) {
            let resolved = FolderIdentity.realPath(folder)
            let resolvedHome = FolderIdentity.realPath(home)
            if resolved != folder, Paths.isInsideTrash(resolved, homePath: resolvedHome) { return .inTrash }
            var isFolder: ObjCBool = false
            guard FileManager.default.fileExists(atPath: folder, isDirectory: &isFolder), isFolder.boolValue else {
                return .gone
            }
            return FileManager.default.isWritableFile(atPath: folder) ? nil : .notWritable
        }
    }

    /// The formats the sheet offers: those this Mac can write. Tests swap it.
    static var writableImageFormats: @MainActor () -> [ImageFormat] = { ImageFormat.writableHere }

    /// Reads what the sheet needs of the pictures; tests swap it.
    static var readImageInfos: @Sendable ([String]) async -> [ImageInfo?] = { await ImageConverter.infos($0) }

    /// The Convert Images sheet, while it is up.
    var convertImagesSheet: ConvertImagesSheetView? {
        dialogs.lazy.compactMap { $0.panel as? ConvertImagesSheetView }.first
    }

    /// Whether the sheet is up: the panes take no keyboard and the list's shortcuts wait.
    var isConvertImagesOpen: Bool { convertImagesSheet != nil }

    /// `openConvertImagesSheet`, every way in: the menus close; a write running is said instead; nothing but images
    /// opens it. The last choices are read as it opens, and the pictures' sizes read meanwhile.
    func openConvertImagesSheet(_ paths: [String]) {
        AppMenuPresenter.shared.close()
        let actions = writeActions
        if let actions, actions.refuseWhileBusy(.operation(.convertImages)) { return }
        guard !paths.isEmpty, paths.allSatisfy({ ImageConversion.isConvertible(name: NodePath.basename($0)) }),
            let window, convertImagesSheet == nil
        else { return }
        sidebarController.model.clearTypeahead()
        let sheetView = ConvertImagesSheetView(
            sheet: ConvertImagesSheet(
                settings: preferences.convertImagesSettings, count: paths.count,
                formats: Self.writableImageFormats()))
        let scrim = DialogScrim(panel: sheetView, placement: .sheet)
        scrim.setAccessibilityIdentifier("convertImages.scrim")
        sheetView.onCancel = { [weak scrim] in scrim?.dismiss() }
        sheetView.onConvert = { [weak self, weak scrim] settings, remembered, destination in
            scrim?.dismiss()
            self?.updatePreferences { $0.convertImagesSettings = remembered }
            self?.startConvertImages(paths, options: settings.options, destination: destination)
        }
        // The folder panel opens at the other pane's folder, where one shows, else the first picture's.
        let start = otherPaneFolderForConvert ?? paths.first.map(NodePath.dirname)
        sheetView.chooseFolder = { [weak window] in await Self.pickDirectory(start, window) }
        let home = trashHomePath
        let check = Self.checkConvertDestination
        sheetView.checkFolder = { folder in await check(folder, home) }
        scrim.present(in: window)
        sheetView.takeKeyboard()
        let read = Self.readImageInfos
        Task { [weak sheetView] in
            let infos = await read(paths)
            sheetView?.read(infos)
        }
    }

    /// A write started meanwhile is said, and the sheet stays closed.
    func startConvertImages(_ paths: [String], options: ImageConversionOptions, destination: String? = nil) {
        guard let actions = writeActions else { return }
        if actions.refuseWhileBusy(.operation(.convertImages)) { return }
        let run = Self.runConvertImages
        Task { await run(actions, paths, options, destination) }
    }

    /// The folder the other pane shows, where there are two and it shows one (not search results).
    private var otherPaneFolderForConvert: String? {
        guard showsTwoPanes, let other = panes.first(where: { $0 !== activePane }), other.searchRootPath == nil,
            !other.shownFolderPath.isEmpty
        else { return nil }
        return other.shownFolderPath
    }
}
