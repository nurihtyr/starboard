import AppKit
import StarboardKit
import StarboardUI
import SwiftUI
import WidgetKit

// Renders the panel views to PNG so the layout can be checked without putting a panel on the desktop.
// Usage: swift run starboard-snapshots [output-directory] [-AppleLanguages (tr|en)]

struct Render {
    let image: CGImage
    /// The panel's size in points.
    let points: CGSize
}

let output = URL(
    fileURLWithPath: CommandLine.arguments.dropFirst().first { !$0.hasPrefix("-") } ?? "snapshots",
    isDirectory: true
)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
_ = NSApplication.shared
print("Rendering in \(Strings.prefersTurkish ? "Turkish" : "English")")

/// The margin WidgetKit applies by default; the glass panel pads its content by the same amount.
let margin = RepoWidgetView.contentMargin

/// The accent color from Shared/Assets.xcassets, repeated here because this tool has no asset catalog.
let accentDark = Color(red: 0.545, green: 0.612, blue: 1)
let accentLight = Color(red: 0.404, green: 0.310, blue: 1)

/// The desktop picture, so the glass has something real to refract. It is redrawn into a plain
/// image first: desktop pictures carry several representations that SwiftUI sizes inconsistently.
let wallpaper: NSImage? = {
    guard let screen = NSScreen.main,
          let url = NSWorkspace.shared.desktopImageURL(for: screen),
          let picture = NSImage(contentsOf: url) else { return nil }
    let longest = max(picture.size.width, picture.size.height)
    let ratio = min(1, 1600 / max(longest, 1))
    let size = CGSize(width: picture.size.width * ratio, height: picture.size.height * ratio)
    return NSImage(size: size, flipped: false) { _ in
        picture.draw(in: NSRect(origin: .zero, size: size), from: NSRect(origin: .zero, size: picture.size), operation: .sourceOver, fraction: 1)
        return true
    }
}()

/// A panel over the desktop picture. The blurred copy of the picture behind the view stands in for
/// what the panel's glass shows of the desktop.
struct WidgetFrame<Content: View>: View {
    let size: CGSize
    let scheme: ColorScheme
    /// Where over the desktop picture this widget sits.
    var shift: CGPoint = .zero
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(margin)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .background {
                ZStack {
                    if let wallpaper {
                        let frame = CGSize(width: size.width + 160, height: size.height + 160)
                        Image(nsImage: wallpaper)
                            .resizable()
                            .scaledToFill()
                            .frame(width: frame.width, height: frame.height)
                            .clipped()
                            .blur(radius: 26)
                            .offset(x: -shift.x, y: -shift.y)
                    } else {
                        LinearGradient(
                            colors: [Color(red: 0.96, green: 0.74, blue: 0.48), Color(red: 0.22, green: 0.36, blue: 0.55)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
                    (scheme == .dark ? Color.black : Color.white).opacity(scheme == .dark ? 0.7 : 0.74)
                }
                .frame(width: size.width, height: size.height)
                .clipped()
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// Where each size sits over the desktop picture in the sheets, so they do not all look alike.
func shift(_ family: WidgetFamily) -> CGPoint {
    switch family {
    case .systemSmall: CGPoint(x: 0, y: 0)
    case .systemLarge: CGPoint(x: 60, y: 50)
    default: CGPoint(x: 40, y: 20)
    }
}

func repo(_ name: String, _ stars: Int, _ forks: Int = 0, fork: Bool = false) -> Repo {
    Repo(
        name: name,
        stars: stars,
        forks: forks,
        isFork: fork,
        url: URL(string: "https://github.com/example/\(name)")!
    )
}

/// Hosts the view in an offscreen window, because links, system colors and glass only draw properly inside one.
/// The view gets exactly the size its panel would have for what it shows.
@MainActor
func render(_ state: AccountState, family: WidgetFamily, scheme: ColorScheme, selection: RepoSelection = RepoSelection()) -> Render {
    let points = RepoWidgetView.panelSize(for: state, selection: selection, family: family)
    let content = WidgetFrame(size: points, scheme: scheme, shift: shift(family)) {
        RepoWidgetView(state: state, selection: selection, family: family, editHint: Strings.panelEditHint)
    }
    .environment(\.colorScheme, scheme)
    .tint(scheme == .dark ? accentDark : accentLight)

    let host = NSHostingView(rootView: content)
    host.frame = CGRect(origin: .zero, size: points)
    host.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
    let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = host
    host.layoutSubtreeIfNeeded()

    let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
    host.cacheDisplay(in: host.bounds, to: bitmap)
    return Render(image: bitmap.cgImage!, points: points)
}

/// Lays renders out in rows, top to bottom, and writes the result as one PNG.
@MainActor
func sheet(_ rows: [[Render]], file: String) throws {
    let gap: CGFloat = 20
    let scale: CGFloat = 2
    let rowHeights = rows.map { $0.map(\.points.height).max() ?? 0 }
    let width = rows.map { $0.map(\.points.width).reduce(0, +) + gap * CGFloat($0.count + 1) }.max()!
    let height = rowHeights.reduce(gap, { $0 + $1 + gap })

    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(width * scale),
        pixelsHigh: Int(height * scale),
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!

    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context
    let cg = context.cgContext
    cg.setFillColor(CGColor(gray: 0.84, alpha: 1))
    cg.fill(CGRect(x: 0, y: 0, width: width * scale, height: height * scale))

    var y = height
    for (renders, rowHeight) in zip(rows, rowHeights) {
        var x = gap
        y -= rowHeight + gap
        for render in renders {
            cg.draw(
                render.image,
                in: CGRect(x: x * scale, y: y * scale, width: render.points.width * scale, height: render.points.height * scale)
            )
            x += render.points.width + gap
        }
    }
    NSGraphicsContext.restoreGraphicsState()

    guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    try png.write(to: output.appendingPathComponent("\(file).png"))
}

// Realistic inputs: a quiet account, and a busy one with large counts. Both are made up. The quiet
// one goes by GitHub's own octocat, so that the sheets show a downloaded profile picture too.
let quiet = AccountSnapshot(
    username: "octocat",
    repos: [
        repo("atlas-cli", 8), repo("notebook", 6, 1), repo("weather-widgets", 5),
        repo("pomodoro", 4, 1), repo("reading-list", 4), repo("dotfiles", 1),
        repo("ascii-art", 1), repo("soundboard", 1), repo("sketches", 0), repo("todo", 0),
        repo("homebrew-tap", 2, fork: true)
    ],
    fetchedAt: Date(timeIntervalSince1970: 0),
    avatarPNG: await GitHubClient.production.avatar(username: "octocat")
)
let busy = AccountSnapshot(
    username: "ada",
    repos: [
        repo("analytical-engine", 194_532, 56_210), repo("notes", 13_048, 2_371), repo("poetry", 386, 92),
        repo("sketches", 94, 17), repo("correspondence", 12, 3), repo("first-computer-program", 1)
    ],
    fetchedAt: Date(timeIntervalSince1970: 0)
)
let empty = AccountSnapshot(username: "octocat", repos: [], fetchedAt: Date(timeIntervalSince1970: 0))
/// The quiet account with news: what its repositories have gained since the user looked, which a panel
/// marks in green. Only some of them gained something. A repository with no entry here is seen as it is.
let lively = AccountSnapshot(
    username: quiet.username,
    repos: quiet.repos,
    fetchedAt: quiet.fetchedAt,
    avatarPNG: quiet.avatarPNG,
    seen: [
        "atlas-cli": SeenCounts(stars: 5, forks: 0),
        "notebook": SeenCounts(stars: 6, forks: 0),
        "pomodoro": SeenCounts(stars: 3, forks: 0),
        "homebrew-tap": SeenCounts(stars: 0, forks: 0),
    ]
)
/// The busy account with news, which leaves a capsule and a repository's name the least room.
let bustling = AccountSnapshot(
    username: busy.username,
    repos: busy.repos,
    fetchedAt: busy.fetchedAt,
    seen: [
        "analytical-engine": SeenCounts(stars: 194_507, forks: 56_210),
        "notes": SeenCounts(stars: 13_048, forks: 2_369),
        "sketches": SeenCounts(stars: 90, forks: 16),
    ]
)
let soon = Date().addingTimeInterval(1_800)
let families: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge]

for scheme in [ColorScheme.light, .dark] {
    let rows = [quiet, busy, lively, bustling].map { snapshot in
        families.map { render(.ready(snapshot, isStale: false), family: $0, scheme: scheme) }
    }
    try sheet(rows, file: "sheet-\(scheme == .dark ? "dark" : "light")")
}

let states: [[Render]] = [
    [
        render(.unconfigured, family: .systemSmall, scheme: .light),
        render(.unconfigured, family: .systemMedium, scheme: .light),
        render(.failed(Failure(reason: .notFound)), family: .systemSmall, scheme: .light),
        render(.failed(Failure(reason: .rateLimited, retryAt: soon)), family: .systemMedium, scheme: .light)
    ],
    [
        render(.ready(empty, isStale: false), family: .systemMedium, scheme: .light),
        render(.ready(quiet, isStale: true), family: .systemMedium, scheme: .dark),
        render(.ready(quiet, isStale: false), family: .systemMedium, scheme: .light)
    ]
]
try sheet(states, file: "sheet-states")

// A panel's height follows its number of rows: one to six, at every size.
func fewRows(_ count: Int) -> AccountSnapshot {
    AccountSnapshot(username: quiet.username, repos: Array(quiet.repos.prefix(count)), fetchedAt: quiet.fetchedAt, avatarPNG: quiet.avatarPNG)
}
let strips = families.map { family in
    (1...6).map { render(.ready(fewRows($0), isStale: false), family: family, scheme: .light) }
}
try sheet(Array(strips.prefix(2)), file: "sheet-counts")
try sheet([strips[2]], file: "sheet-counts-large")
for (family, strip) in zip(families, strips) {
    let sizes = strip.map { "\(Int($0.points.width))x\(Int($0.points.height))" }.joined(separator: " ")
    print("Rows 1 to 6 at \(family.rawValue): \(sizes)")
}

print("Wrote sheets to \(output.path)")
