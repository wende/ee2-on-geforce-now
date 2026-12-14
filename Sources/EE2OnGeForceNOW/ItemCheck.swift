import AppKit
import PoECore

/// Both shortcuts read the same tooltip. Only an explicit copy touches the clipboard.
@MainActor
final class ItemCheck {
    private let data: GameData
    let capture = ScreenCapture()
    private let window = EE2Window()
    private let toast = Toast()
    private var task: Task<Void, Never>?

    init(data: GameData) {
        self.data = data
        window.onClose = { [weak self] in self?.dismiss() }
    }

    private func dismiss() {
        task?.cancel()
        window.dismiss()
        toast.dismissProgress()
    }

    func handle(_ key: Shortcut) -> Bool {
        if key == .dismiss {
            guard toast.inProgress || window.isVisible else { return false }
            dismiss()
            return true
        }
        guard let game = GameSession() else {
            // Screen Recording can also hide other apps' window titles.
            capture.refresh()
            return false
        }
        task?.cancel()
        task = Task { await run(key, in: game) }
        return true
    }

    private func run(_ key: Shortcut, in game: GameSession) async {
        guard !Task.isCancelled else { return }
        let panel = key == .check ? window : nil
        defer {
            if !Task.isCancelled {
                toast.dismissProgress()
                if !window.isVisible { window.dismiss() }
            }
        }
        if panel != nil, EE2Window.client == nil {
            window.dismiss()
            toast.show(EE2Window.WindowError.notRunning.localizedDescription, ok: false)
            return
        }
        toast.show("Reading item…")
        do {
            async let ready: Void? = panel?.prepare()
            guard let text = try await read(game, style: key == .check ? .advanced : .plain) else {
                panel?.dismiss()
                toast.show("Couldn't recognise an item under the cursor", ok: false)
                return
            }
            if let panel {
                toast.show("Opening Exiled Exchange 2…")
                _ = try await ready
                try Task.checkCancellation()
                try await panel.present(text, on: game.screen, cursor: game.cursor, whileActive: { game.isActive })
            } else {
                let clipboard = NSPasteboard.general
                clipboard.clearContents()
                let copied = clipboard.setString(text, forType: .string)
                toast.show(copied ? "Copied item" : "Couldn't copy item", ok: copied)
            }
        } catch is CancellationError {
            // Esc, a newer check, or the end of the session.
        } catch {
            guard !Task.isCancelled else { return }
            panel?.dismiss()
            toast.show(error.localizedDescription, ok: false)
        }
    }

    /// Retry a blurry first frame once. Never act on a result after the game loses focus.
    private func read(_ game: GameSession, style: ItemTextFormatter.Style) async throws -> String? {
        let retry = ContinuousClock.now + .milliseconds(300)
        for attempt in 0...1 {
            if attempt == 1 { try await Task.sleep(until: retry, clock: .continuous) }
            try Task.checkCancellation()
            let image = try await capture.image(on: game.screen) { game.isActive }
            try Task.checkCancellation()
            let text = try await Task.detached(priority: .userInitiated) { [data, cursor = game.imageCursor] in
                try ItemTextFormatter(data: data, style: style).read(image: image, cursor: cursor)
            }.value
            try Task.checkCancellation()
            guard game.isActive else { throw CancellationError() }
            if let text { return text }
        }
        return nil
    }
}
