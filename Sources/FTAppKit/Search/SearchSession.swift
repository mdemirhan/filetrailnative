// One tab's search session (query, scope, options, sort, results, both selections, job and cursor), and the polling
// of background searches
import FTFileSystem
import FTFoundation
import Foundation

extension SearchResultItem: ListFilterSearchResult, SearchRefinementItem {}

/// What a session needs of its tab: the folder open there, whether it shows hidden files, the folder list's selection,
/// and the list to apply a selection to.
@MainActor
protocol SearchSessionHost: AnyObject {
    /// The folder open in the tab (`currentPath`).
    var searchCurrentPath: String { get }
    /// Whether the file list shows hidden files: search includes them exactly then.
    var searchIncludeHidden: Bool { get }
    /// The paths of the folder's entries, to clean a selection against when the folder list comes back.
    var searchFolderEntryPaths: [String] { get }
    /// What is typed in the results' filter while they show, and the mode it matches in.
    var searchResultsFilter: String { get }
    var searchResultsFilterMode: NameMatchMode { get }
    /// Where the results are scrolled while they show.
    var searchResultsScroll: (top: Double, left: Double)? { get }
    /// The results come back as they were left: narrowed by `filter` in `mode`, scrolled to `scroll`.
    func restoreSearchResultsView(filter: String, mode: NameMatchMode, scroll: (top: Double, left: Double)?)
    /// The session changed: the tab shows it again.
    func searchSessionChanged(_ change: SearchSession.Change)
    /// The selection of the list now on screen (the results, or the folder).
    func applySearchSelection(_ selection: ContentSelection)
    /// The keyboard goes to the results (the content pane's list).
    func focusContentPaneForSearch()
}

/// One tab's search. Only what the tab needs to show it is published; the rest is the controller's own bookkeeping.
/// While its tab is in the background the session keeps its search going, asking about it once a second.
@MainActor
final class SearchSession {
    /// What changed, for the tab to show it again.
    struct Change: OptionSet {
        let rawValue: Int
        /// The results shown: the found results, the committed query, the sort, the root.
        static let results = Change(rawValue: 1 << 0)
        /// Status, error, truncation.
        static let status = Change(rawValue: 1 << 1)
        /// Search mode began or ended.
        static let visibility = Change(rawValue: 1 << 2)
        /// The field's text.
        static let draft = Change(rawValue: 1 << 3)
        /// The five options.
        static let options = Change(rawValue: 1 << 4)
        static let all: Change = [.results, .status, .visibility, .draft, .options]
    }

    weak var host: (any SearchSessionHost)?
    /// What the searches run on, and the timers of typing and polling (a test puts its own in).
    var engine: any SearchEngine
    var timers: any TimerScheduling

    // MARK: Published state

    private(set) var draftQuery = ""
    private(set) var committedQuery = ""
    /// What the walk running or done was asked of an item besides its name: the condition words of its text
    /// (`SearchQuery`).
    private(set) var conditions: [SearchCondition] = []
    /// How many items the running search's conditions have read beyond their folder's entry.
    private(set) var itemsRead = 0
    /// The text the running or finished walk was started with.
    private(set) var baseQuery = ""
    private(set) var rootPath = ""
    /// The folder the search was started from.
    private(set) var originPath = ""
    private(set) var patternMode: SearchPatternModePreference
    private(set) var matchScope: SearchMatchScopePreference
    private(set) var recursive: Bool
    private(set) var skipGitFolders: Bool
    private(set) var sortBy: SearchResultsSortByPreference
    private(set) var sortDirection: SortDirectionPreference
    private(set) var resultsVisible = false
    /// As the walk found them, in arrival order.
    private(set) var results: [SearchResultItem] = []
    /// Where the search stands; nil before one has run, and once it is cleared.
    private(set) var status: SearchJobStatus?
    private(set) var error: String?
    /// Started by typing: a pattern that does not parse yet is not shown as a failure.
    private(set) var startedLive = false
    private(set) var truncated = false
    /// A write that acted on the results put something inside the folder searched, which they don't list: they may
    /// be missing it until the search runs again.
    private(set) var mayBeMissingItems = false

    // MARK: Bookkeeping

    private(set) var jobID: String?
    private(set) var cursor = 0
    /// Where the next look takes what was found beside the results from.
    private(set) var companionCursor = 0
    /// What was found beside the results (`SearchUpdate.companions`): kept with them, so the sidecars fold into their
    /// pictures, also when Show Last Search Results brings them back.
    private(set) var resultCompanions: [SearchResultItem] = [] {
        didSet { if resultCompanions.isEmpty { companionPaths = [] } }
    }
    /// Whether the disk searched tells names apart by case (`SearchUpdate.caseSensitive`), which the results' sidecars
    /// are paired by; as Macs' disks are, not, until the search says.
    private(set) var resultsCaseSensitive = false
    /// The paths of `resultCompanions`, kept with them, so a poll's are checked against them without making a set.
    private var companionPaths = Set<DiskPath>()
    /// The folders whose results' sidecars are paired: those the walk listed to their end, less what writes put there
    /// since (`ResultsSidecarFolders`).
    private(set) var sidecarFolders = ResultsSidecarFolders()
    /// How a folder of results is listed again after a write put names into it, off the main thread (a test gives its
    /// own).
    var listFolder: @Sendable (String) throws -> [DirectoryRecord] = { try NativeFileSystem().readDirectory($0) }
    /// Results kept from the previous search because they also match the new one; the new search finds them again,
    /// and they are not listed twice.
    private var keptResultPaths: Set<DiskPath> = []
    /// The results were put away while the search ran: it runs again when they are shown.
    private(set) var interrupted = false
    /// The hidden-files setting the results were found with.
    private var searchedHidden: Bool
    /// The options the results on screen were found with: automation's `applyDefaults` changes the options without
    /// searching again, and results found with others are then neither narrowed by more typing nor kept by the next
    /// search.
    private var searchedOptions: SearchOptions?
    /// The folder list's selection, for when the search closes.
    private(set) var browseSelection = ContentSelection.empty
    /// The results' selection, for when they are shown again.
    private(set) var cachedSearchSelection = ContentSelection.empty
    /// What the results' filter held when they were put away, and where they were scrolled: both come back with them.
    private(set) var cachedFilter = ""
    private(set) var cachedFilterMode = NameMatchMode.fuzzy
    private(set) var cachedScroll: (top: Double, left: Double)?
    /// Answers from searches that are no longer the one on screen are dropped by this counter.
    private(set) var sessionCounter = 0
    /// How many searches were started: the results on screen are of the last, and what was read for an earlier run's
    /// results is not theirs.
    private(set) var runNumber = 0
    /// The place in the tab's history the results were left from by opening a folder: Back and
    /// Forward bring them back there.
    private(set) var returnPlace: NavigationHistory.Place?
    private var liveTimer: TimerToken?
    /// The text the live-search timer waits to search for.
    private(set) var pendingLiveQuery: String?
    private var pollTimer: TimerToken?
    /// The tab is in the background: its search is asked about once a second, and typing waits for it to come back.
    private(set) var isBackground = false
    /// Return asked for the first result to be selected once the search has finished.
    var selectFirstResultWhenDone = false

    init(
        preferences: AppPreferences, includeHidden: Bool, engine: any SearchEngine = SearchRuntime.shared,
        timers: any TimerScheduling = TaskTimerScheduler()
    ) {
        self.engine = engine
        self.timers = timers
        patternMode = preferences.searchPatternMode
        matchScope = preferences.searchMatchScope
        recursive = preferences.searchRecursive
        skipGitFolders = preferences.searchSkipGitFolders
        sortBy = preferences.searchResultsSortBy
        sortDirection = preferences.searchResultsSortDirection
        searchedHidden = includeHidden
    }

    // MARK: What the tab shows

    /// `hasCachedSearch`: a committed search exists, shown or not: text, conditions, or both.
    var hasCachedSearch: Bool { !SearchTiming.trimmed(committedQuery).isEmpty }
    /// Whether the tab is searching: a committed search, with its results on screen.
    var isSearchMode: Bool { resultsVisible && hasCachedSearch }
    var isRunning: Bool { status == .running }

    /// What the walk found, narrowed to the committed text when it has grown since the walk began, in the chosen order.
    var shownResults: [SearchResultItem] {
        if let cache = shownCache, cache.version == resultsVersion { return cache.items }
        let shown = baseQuery == committedQuery ? sortedResults() : refinedResults()
        shownCache = (resultsVersion, shown)
        return shown
    }

    private(set) var resultsVersion = 0
    private var shownCache: (version: Int, items: [SearchResultItem])?
    /// What the committed text kept of the results, in order, and what it was judged for: the text, the results (their
    /// generation and how many had come), the order and the scope.
    private var refinedCache: Refined?
    /// The names (or paths) beyond ASCII the committed text was judged against, folded once for all its keystrokes:
    /// room for every result and those a search kept from the one before.
    private let foldedNames = FoldedNameCache(limit: SearchLimits.resultLimit * 2)

    private struct Refined {
        var query: String
        var generation: Int
        var count: Int
        var sortBy: SearchResultsSortByPreference
        var direction: SortDirectionPreference
        var scope: SearchMatchScope
        var items: [SearchResultItem]
    }

    /// The results the committed text keeps, when it has grown since the walk began, in the chosen order. A result is
    /// judged once for a text: those that came since are judged and merged in, and text that grew again judges only
    /// what the shorter text kept. Narrowing keeps the order, so this is the list sorting the narrowed results gives.
    private func refinedResults() -> [SearchResultItem] {
        let scope = refinementScope
        let query = SearchQuery(committedQuery).text
        if let cache = refinedCache, cache.generation == resultsGeneration, cache.count <= results.count,
            cache.sortBy == sortBy, cache.direction == sortDirection, cache.scope == scope,
            cache.query == query || SearchRefinement.isNarrower(base: cache.query, next: query)
        {
            let kept =
                cache.query == query
                ? cache.items
                : SearchRefinement.matching(cache.items, query: query, scope: scope, cache: foldedNames)
            let added = SearchRefinement.matching(
                Array(results[cache.count...]), query: query, scope: scope, cache: foldedNames)
            let items =
                added.isEmpty
                ? kept
                : SearchResults.merge(
                    kept, SearchResults.sort(added, by: sortBy, direction: sortDirection), by: sortBy,
                    direction: sortDirection)
            refinedCache = Refined(
                query: query, generation: resultsGeneration, count: results.count, sortBy: sortBy,
                direction: sortDirection, scope: scope, items: items)
            return items
        }
        let items = SearchRefinement.matching(sortedResults(), query: query, scope: scope, cache: foldedNames)
        refinedCache = Refined(
            query: query, generation: resultsGeneration, count: results.count, sortBy: sortBy,
            direction: sortDirection, scope: scope, items: items)
        return items
    }

    /// Bumped when the results are replaced rather than added to.
    private var resultsGeneration = 0
    private var sortedCache:
        (
            generation: Int, count: Int, sortBy: SearchResultsSortByPreference, direction: SortDirectionPreference,
            items: [SearchResultItem]
        )?

    /// Every result in the chosen order. Results stream in: a new batch is sorted on its own and merged in, which
    /// gives the order a sort of them all would (equal results keep the order they came in).
    private func sortedResults() -> [SearchResultItem] {
        if let cache = sortedCache, cache.generation == resultsGeneration, cache.sortBy == sortBy,
            cache.direction == sortDirection, cache.count <= results.count
        {
            if cache.count == results.count { return cache.items }
            let added = SearchResults.sort(Array(results[cache.count...]), by: sortBy, direction: sortDirection)
            let merged = SearchResults.merge(cache.items, added, by: sortBy, direction: sortDirection)
            sortedCache = (resultsGeneration, results.count, sortBy, sortDirection, merged)
            return merged
        }
        let sorted = SearchResults.sort(results, by: sortBy, direction: sortDirection)
        sortedCache = (resultsGeneration, results.count, sortBy, sortDirection, sorted)
        return sorted
    }

    private var refinementScope: SearchMatchScope { matchScope == .path ? .path : .name }

    /// `errorIsQuiet`: a pattern being typed that does not parse yet.
    var errorIsQuiet: Bool { startedLive && patternMode != .text }

    /// What a search matched in names, to mark it.
    var highlightPattern: HighlightPattern? {
        if let cache = highlightCache, cache.key == highlightKey { return cache.pattern }
        let pattern = SearchResults.highlightPattern(
            query: SearchQuery(committedQuery).text, patternMode: patternMode, matchScope: matchScope)
        highlightCache = (highlightKey, pattern)
        return pattern
    }

    private var highlightKey: String { "\(patternMode.rawValue)\0\(matchScope.rawValue)\0\(committedQuery)" }
    private var highlightCache: (key: String, pattern: HighlightPattern?)?

    private func resultsChanged() {
        resultsVersion += 1
    }

    // MARK: Selection

    /// The selection of the list on screen changed: it is the results' while they show, the folder's otherwise.
    func noteSelection(_ selection: ContentSelection) {
        if isSearchMode {
            cachedSearchSelection = selection
        } else {
            browseSelection = selection
        }
    }

    // MARK: Showing and hiding

    /// Brings a cached search back, with its query in the field. From the field, only in
    /// the folder it was made from.
    /// Whether the field taking the keyboard brings the cached search back: one made from the folder on screen.
    var cachedSearchComesBackFromField: Bool { hasCachedSearch && originPath == host?.searchCurrentPath }

    func showCachedResults(focusPane: Bool = false, fromField: Bool = false) {
        guard hasCachedSearch, let host else { return }
        if fromField, originPath != host.searchCurrentPath { return }
        // With the results on screen the field holds what was typed since, a condition's word not finished among
        // it: coming back to the field keeps it. Results brought back come with the text they are for.
        if !resultsVisible { draftQuery = committedQuery }
        if searchedHidden != host.searchIncludeHidden || interrupted {
            emit(.draft)
            startSearch(committedQuery, rootPath: rootPath.isEmpty ? host.searchCurrentPath : rootPath)
            if focusPane { host.focusContentPaneForSearch() }
            return
        }
        let wasVisible = resultsVisible
        resultsVisible = true
        emit(wasVisible ? .draft : [.draft, .visibility])
        if !wasVisible {
            host.restoreSearchResultsView(filter: cachedFilter, mode: cachedFilterMode, scroll: cachedScroll)
        }
        // Checked against all the results: a selected one the filter hides stays selected, as it does whenever the
        // filter changes (the mode may have changed since they were left).
        let paths = shownResults.map(\.path)
        host.applySearchSelection(cachedSearchSelection.sanitized(entryPaths: paths))
        if focusPane { host.focusContentPaneForSearch() }
    }

    /// Esc, Done, opening a folder. The results stay cached; the field empties and the folder
    /// list's selection comes back. `returnPlace`: opening another folder left them there, and Back and Forward can
    /// bring them back; otherwise they were closed.
    func hideResults(returnPlace: NavigationHistory.Place? = nil) {
        cancelLiveSearch()
        self.returnPlace = returnPlace
        if resultsVisible {
            cachedFilter = host?.searchResultsFilter ?? ""
            cachedFilterMode = host?.searchResultsFilterMode ?? .fuzzy
            cachedScroll = host?.searchResultsScroll
        }
        let restore = browseSelection
        draftQuery = ""
        let wasVisible = resultsVisible
        resultsVisible = false
        // A search whose results are put away stops walking the disk; it runs again when they are shown.
        var change: Change = wasVisible ? [.draft, .visibility] : .draft
        if jobID != nil {
            interrupted = true
            cancelActiveSearch()
            status = .cancelled
            change.insert(.status)
        }
        emit(change)
        guard let host else { return }
        host.applySearchSelection(restore.sanitized(entryPaths: host.searchFolderEntryPaths))
    }

    /// The tab let go of its folder. The results go, and a search still walking the disk
    /// stops as it does whenever they are put away; what is typed in the field stays.
    func putResultsAway() {
        guard resultsVisible else { return }
        resultsVisible = false
        var change: Change = .visibility
        if jobID != nil {
            interrupted = true
            cancelActiveSearch()
            status = .cancelled
            change.insert(.status)
        }
        emit(change)
    }

    /// Stop. The results found so far stay.
    func stop() {
        cancelLiveSearch()
        cancelActiveSearch()
        status = .cancelled
        error = nil
        emit(.status)
    }

    /// `clearCommittedSearch`: nothing is cached afterwards.
    func clearCommittedSearch() {
        cancelLiveSearch()
        interrupted = false
        cancelActiveSearch()
        sessionCounter += 1
        returnPlace = nil
        let wasVisible = resultsVisible
        let restore = browseSelection
        committedQuery = ""
        baseQuery = ""
        rootPath = ""
        conditions = []
        results = []
        resultCompanions = []
        sidecarFolders = ResultsSidecarFolders()
        resultsGeneration += 1
        keptResultPaths = []
        refinedCache = nil
        foldedNames.removeAll()
        resultsChanged()
        status = nil
        error = nil
        truncated = false
        itemsRead = 0
        mayBeMissingItems = false
        resultsVisible = false
        cachedSearchSelection = .empty
        cachedFilter = ""
        cachedScroll = nil
        emit(wasVisible ? [.results, .status, .visibility] : [.results, .status])
        guard let host else { return }
        host.applySearchSelection(restore.sanitized(entryPaths: host.searchFolderEntryPaths))
    }

    // MARK: After a write

    /// A write that acted on the results: what it removed leaves them, what it renamed is renamed in them, and
    /// what it put inside the folder searched makes them say they may be missing something. A search still running
    /// may yet give what the write changed, so it says so too. Nothing is searched again. The selection follows
    /// what was renamed; the list on screen is the host's to select in.
    func applyWrite(_ write: SearchAfterWrite) {
        guard hasCachedSearch else { return }
        var change: Change = []
        // What a write carried with the results went or was renamed with them.
        if let patched = SearchResults.afterWrite(
            resultCompanions, rootPath: rootPath, removed: write.removed, renamed: write.renamed)
        {
            resultCompanions = patched
            companionPaths = Set(patched.lazy.map { DiskPath($0.path) })
            change.insert(.results)
        }
        if let patched = SearchResults.afterWrite(
            results, rootPath: rootPath, removed: write.removed, renamed: write.renamed)
        {
            results = patched
            resultsGeneration += 1
            // A search still running finds the kept results again, where they were or where they are now: neither
            // is listed a second time, nor is one the write removed listed again.
            if !keptResultPaths.isEmpty, !write.renamed.isEmpty {
                let renames = SearchResultRenames(write.renamed)
                keptResultPaths.formUnion(keptResultPaths.compactMap { renames.path($0.string).map(DiskPath.init) })
            }
            refinedCache = nil
            resultsChanged()
            cachedSearchSelection = Self.selection(cachedSearchSelection, after: write.renamed)
            change.insert(.results)
        }
        // What the write put into a folder whose sidecars are paired (a picture renamed, a sidecar copied for it) may
        // be a picture the results don't know a sidecar there is shared with: those sidecars wait, unpaired, for the
        // folder to be listed again.
        sidecarFolders.follow(SearchResultRenames(write.renamed))
        var written = Set<DiskPath>()
        for path in write.arrived + write.renamed.map(\.to) {
            if let folder = sidecarFolders.put(path) { written.insert(folder) }
        }
        if !written.isEmpty {
            change.insert(.results)
            // The results of those folders, gone through once for them all.
            var found: [DiskPath: [(name: String, isFolder: Bool)]] = [:]
            for result in results {
                let folder = DiskPath(result.parentPath)
                guard written.contains(folder) else { continue }
                found[folder, default: []].append(
                    (result.name, result.kind.isDirectoryKind || result.kind == .bundle))
            }
            for folder in written { relist(folder, found: found[folder] ?? []) }
        }
        if !mayBeMissingItems, write.addsInside(rootPath) || (isRunning && !change.isEmpty) {
            mayBeMissingItems = true
            change.insert(.status)
        }
        if !change.isEmpty { emit(change) }
    }

    /// The results' paths, for a write to tell whether it acted on them.
    var resultPaths: Set<ExactPath> { Set(results.map { ExactPath($0.path) }) }
    /// The results' paths and their companions': a write that acted only on a companion (the RAW of a JPEG found,
    /// trashed from the other pane) changes what the results fold.
    var resultAndCompanionPaths: Set<ExactPath> { resultPaths.union(companionPaths) }

    /// Lists `folder` again, off the main thread, for what lies beside its results now (`found`, their names): once it
    /// is listed, what lay beside them there is replaced and its sidecars are paired again, unless another write put
    /// names there meanwhile (which lists it again itself) or another search began.
    private func relist(_ folder: DiskPath, found: [(name: String, isFolder: Bool)]) {
        guard let writes = sidecarFolders.folders[folder]?.writes else { return }
        let run = runNumber
        let root = rootPath
        let hidden = SearchCompanions.listsHidden(includeHidden: searchedHidden, conditions: conditions)
        let caseSensitive = resultsCaseSensitive
        let read = listFolder
        Task { [weak self] in
            let companions = await Task.detached(priority: .userInitiated) {
                SearchCompanions.relisted(
                    folder.string, rootPath: root, found: found, includeHidden: hidden, caseSensitive: caseSensitive,
                    read: read)
            }.value
            guard let self, let companions, self.runNumber == run,
                self.sidecarFolders.folders[folder]?.writes == writes
            else { return }
            self.resultCompanions = self.resultCompanions.filter { DiskPath($0.parentPath) != folder } + companions
            self.companionPaths = Set(self.resultCompanions.lazy.map { DiskPath($0.path) })
            self.sidecarFolders.relisted(folder, afterWrites: writes)
            self.emit(.results)
        }
    }

    /// `selection` with what was renamed at its new paths.
    static func selection(_ selection: ContentSelection, after renamed: [SearchResultRename]) -> ContentSelection {
        guard !renamed.isEmpty else { return selection }
        let renames = SearchResultRenames(renamed)
        func moved(_ path: String) -> String { renames.path(path) ?? path }
        var next = selection
        next.paths = selection.paths.map(moved)
        next.anchorPath = selection.anchorPath.map(moved)
        next.leadPath = selection.leadPath.map(moved)
        return next
    }

    // MARK: Typing

    /// Whether `text` typed in the field would put the search away, as `updateDraft` does with too short a name.
    func draftClearsSearch(_ text: String) -> Bool {
        let trimmed = SearchTiming.trimmed(text)
        let parsed = SearchQuery(trimmed)
        if SearchQuery.problems(trimmed).contains(where: { !$0.word.canStillBeRead }) { return false }
        return parsed.conditions.isEmpty && name(of: parsed).utf16.count < SearchTiming.liveSearchMinLength
            && !parsed.hasUnfinished && hasCachedSearch
    }

    /// Text that only narrows what the search covers is applied once the keyboard has rested a moment
    /// (`SearchTiming.refineDelay`), so a word typed at speed filters the results once; anything else is searched once
    /// it has rested longer; text too short shows the folder again.
    func updateDraft(_ text: String) {
        draftQuery = text
        cancelLiveSearch()
        let trimmed = SearchTiming.trimmed(text)
        let parsed = SearchQuery(trimmed)
        // A word more typing can't make a value: nothing is searched without it; what shows stays until it is fixed.
        if SearchQuery.problems(trimmed).contains(where: { !$0.word.canStillBeRead }) { return }
        // A finished condition is a search of its own, whatever the text.
        if parsed.conditions.isEmpty, name(of: parsed).utf16.count < SearchTiming.liveSearchMinLength {
            // A condition's word still being typed: what is searched stays until it is finished.
            if parsed.hasUnfinished { return }
            if hasCachedSearch { clearCommittedSearch() }
            return
        }
        if canRefine(trimmed) {
            // What is searched for is what shows already (a condition's word being typed after the name): nothing
            // to narrow, and nothing to wait for.
            if searchesTheSame(trimmed, as: committedQuery) { return }
            scheduleRefine(trimmed)
            return
        }
        scheduleLiveSearch(trimmed)
    }

    /// Whether two texts ask the same of a search: the same name to find and the same conditions, whatever words not
    /// finished yet are beside them.
    private func searchesTheSame(_ query: String, as other: String) -> Bool {
        let (first, second) = (SearchQuery(query), SearchQuery(other))
        return first.text == second.text && first.conditions == second.conditions
    }

    /// Narrows the results to `trimmed` once the keyboard has rested, if it is still what the field holds and still
    /// only narrows them.
    private func scheduleRefine(_ trimmed: String) {
        pendingLiveQuery = trimmed
        liveTimer = timers.schedule(after: SearchTiming.refineDelay) { [weak self] in
            guard let self else { return }
            self.liveTimer = nil
            self.pendingLiveQuery = nil
            guard SearchTiming.trimmed(self.draftQuery) == trimmed else { return }
            if self.canRefine(trimmed) {
                self.refine(trimmed)
            } else {
                // The search it would have narrowed ended, or stopped at its limit, meanwhile.
                self.startSearch(trimmed, rootPath: self.resolveRootPath(), live: true, keepMatching: true)
            }
        }
    }

    /// The keyboard is leaving the field: results still waiting to be narrowed are narrowed now, so that what is
    /// selected next is one of them.
    func settleRefine() {
        guard let pending = pendingLiveQuery, SearchTiming.trimmed(draftQuery) == pending, canRefine(pending),
            !searchesTheSame(pending, as: committedQuery)
        else { return }
        cancelLiveSearch()
        refine(pending)
    }

    /// The keyboard is going to the results while a new search waits for the keyboard to rest: the search starts
    /// now, so that what is selected next is one of its results. False when none waits.
    func startPendingSearch() -> Bool {
        guard let pending = pendingLiveQuery, SearchTiming.trimmed(draftQuery) == pending, !canRefine(pending)
        else { return false }
        cancelLiveSearch()
        startSearch(pending, rootPath: resolveRootPath(), live: true, keepMatching: true)
        return true
    }

    /// Return. Whether the results for the query were already on screen and final.
    @discardableResult
    func submit(_ text: String) -> Bool {
        cancelLiveSearch()
        let trimmed = SearchTiming.trimmed(text)
        let root = resolveRootPath()
        if !trimmed.isEmpty, resultsVisible, trimmed == committedQuery, root == rootPath {
            startedLive = false
            emit(.status)
            return status != .running
        }
        if canRefine(trimmed) {
            refine(trimmed)
            startedLive = false
            emit(.status)
            return status != .running
        }
        startSearch(trimmed, rootPath: root, keepMatching: true)
        return false
    }

    /// Esc before anything was searched.
    func abandonDraft() {
        cancelLiveSearch()
        draftQuery = ""
        emit(.draft)
    }

    /// The field shows `text` without it being typed (⌘F carries the list filter over).
    func setDraft(_ text: String) {
        draftQuery = text
        emit(.draft)
    }

    private func cancelLiveSearch() {
        liveTimer?.cancel()
        liveTimer = nil
        pendingLiveQuery = nil
    }

    private func scheduleLiveSearch(_ trimmed: String) {
        pendingLiveQuery = trimmed
        liveTimer = timers.schedule(after: SearchTiming.liveSearchDelay) { [weak self] in
            guard let self else { return }
            self.liveTimer = nil
            self.pendingLiveQuery = nil
            // The field may have been emptied or the folder left in the meantime.
            guard SearchTiming.trimmed(self.draftQuery) == trimmed else { return }
            self.startSearch(trimmed, rootPath: self.resolveRootPath(), live: true, keepMatching: true)
        }
    }

    /// The scope of the search on screen while its folder is still open (so a widened scope
    /// survives further typing), otherwise the open folder.
    func resolveRootPath() -> String {
        let current = host?.searchCurrentPath ?? ""
        let continues = hasCachedSearch && resultsVisible && !rootPath.isEmpty && originPath == current
        return continues ? rootPath : current
    }

    /// The name a search looks for, without the white space and quotes between Plain Text's words: `""` is none.
    private func name(of query: SearchQuery) -> String {
        patternMode == .text ? (query.names + query.leftOutNames).joined() : query.text
    }

    /// The text, its conditions aside, only grew, and the conditions are those searched.
    private func canRefine(_ query: String) -> Bool {
        let next = SearchQuery(query)
        return patternMode == .text && resultsVisible && (status == .running || status == .complete) && !truncated
            && resolveRootPath() == rootPath && searchedOptions == options && next.conditions == conditions
            && SearchRefinement.isNarrower(base: SearchQuery(baseQuery).text, next: next.text)
    }

    /// The options a search is started with, besides hidden files, and its conditions.
    private struct SearchOptions: Equatable {
        var patternMode: SearchPatternModePreference
        var matchScope: SearchMatchScopePreference
        var recursive: Bool
        var skipGitFolders: Bool
        var conditions: [SearchCondition]
    }

    private var options: SearchOptions {
        SearchOptions(
            patternMode: patternMode, matchScope: matchScope, recursive: recursive, skipGitFolders: skipGitFolders,
            conditions: conditions)
    }

    private func refine(_ query: String) {
        guard query != committedQuery else { return }
        // The same name and conditions, typed otherwise: the results are those on screen, and stay as they are.
        if searchesTheSame(query, as: committedQuery) {
            committedQuery = query
            return
        }
        committedQuery = query
        returnPlace = nil
        resultsChanged()
        cachedSearchSelection = .empty
        cachedFilter = ""
        cachedScroll = nil
        emit(.results)
        host?.applySearchSelection(.empty)
    }

    // MARK: Options, scope, sort

    func setPatternMode(_ value: SearchPatternModePreference) {
        patternMode = value
        optionChanged()
    }

    func setMatchScope(_ value: SearchMatchScopePreference) {
        matchScope = value
        optionChanged()
    }

    func setRecursive(_ value: Bool) {
        recursive = value
        optionChanged()
    }

    func setSkipGitFolders(_ value: Bool) {
        skipGitFolders = value
        optionChanged()
    }

    /// A capture scene's preferences set the live values of the keys it gives, without running anything again; the
    /// others keep what was chosen in the options menu.
    func applyDefaults(_ preferences: AppPreferences, keys: Set<PreferenceKey>) {
        if keys.contains(.searchPatternMode) { patternMode = preferences.searchPatternMode }
        if keys.contains(.searchMatchScope) { matchScope = preferences.searchMatchScope }
        if keys.contains(.searchRecursive) { recursive = preferences.searchRecursive }
        if keys.contains(.searchSkipGitFolders) { skipGitFolders = preferences.searchSkipGitFolders }
        emit(.options)
    }

    /// Any option change with a committed search runs it again at once, without keeping old results.
    private func optionChanged() {
        emit(.options)
        guard hasCachedSearch else { return }
        startSearch(committedQuery, rootPath: rootPath.isEmpty ? (host?.searchCurrentPath ?? "") : rootPath)
    }

    /// ⌘R in search mode, and the banner's Search Again.
    func rerun() {
        guard hasCachedSearch else { return }
        startSearch(committedQuery, rootPath: rootPath.isEmpty ? (host?.searchCurrentPath ?? "") : rootPath)
    }

    /// Another scope in the results bar.
    func changeRoot(_ path: String) {
        guard hasCachedSearch, !path.isEmpty else { return }
        startSearch(committedQuery, rootPath: path)
    }

    /// The active column flips direction; another starts ascending, a date or Size descending (the newest and the
    /// largest first), as in a folder.
    func sortByColumn(_ value: SearchResultsSortByPreference) {
        if sortBy == value {
            sortDirection = sortDirection == .asc ? .desc : .asc
        } else {
            sortBy = value
            sortDirection = value.startsDescending ? .desc : .asc
        }
        resultsChanged()
        emit(.results)
    }

    /// The order set from outside (a scenario's sort step).
    func setSort(_ value: SearchResultsSortByPreference, _ direction: SortDirectionPreference) {
        guard value != sortBy || direction != sortDirection else { return }
        sortBy = value
        sortDirection = direction
        resultsChanged()
        emit(.results)
    }

    /// The file list's hidden-files setting changed: results on screen found with the other setting are searched
    /// again; cached ones, the next time they show.
    func hiddenFilesChanged(_ includeHidden: Bool) {
        guard hasCachedSearch, resultsVisible, searchedHidden != includeHidden else { return }
        startSearch(committedQuery, rootPath: rootPath.isEmpty ? (host?.searchCurrentPath ?? "") : rootPath)
    }

    // MARK: Running

    /// Searches `rootPath` (the folder on screen by default) for `query`. An empty query clears the search. With
    /// `keepMatching`, a narrowed text query keeps the results that still match while the new search runs.
    func startSearch(
        _ query: String, rootPath requestedRoot: String? = nil, live: Bool = false, keepMatching: Bool = false
    ) {
        guard let host else { return }
        let trimmed = SearchTiming.trimmed(query)
        let parsed = SearchQuery(trimmed)
        let root = requestedRoot ?? host.searchCurrentPath
        cancelLiveSearch()
        if name(of: parsed).isEmpty && parsed.conditions.isEmpty {
            // Only a condition's word not finished yet: nothing new to search for until it is.
            if !parsed.hasUnfinished { clearCommittedSearch() }
            return
        }
        if root.isEmpty { return }
        conditions = parsed.conditions
        sessionCounter += 1
        cancelActiveSearch()
        let wasVisible = resultsVisible
        let kept =
            keepMatching && resultsVisible && patternMode == .text && root == rootPath && searchedOptions == options
            ? SearchRefinement.keepMatching(
                results, previousQuery: SearchQuery(baseQuery).text, query: parsed.text, scope: refinementScope,
                cache: foldedNames)
            : []
        // The names folded are those of the results kept, or of none.
        if kept.isEmpty { foldedNames.removeAll() }
        refinedCache = nil
        keptResultPaths = Set(kept.lazy.map { DiskPath($0.path) })
        results = kept
        // What lay beside the results is the new walk's to find: until it has listed a folder to its end, the results
        // kept there pair no sidecars.
        resultCompanions = []
        sidecarFolders = ResultsSidecarFolders()
        resultsGeneration += 1
        runNumber += 1
        committedQuery = trimmed
        baseQuery = trimmed
        resultsChanged()
        interrupted = false
        // The results left somewhere in the history are not these.
        returnPlace = nil
        rootPath = root
        resultsVisible = true
        originPath = host.searchCurrentPath
        startedLive = live
        status = .running
        error = nil
        truncated = false
        itemsRead = 0
        mayBeMissingItems = false
        searchedHidden = host.searchIncludeHidden
        searchedOptions = options
        cachedSearchSelection = .empty
        cachedFilter = ""
        cachedScroll = nil
        emit(wasVisible ? [.results, .status] : [.results, .status, .visibility])
        host.applySearchSelection(.empty)

        let counter = sessionCounter
        let request = SearchRequest(
            rootPath: root, query: parsed.text, patternMode: patternMode, matchScope: matchScope, recursive: recursive,
            includeHidden: host.searchIncludeHidden, skipGitFolders: skipGitFolders, conditions: parsed.conditions)
        do {
            let started = try engine.start(request)
            jobID = started
            cursor = 0
            companionCursor = 0
            poll(jobID: started, counter: counter)
        } catch {
            jobID = nil
            clearPolling()
            status = .error
            self.error = String(describing: error)
            emit(.status)
        }
    }

    private func clearPolling() {
        pollTimer?.cancel()
        pollTimer = nil
    }

    private func cancelActiveSearch() {
        let active = jobID
        clearPolling()
        jobID = nil
        if let active { engine.cancel(jobID: active) }
    }

    /// Asks about the search from the cursor, applies the answer, and asks again after the interval
    /// until the search is done.
    private func poll(jobID: String, counter: Int) {
        guard counter == sessionCounter, self.jobID == jobID else { return }
        let update: SearchUpdate
        do {
            update = try engine.update(jobID: jobID, cursor: cursor, companionCursor: companionCursor)
        } catch {
            self.jobID = nil
            clearPolling()
            status = .error
            self.error = String(describing: error)
            emit(.status)
            return
        }
        apply(update)
        guard self.jobID == jobID, !update.done else { return }
        let interval = isBackground ? SearchTiming.backgroundPollInterval : SearchTiming.pollInterval
        pollTimer = timers.schedule(after: interval) { [weak self] in
            self?.pollTimer = nil
            self?.poll(jobID: jobID, counter: counter)
        }
    }

    private func apply(_ update: SearchUpdate) {
        let newItems =
            keptResultPaths.isEmpty
            ? update.items : update.items.filter { !keptResultPaths.contains(DiskPath($0.path)) }
        // A poll that found nothing new and changed nothing tells the tab nothing: showing the results again costs
        // as much as there are of them, every poll of a long search.
        var change: Change =
            update.status != status || update.error != error || update.truncated != truncated ? .status : []
        // Each once, though the search before may have found it too.
        if let sensitive = update.caseSensitive, sensitive != resultsCaseSensitive {
            resultsCaseSensitive = sensitive
            change.insert(.results)
        }
        let newCompanions = update.companions.filter { companionPaths.insert(DiskPath($0.path)).inserted }
        if !newCompanions.isEmpty {
            resultCompanions += newCompanions
            change.insert(.results)
        }
        if !update.foldersListedWhole.isEmpty {
            for folder in update.foldersListedWhole { sidecarFolders.listed(folder) }
            change.insert(.results)
        }
        if !newItems.isEmpty {
            results = SearchResults.append(results, newItems)
            resultsChanged()
            change.insert(.results)
        }
        cursor = update.nextCursor
        companionCursor = update.nextCompanionCursor
        // The search stopped at its limit while the text in the field is narrower than what it looked for: it may
        // have missed matches, so that text is looked for itself. Other text typed since waits for its rest and is
        // searched then.
        if update.truncated, committedQuery != baseQuery, !isBackground, pendingLiveQuery == nil {
            if !change.isEmpty { emit(change) }
            startSearch(committedQuery, rootPath: resolveRootPath(), live: true, keepMatching: true)
            return
        }
        status = update.status
        error = update.error
        truncated = update.truncated
        itemsRead = update.itemsRead
        if update.done {
            jobID = nil
            clearPolling()
        }
        if !change.isEmpty { emit(change) }
    }

    // MARK: The tab in the background

    /// The tab was left: typing waiting for its rest is held, and the search, still running,
    /// is asked about once a second.
    func enterBackground() {
        guard !isBackground else { return }
        isBackground = true
        // Selecting the first result once Return's search ends is forgotten with the tab.
        selectFirstResultWhenDone = false
        let pending = pendingLiveQuery
        cancelLiveSearch()
        pendingLiveQuery = pending
        sessionCounter += 1
        clearPolling()
        if let jobID { schedulePoll(jobID: jobID, after: SearchTiming.backgroundPollInterval) }
    }

    /// The tab is shown again: what was being typed is searched as if just typed, and the
    /// search picks up from its cursor. A search whose walk stopped short in the background with narrower text, or
    /// found with the other hidden-files setting, runs again.
    func returnToForeground() {
        guard isBackground else { return }
        isBackground = false
        sessionCounter += 1
        clearPolling()
        if let pending = pendingLiveQuery {
            pendingLiveQuery = nil
            if canRefine(pending) { scheduleRefine(pending) } else { scheduleLiveSearch(pending) }
        }
        if let jobID { poll(jobID: jobID, counter: sessionCounter) }
        let stoppedShort = jobID == nil && truncated && committedQuery != baseQuery
        let hidden = host?.searchIncludeHidden ?? searchedHidden
        // Text being typed is searched after its rest instead, with the setting as it is now.
        if hasCachedSearch, resultsVisible, pendingLiveQuery == nil,
            stoppedShort || searchedHidden != hidden
        {
            rerun()
        }
    }

    private func schedulePoll(jobID: String, after delay: TimeInterval) {
        let counter = sessionCounter
        pollTimer = timers.schedule(after: delay) { [weak self] in
            self?.pollTimer = nil
            self?.poll(jobID: jobID, counter: counter)
        }
    }

    /// The tab closed, or the window did: the search stops.
    func close() {
        cancelLiveSearch()
        cancelActiveSearch()
        sessionCounter += 1
    }

    // MARK: Telling the tab

    private func emit(_ change: Change) {
        host?.searchSessionChanged(change)
    }
}
