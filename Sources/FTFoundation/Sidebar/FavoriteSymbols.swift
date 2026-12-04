import Foundation

/// A favorite's or a place's icon: one of the system's symbols (SF Symbols), by its name. A favorite can be given any
/// of `FavoriteSymbols.all`; a place in Locations has its own.
public struct FavoriteIconID: Hashable, Sendable, Codable {
    public let symbolName: String

    public init(_ symbolName: String) {
        self.symbolName = symbolName
    }

    public init(from decoder: any Decoder) throws {
        symbolName = try decoder.singleValueContainer().decode(String.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(symbolName)
    }

    public static let home = FavoriteIconID("house")
    public static let applications = FavoriteIconID("square.grid.2x2")
    public static let desktop = FavoriteIconID("menubar.dock.rectangle")
    public static let documents = FavoriteIconID("doc")
    public static let downloads = FavoriteIconID("arrow.down.circle")
    public static let trash = FavoriteIconID("trash")
    public static let folder = FavoriteIconID("folder")
    public static let star = FavoriteIconID("star")
    public static let drive = FavoriteIconID("externaldrive")
    public static let code = FavoriteIconID("chevron.left.forwardslash.chevron.right")
    public static let terminal = FavoriteIconID("terminal")
    public static let globe = FavoriteIconID("globe")
    public static let music = FavoriteIconID("music.note")
    public static let photos = FavoriteIconID("photo")
    public static let videos = FavoriteIconID("film")
    public static let archive = FavoriteIconID("archivebox")
    public static let cloud = FavoriteIconID("icloud")
    public static let server = FavoriteIconID("server.rack")
    public static let projects = FavoriteIconID("square.stack.3d.up")
    public static let books = FavoriteIconID("books.vertical")
    public static let camera = FavoriteIconID("camera")
    public static let toolbox = FavoriteIconID("wrench.and.screwdriver")
    public static let network = FavoriteIconID("network")

    /// The icons a favorite could have before any of the system's symbols could be chosen, by the name a file keeps
    /// them under (`"icon": "downloads"`). A file still names one of these, so a release from before can read it.
    private static let saved: [(name: String, icon: FavoriteIconID)] = [
        ("home", .home), ("applications", .applications), ("desktop", .desktop), ("documents", .documents),
        ("downloads", .downloads), ("trash", .trash), ("folder", .folder), ("star", .star), ("drive", .drive),
        ("code", .code), ("terminal", .terminal), ("globe", .globe), ("music", .music), ("photos", .photos),
        ("videos", .videos), ("archive", .archive), ("cloud", .cloud), ("server", .server),
        ("projects", .projects), ("books", .books), ("camera", .camera), ("toolbox", .toolbox),
        ("network", .network),
    ]

    /// The icon a file names in `icon`; nil for a name it never had.
    public init?(savedName: String) {
        guard let icon = Self.saved.first(where: { $0.name == savedName })?.icon else { return nil }
        self = icon
    }

    /// The name a file keeps it under in `icon`: one of those before, as close as there is (a folder for the others).
    public var savedName: String {
        Self.saved.first { $0.icon == self }?.name ?? "folder"
    }

    /// Its name, as the icon picker says it.
    public var title: String {
        FavoriteSymbols.symbol(named: symbolName)?.title ?? symbolName
    }
}

/// The system's symbols a favorite can be given, for the icon picker: in groups of what they are about, each with its
/// name and the words it is found by.
public enum FavoriteSymbols {
    public struct Symbol: Equatable, Sendable {
        public let icon: FavoriteIconID
        public let title: String
        /// Words it is found by besides its title and its symbol's name.
        public let words: [String]

        init(_ name: String, _ title: String, _ words: [String] = []) {
            icon = FavoriteIconID(name)
            self.title = title
            self.words = words
        }

        /// Every word it is found by: those of its title, of its symbol's name and of `words`, each split where a
        /// space, a dot or a dash is ("Wi-Fi", "doc.text", "first aid"), folded.
        fileprivate var searchWords: [String] {
            ([title, icon.symbolName] + words).flatMap(FavoriteSymbols.words)
        }
    }

    /// The symbol `name` is, when a favorite can be given it.
    public static func symbol(named name: String) -> Symbol? {
        byName[name]
    }

    /// The symbols whose words start with every word of `text`, in the order of `all`: all of them for no text, none
    /// for text with no word in it ("-", "."). The text is split into words as the symbols' are, so a title or a
    /// symbol's name typed as it is spelled finds it ("Wi-Fi", "doc.text"). Case and accents don't count ("Fotos"
    /// doesn't find Photos; "photo" and "PHOTO" do).
    public static func matching(_ text: String) -> [Symbol] {
        guard text.contains(where: { !$0.isWhitespace }) else { return all }
        let typed = words(text)
        guard !typed.isEmpty else { return [] }
        return all.filter { symbol in
            let words = symbol.searchWords
            return typed.allSatisfy { part in words.contains { $0.hasPrefix(part) } }
        }
    }

    /// The words of `text`, folded: split wherever there is neither a letter nor a digit.
    static func words(_ text: String) -> [String] {
        fold(text).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    private static let byName = Dictionary(
        all.map { ($0.icon.symbolName, $0) }, uniquingKeysWith: { first, _ in first })

    public static let all: [Symbol] = [
        // Places and folders
        Symbol("folder", "Folder"),
        Symbol("house", "Home"),
        Symbol("square.grid.2x2", "Applications", ["apps", "programs"]),
        Symbol("menubar.dock.rectangle", "Desktop"),
        Symbol("doc", "Documents", ["file", "page", "paper"]),
        Symbol("arrow.down.circle", "Downloads"),
        Symbol("arrow.up.circle", "Uploads"),
        Symbol("trash", "Trash", ["bin", "delete"]),
        Symbol("externaldrive", "Drive", ["disk", "external", "usb"]),
        Symbol("internaldrive", "Internal Drive", ["disk", "ssd"]),
        Symbol("externaldrive.badge.timemachine", "Time Machine", ["backup", "disk"]),
        Symbol("opticaldisc", "Disc", ["cd", "dvd"]),
        Symbol("sdcard", "SD Card", ["memory", "card"]),
        Symbol("server.rack", "Server", ["nas"]),
        Symbol("cylinder", "Database", ["data", "sql"]),
        Symbol("network", "Network", ["share", "lan"]),
        Symbol("icloud", "iCloud", ["cloud", "sync"]),
        Symbol("cloud", "Cloud"),
        Symbol("icloud.and.arrow.down", "Cloud Downloads", ["sync"]),
        Symbol("arrow.triangle.2.circlepath", "Sync", ["refresh", "mirror"]),
        Symbol("archivebox", "Archive", ["box", "old", "storage"]),
        Symbol("shippingbox", "Package", ["box", "parcel", "delivery"]),
        Symbol("cabinet", "Cabinet", ["filing", "drawer", "storage"]),
        Symbol("tray", "Tray", ["inbox"]),
        Symbol("tray.full", "Inbox", ["tray", "full"]),
        Symbol("tray.2", "Trays", ["sorting"]),
        Symbol("tray.and.arrow.down", "Import", ["incoming"]),
        Symbol("tray.and.arrow.up", "Export", ["outgoing"]),
        Symbol("square.and.arrow.down", "Saved", ["save"]),
        Symbol("square.and.arrow.up", "Shared", ["share", "outbox"]),
        Symbol("clock", "Recent", ["time", "history"]),
        Symbol("star", "Star", ["favorite", "important"]),
        Symbol("heart", "Heart", ["love", "favorite"]),
        Symbol("flag", "Flag", ["marked"]),
        Symbol("pin", "Pin", ["pinned"]),
        Symbol("bookmark", "Bookmark"),
        Symbol("tag", "Tag", ["label"]),
        Symbol("paperclip", "Attachments", ["clip"]),
        Symbol("link", "Links", ["chain", "url"]),
        Symbol("lock", "Private", ["locked", "secure", "secret"]),
        Symbol("key", "Keys", ["password", "credentials"]),
        Symbol("shield", "Security", ["protected", "safe"]),
        Symbol("eye", "Watching", ["view", "see"]),
        Symbol("eye.slash", "Hidden", ["invisible"]),
        // Work and documents
        Symbol("briefcase", "Work", ["job", "business", "office"]),
        Symbol("building.2", "Company", ["office", "business", "work"]),
        Symbol("person", "Person", ["user", "me", "personal"]),
        Symbol("person.2", "People", ["team", "shared", "group"]),
        Symbol("person.crop.circle", "Account", ["profile", "user"]),
        Symbol("figure.2.and.child.holdinghands", "Family", ["kids", "parents"]),
        Symbol("graduationcap", "School", ["education", "university", "study"]),
        Symbol("backpack", "Backpack", ["school", "hiking"]),
        Symbol("studentdesk", "Classroom", ["school", "desk"]),
        Symbol("books.vertical", "Books", ["library", "reading"]),
        Symbol("book", "Book", ["reading"]),
        Symbol("book.closed", "Closed Book", ["reading", "manual"]),
        Symbol("magazine", "Magazines", ["reading"]),
        Symbol("newspaper", "News", ["newspaper", "articles"]),
        Symbol("doc.text", "Text", ["writing", "notes"]),
        Symbol("doc.richtext", "Rich Text", ["writing"]),
        Symbol("doc.on.doc", "Copies", ["duplicates"]),
        Symbol("note.text", "Notes", ["memo"]),
        Symbol("list.bullet", "List", ["items"]),
        Symbol("checklist", "Checklist", ["todo", "tasks"]),
        Symbol("pencil", "Drafts", ["write", "edit", "pencil"]),
        Symbol("pencil.tip", "Pen", ["writing", "drawing"]),
        Symbol("signature", "Signature", ["sign", "contracts"]),
        Symbol("pencil.and.ruler", "Design", ["drafting"]),
        Symbol("ruler", "Ruler", ["measure"]),
        Symbol("scissors", "Scissors", ["cut", "crafts"]),
        Symbol("calendar", "Calendar", ["dates", "schedule", "events"]),
        Symbol("hourglass", "Waiting", ["pending", "later"]),
        Symbol("timer", "Timer"),
        Symbol("stopwatch", "Stopwatch"),
        Symbol("alarm", "Alarm", ["clock"]),
        Symbol("bell", "Reminders", ["bell", "notifications"]),
        Symbol("envelope", "Mail", ["email", "letters"]),
        Symbol("paperplane", "Sent", ["send"]),
        Symbol("bubble.left", "Messages", ["chat", "conversation"]),
        Symbol("phone", "Phone", ["calls"]),
        Symbol("video", "Video Calls", ["meetings", "video"]),
        Symbol("megaphone", "Announcements", ["marketing"]),
        Symbol("lightbulb", "Ideas", ["inspiration"]),
        Symbol("brain.head.profile", "Mind", ["thinking", "ai", "brain"]),
        Symbol("chart.bar", "Charts", ["statistics", "reports"]),
        Symbol("chart.pie", "Pie Chart", ["statistics", "budget"]),
        Symbol("chart.line.uptrend.xyaxis", "Growth", ["trends", "stocks"]),
        Symbol("tablecells", "Spreadsheets", ["table", "grid", "data"]),
        Symbol("dollarsign.circle", "Money", ["finance", "dollar", "budget"]),
        Symbol("banknote", "Cash", ["money", "banknote"]),
        Symbol("creditcard", "Cards", ["payments", "bank", "credit"]),
        Symbol("receipt", "Receipts", ["invoices", "bills", "taxes"]),
        Symbol("cart", "Shopping", ["cart", "store"]),
        Symbol("bag", "Bag", ["shopping"]),
        Symbol("gift", "Gifts", ["present"]),
        // Code and devices
        Symbol("chevron.left.forwardslash.chevron.right", "Code", ["programming", "development", "source", "html"]),
        Symbol("curlybraces", "Braces", ["code", "json", "programming"]),
        Symbol("terminal", "Terminal", ["shell", "command", "scripts"]),
        Symbol("apple.terminal", "Terminal Window", ["shell", "console"]),
        Symbol("function", "Function", ["math", "formula"]),
        Symbol("sum", "Sum", ["math", "total"]),
        Symbol("number", "Numbers", ["hash"]),
        Symbol("textformat", "Fonts", ["text", "typography"]),
        Symbol("character", "Characters", ["letters", "type"]),
        Symbol("point.3.connected.trianglepath.dotted", "Graph", ["nodes", "connections"]),
        Symbol("arrow.triangle.branch", "Branch", ["git", "fork"]),
        Symbol("arrow.triangle.merge", "Merge", ["git"]),
        Symbol("ladybug", "Bugs", ["debug", "issues", "ladybug"]),
        Symbol("ant", "Ant", ["bugs", "insects"]),
        Symbol("puzzlepiece", "Plug-ins", ["extensions", "puzzle"]),
        Symbol("gearshape", "Settings", ["gear", "config", "preferences"]),
        Symbol("gearshape.2", "Gears", ["settings", "machinery"]),
        Symbol("slider.horizontal.3", "Options", ["sliders", "controls"]),
        Symbol("wrench.and.screwdriver", "Toolbox", ["tools", "utilities", "repair"]),
        Symbol("hammer", "Hammer", ["build", "tools"]),
        Symbol("screwdriver", "Screwdriver", ["tools", "repair"]),
        Symbol("wrench.adjustable", "Wrench", ["tools", "repair"]),
        Symbol("cpu", "Processor", ["chip", "hardware"]),
        Symbol("memorychip", "Memory", ["ram", "chip", "hardware"]),
        Symbol("desktopcomputer", "Desktop Computer", ["mac", "imac", "computer"]),
        Symbol("laptopcomputer", "Laptop", ["macbook", "computer"]),
        Symbol("display", "Display", ["monitor", "screen"]),
        Symbol("iphone", "iPhone", ["phone", "mobile"]),
        Symbol("ipad", "iPad", ["tablet"]),
        Symbol("applewatch", "Watch", ["apple watch"]),
        Symbol("keyboard", "Keyboard", ["typing"]),
        Symbol("printer", "Printer", ["print", "scans"]),
        Symbol("antenna.radiowaves.left.and.right", "Wireless", ["antenna", "radio", "signal"]),
        Symbol("wifi", "Wi-Fi", ["wireless", "internet"]),
        Symbol("globe", "Web", ["globe", "internet", "world", "sites"]),
        Symbol("safari", "Safari", ["browser", "compass"]),
        Symbol("testtube.2", "Lab", ["experiments", "tests", "science"]),
        Symbol("flask", "Flask", ["chemistry", "experiments", "science"]),
        Symbol("atom", "Science", ["physics", "atom"]),
        Symbol("cube", "3D", ["models", "cube", "box"]),
        Symbol("cube.transparent", "Wireframe", ["3d", "cube"]),
        Symbol("square.stack.3d.up", "Projects", ["layers", "stack"]),
        Symbol("square.stack", "Stack", ["layers"]),
        Symbol("rectangle.stack", "Cards", ["stack", "slides"]),
        Symbol("square.grid.3x3", "Grid", ["tiles"]),
        // Pictures, sound and play
        Symbol("photo", "Photos", ["pictures", "images", "photo"]),
        Symbol("photo.on.rectangle", "Gallery", ["pictures", "images"]),
        Symbol("photo.artframe", "Art", ["frame", "paintings"]),
        Symbol("camera", "Camera", ["photography"]),
        Symbol("camera.aperture", "Aperture", ["lens", "photography"]),
        Symbol("camera.macro", "Macro", ["flower", "photography"]),
        Symbol("film", "Videos", ["movies", "film"]),
        Symbol("play.rectangle", "Clips", ["video", "play", "youtube"]),
        Symbol("tv", "TV", ["television", "shows"]),
        Symbol("music.note", "Music", ["songs", "audio"]),
        Symbol("music.note.list", "Playlists", ["music", "songs"]),
        Symbol("headphones", "Headphones", ["audio", "listening"]),
        Symbol("hifispeaker", "Speaker", ["audio", "sound"]),
        Symbol("mic", "Recordings", ["microphone", "podcast", "voice"]),
        Symbol("waveform", "Audio", ["sound", "waveform"]),
        Symbol("recordingtape", "Tape", ["cassette", "recordings"]),
        Symbol("guitars", "Guitar", ["music", "instruments"]),
        Symbol("pianokeys", "Piano", ["music", "keys", "instruments"]),
        Symbol("radio", "Radio", ["broadcast"]),
        Symbol("paintbrush", "Paint", ["brush", "art"]),
        Symbol("paintbrush.pointed", "Brush", ["painting", "art"]),
        Symbol("paintpalette", "Palette", ["art", "colors"]),
        Symbol("eyedropper", "Eyedropper", ["colors"]),
        Symbol("scribble", "Sketches", ["drawing", "scribble"]),
        Symbol("sparkles", "Sparkles", ["magic", "new"]),
        Symbol("wand.and.stars", "Magic", ["wand", "effects"]),
        Symbol("gamecontroller", "Games", ["play", "controller"]),
        Symbol("dice", "Dice", ["games", "random"]),
        Symbol("theatermasks", "Theater", ["drama", "masks"]),
        Symbol("ticket", "Tickets", ["events"]),
        Symbol("balloon", "Party", ["balloon", "celebration"]),
        Symbol("party.popper", "Celebration", ["party"]),
        Symbol("birthday.cake", "Birthdays", ["cake", "party"]),
        // Life and the world
        Symbol("leaf", "Leaf", ["nature", "plants", "green"]),
        Symbol("tree", "Tree", ["nature", "forest"]),
        Symbol("sun.max", "Sun", ["summer", "weather"]),
        Symbol("moon", "Moon", ["night"]),
        Symbol("cloud.sun", "Weather", ["forecast"]),
        Symbol("snowflake", "Snow", ["winter", "cold"]),
        Symbol("flame", "Fire", ["hot", "flame"]),
        Symbol("drop", "Water", ["drop"]),
        Symbol("bolt", "Bolt", ["energy", "electric", "fast"]),
        Symbol("mountain.2", "Mountains", ["hiking", "outdoors"]),
        Symbol("globe.americas", "Americas", ["world", "globe"]),
        Symbol("globe.europe.africa", "Europe and Africa", ["world", "globe"]),
        Symbol("globe.asia.australia", "Asia and Australia", ["world", "globe"]),
        Symbol("map", "Maps", ["map", "geography"]),
        Symbol("mappin.and.ellipse", "Places", ["pin", "location"]),
        Symbol("location", "Location", ["gps", "navigation"]),
        Symbol("airplane", "Travel", ["flights", "airplane", "trips"]),
        Symbol("suitcase", "Luggage", ["travel", "trips", "suitcase"]),
        Symbol("car", "Car", ["driving", "vehicle"]),
        Symbol("bus", "Bus", ["transit"]),
        Symbol("tram", "Train", ["tram", "transit"]),
        Symbol("bicycle", "Bicycle", ["bike", "cycling"]),
        Symbol("sailboat", "Boat", ["sailing", "sea"]),
        Symbol("tent", "Camping", ["tent", "outdoors"]),
        Symbol("beach.umbrella", "Beach", ["vacation", "holiday"]),
        Symbol("figure.walk", "Walking", ["walk"]),
        Symbol("figure.run", "Running", ["sport", "run"]),
        Symbol("dumbbell", "Fitness", ["gym", "workout"]),
        Symbol("sportscourt", "Sports", ["court"]),
        Symbol("soccerball", "Soccer", ["football", "ball"]),
        Symbol("basketball", "Basketball", ["ball"]),
        Symbol("football", "American Football", ["ball"]),
        Symbol("tennis.racket", "Tennis", ["racket"]),
        Symbol("trophy", "Trophies", ["awards", "trophy", "winner"]),
        Symbol("medal", "Medal", ["awards"]),
        Symbol("rosette", "Rosette", ["awards", "ribbon"]),
        Symbol("crown", "Crown", ["king", "queen", "best"]),
        Symbol("fork.knife", "Food", ["recipes", "cooking", "restaurant"]),
        Symbol("cup.and.saucer", "Coffee", ["tea", "cafe", "cup"]),
        Symbol("wineglass", "Wine", ["drinks"]),
        Symbol("carrot", "Vegetables", ["carrot", "garden"]),
        Symbol("pawprint", "Pets", ["animals", "paw"]),
        Symbol("dog", "Dog", ["pets", "animals"]),
        Symbol("cat", "Cat", ["pets", "animals"]),
        Symbol("bird", "Bird", ["animals"]),
        Symbol("fish", "Fish", ["animals", "aquarium"]),
        Symbol("tortoise", "Tortoise", ["slow", "animals"]),
        Symbol("hare", "Hare", ["fast", "rabbit", "animals"]),
        Symbol("cross.case", "Medical", ["health", "first aid"]),
        Symbol("pills", "Medicine", ["pills", "pharmacy", "health"]),
        Symbol("stethoscope", "Doctor", ["health", "stethoscope"]),
        Symbol("bed.double", "Bedroom", ["bed", "sleep", "home"]),
        Symbol("sofa", "Living Room", ["sofa", "couch", "home"]),
        Symbol("lamp.desk", "Lamp", ["light", "desk"]),
        Symbol("tshirt", "Clothes", ["shirt", "fashion"]),
        Symbol("face.smiling", "Smile", ["happy", "fun", "face"]),
        Symbol("hand.thumbsup", "Approved", ["like", "thumbs up", "good"]),
        Symbol("hand.raised", "Hand", ["stop", "raised"]),
        // Marks and shapes
        Symbol("checkmark.circle", "Done", ["complete", "finished", "check"]),
        Symbol("xmark.circle", "Rejected", ["no", "cancel", "x"]),
        Symbol("exclamationmark.triangle", "Warning", ["important", "attention", "caution"]),
        Symbol("questionmark.circle", "Questions", ["help", "unknown"]),
        Symbol("info.circle", "Info", ["information", "about"]),
        Symbol("plus.circle", "New", ["add", "plus"]),
        Symbol("infinity", "Infinity", ["forever", "loop"]),
        Symbol("circle", "Circle", ["shape", "round"]),
        Symbol("square", "Square", ["shape"]),
        Symbol("triangle", "Triangle", ["shape"]),
        Symbol("diamond", "Diamond", ["shape"]),
        Symbol("hexagon", "Hexagon", ["shape"]),
        Symbol("seal", "Seal", ["badge", "shape"]),
    ]
}
