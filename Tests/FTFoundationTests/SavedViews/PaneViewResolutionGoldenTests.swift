// Checks what a pane shows, and where each setting comes from, against the view-resolution golden: the folder's view
// (its own, from above, stopped, changed on screen) over what the pane carries
import FTTestSupport
import Foundation
import Testing

@testable import FTFoundation

struct PaneViewResolutionGoldenTests {
    struct Input: Codable {
        var views: [FolderView]
        var folder: String
        /// The settings changed on screen and not saved: over the folder's view, or a view waiting for Save.
        var unsaved: FolderViewKeeps?
    }

    /// What the pane carries: a value in every setting that no folder view in the golden has.
    static let carried = FolderViewKeeps(
        view: .icons, groupBy: GroupByPreference.none, sort: FolderViewSort(by: .name, direction: .asc),
        foldersFirst: true,
        columns: FolderViewColumns(
            visibility: .defaults, order: OptionalDetailColumnKey.menuOrder, widths: .defaults),
        sizes: ViewSizesKeeps(FolderViewSizes.defaults),
        viewer: .first)

    /// Each setting as "value · source": the folder's view's value where it decides the setting, else the pane's.
    static func output(onScreen: FolderViewOnScreen?) -> [String: String] {
        var keeps = carried
        var sources: [FolderViewSetting: PaneViewResolution.Source] = [:]
        for setting in FolderViewSetting.allCases {
            sources[setting] = PaneViewResolution.source(of: setting, onScreen: onScreen)
            if let onScreen, PaneViewResolution.folderViewDecides(setting, onScreen: onScreen) {
                keeps.take(setting, from: onScreen.shown)
            }
        }
        func value(_ setting: FolderViewSetting) -> String {
            if let preview = setting.previewPart {
                let kept = keeps.sizes[preview.layout]
                switch preview.part {
                case .size: return kept?.size.map { "\($0)" } ?? "?"
                case .captions: return kept?.captions.map { "\($0.caption.rawValue) \($0.place.rawValue)" } ?? "?"
                case .background: return kept?.background?.rawValue ?? "?"
                case .sidecars: return kept?.sidecars?.rawValue ?? "?"
                }
            }
            return switch setting {
            case .view:
                keeps.view.map { view in
                    view.rawValue + (keeps.viewerClosesTo.map { ", closes to \($0.rawValue)" } ?? "")
                } ?? "?"
            case .groupBy: keeps.groupBy?.rawValue ?? "?"
            case .sort: keeps.sort.map { "\($0.by.rawValue) \($0.direction.rawValue)" } ?? "?"
            case .foldersFirst: keeps.foldersFirst.map { "\($0)" } ?? "?"
            case .columns: keeps.columns.map { $0.visibility.kind ? "kind shown" : "kind hidden" } ?? "?"
            case .icons: keeps.sizes.iconSize.map { "\($0)" } ?? "?"
            case .compactList: keeps.sizes.compactListWidth.map { "\($0)" } ?? "?"
            case .viewerBackground: keeps.viewer?.background?.rawValue ?? "?"
            case .viewerSidecars: keeps.viewer?.sidecars?.rawValue ?? "?"
            case .viewerEditing: keeps.viewer?.editing.map { $0 ? "edit" : "read" } ?? "?"
            case .pictureTools: keeps.viewer?.pictureTools?.summary ?? "?"
            case .pointerTool: keeps.viewer?.pointerTool?.rawValue ?? "?"
            case .rawFiles: keeps.viewer?.rawFiles?.summary ?? "?"
            default: "?"
            }
        }
        var result: [String: String] = [:]
        for setting in FolderViewSetting.allCases {
            result[setting.rawValue] = "\(value(setting)) · \(sources[setting]?.rawValue ?? "?")"
        }
        return result
    }

    static func shown(_ input: Input) -> [String: String] {
        let views = FolderViews(input.views)
        var onScreen = views.use(for: input.folder).map(FolderViewOnScreen.init)
        if let unsaved = input.unsaved {
            var changed = onScreen ?? .draft(FolderView(path: input.folder))
            for setting in unsaved.kept { changed.shown.take(setting, from: unsaved) }
            onScreen = changed
        }
        return output(onScreen: onScreen)
    }

    @Test func eachSettingShowsTheValueAndSourceTheGoldenGives() throws {
        let cases: [GoldenCase<Input, [String: String]>] = try GoldenChanges.load(suite: "view-resolution")
        #expect(cases.count == 12)
        Golden.expectMatches(cases) { Self.shown($0) }
    }

    // With no folder's view, every setting is the pane's.
    @Test func everySettingHasExactlyOneSource() {
        let shown = Self.output(onScreen: nil)
        #expect(Set(shown.keys) == Set(FolderViewSetting.allCases.map(\.rawValue)))
        #expect(shown.values.allSatisfy { $0.hasSuffix(" · pane") })
    }
}
