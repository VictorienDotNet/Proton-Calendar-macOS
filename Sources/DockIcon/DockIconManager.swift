import AppKit

/// Keeps the Dock icon showing today's day-of-month number.
///
/// The bundled `.icns` (used by Finder) stays static; this only swaps the
/// *running* app's Dock icon via `NSApplication.applicationIconImage`.
final class DockIconManager {
    static let shared = DockIconManager()

    private var midnightTimer: Timer?
    private var lastRenderedDay: Int?

    /// The base artwork (calendar with an empty cutout) lives in `package/BackgroundIcon.png`
    /// and is copied into the app's Resources by `Build.sh`.
    private lazy var baseImage: NSImage? = {
        guard let url = Bundle.main.url(forResource: "BackgroundIcon", withExtension: "png") else { return nil }
        return NSImage(contentsOf: url)
    }()

    private lazy var font: NSFont = DockIconRenderer.makeFont(
        size: DockIconRenderer.fontSize * DockIconRenderer.scale
    )

    private init() {}

    func start() {
        update()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleBecomeActive),
            name: NSApplication.didBecomeActiveNotification,
            object: nil
        )

        scheduleMidnightRefresh()
    }

    @objc private func handleBecomeActive() {
        update()
    }

    @objc private func update() {
        let day = Calendar.current.component(.day, from: Date())
        guard day != lastRenderedDay else { return }

        guard let base = baseImage,
              let composed = DockIconRenderer.image(for: day, baseImage: base, font: font) else {
            return
        }

        NSApplication.shared.applicationIconImage = composed
        lastRenderedDay = day
    }

    /// Re-render shortly after the next midnight so the number flips without a restart.
    private func scheduleMidnightRefresh() {
        midnightTimer?.invalidate()

        let target = DateComponents(hour: 0, minute: 0, second: 5)
        guard let nextMidnight = Calendar.current.nextDate(
            after: Date(),
            matching: target,
            matchingPolicy: .nextTime
        ) else { return }

        let timer = Timer(
            timeInterval: max(1, nextMidnight.timeIntervalSinceNow),
            repeats: false
        ) { [weak self] _ in
            self?.update()
            self?.scheduleMidnightRefresh()
        }

        RunLoop.main.add(timer, forMode: .common)
        midnightTimer = timer
    }
}
