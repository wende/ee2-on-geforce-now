import AppKit
import WebKit

/// Hosts EE2's own "Open in Browser" client. A non-activating panel can join the game's
/// fullscreen Space without moving focus to EE2's Electron window on the desktop.
@MainActor
final class EE2Window: NSPanel, WKNavigationDelegate {
    static let bundleID = "com.electron.exiled-exchange-2"
    static var client: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first { !$0.isTerminated }
    }

    var onClose: (() -> Void)?
    private var web: WKWebView?
    private var ownerPID: pid_t?
    private var endpoint: URL?
    private var watch: Timer?
    private var failure: Error?

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 460, height: 800),
                   styleMask: [.titled, .closable, .resizable, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        title = "Exiled Exchange 2"
        isReleasedWhenClosed = false
        isFloatingPanel = true
        hidesOnDeactivate = false
        level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()) + 1)
        collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        appearance = NSAppearance(named: .darkAqua)
    }

    /// The client uses a different loopback port each launch. Ask macOS for just the
    /// listening socket of the running EE2 process. Never probe arbitrary local ports.
    nonisolated static func localClient(pid: pid_t) throws -> URL {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        process.arguments = ["-nP", "-a", "-p", String(pid), "-iTCP", "-sTCP:LISTEN", "-Fn"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let prefix = "n127.0.0.1:"
        let ports = String(decoding: output, as: UTF8.self).split(separator: "\n")
            .filter { $0.hasPrefix(prefix) }.compactMap { UInt16($0.dropFirst(prefix.count)) }
        guard process.terminationStatus == 0, ports.count == 1, let port = ports.first, port != 0,
              let url = URL(string: "http://127.0.0.1:\(port)/index.html") else { throw WindowError.unavailable }
        return url
    }

    /// Start loading alongside OCR. Reuse an open client for consecutive checks.
    func prepare() async throws {
        guard let pid = Self.client?.processIdentifier else { throw WindowError.notRunning }
        if ownerPID == pid, web != nil, failure == nil { return }
        dismiss()
        let url = try await Task.detached(priority: .userInitiated) { try Self.localClient(pid: pid) }.value
        try Task.checkCancellation()
        guard Self.client?.processIdentifier == pid else { throw WindowError.unavailable }
        let config = Self.configuration()
        config.userContentController.add(CloseHandler(self), name: "priceClosed")
        let view = FirstMouseWebView(frame: contentLayoutRect, configuration: config)
        view.navigationDelegate = self
        endpoint = url
        ownerPID = pid
        web = view
        contentView = view
        view.load(URLRequest(url: url, timeoutInterval: 8))
    }

    /// Use the same input event as a manual paste. Pass text as a WebKit argument,
    /// never as JavaScript source. EE2 mounts its widgets after loading its databases.
    func present(_ text: String, on screen: NSScreen, cursor: CGPoint,
                 whileActive: @escaping @MainActor () -> Bool) async throws {
        guard let view = web, let url = endpoint, let pid = ownerPID else { throw WindowError.unavailable }
        let deadline = ContinuousClock.now + .seconds(10)
        while ContinuousClock.now < deadline {
            try Task.checkCancellation()
            guard view === web else { throw CancellationError() }
            if let failure { throw failure }
            if view.url == url, !view.isLoading {
                guard Self.client?.processIdentifier == pid else { throw WindowError.unavailable }
                let width = try await view.callAsyncJavaScript(Self.paste, arguments: ["item": text],
                                                              contentWorld: .page) as? NSNumber
                try Task.checkCancellation()
                guard view === web else { throw CancellationError() }
                if let width, width.doubleValue > 0 {
                    guard whileActive() else { dismiss(); throw CancellationError() }
                    let bounds = screen.visibleFrame.insetBy(dx: 12, dy: 12)
                    let w = min(bounds.width, ceil(width.doubleValue))
                    let x = cursor.x > bounds.midX ? bounds.minX : bounds.maxX - w
                    setFrame(NSRect(x: x, y: bounds.minY, width: w, height: bounds.height), display: true)
                    orderFrontRegardless()
                    // The launcher can stay open after the game stream closes.
                    watch?.invalidate()
                    watch = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] timer in
                        MainActor.assumeIsolated {
                            guard let self else { timer.invalidate(); return }
                            if !whileActive() || Self.client?.processIdentifier != pid { self.close() }
                        }
                    }
                    return
                }
            }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw WindowError.notReady
    }

    static func configuration() -> WKWebViewConfiguration {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        for source in [priceFeed, leagueOrder, settingsSync] {
            config.userContentController.addUserScript(WKUserScript(
                source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        return config
    }

    // EE2 1.0.101 looks for "}}" to end each price record. If the optional
    // sparkline is missing it parses two rows as one, losing even valid listings.
    // Only filter incomplete overview rows. The trade API responses pass through.
    static let priceFeed = """
        (() => {
            const fetch = window.fetch.bind(window);
            window.fetch = async (...args) => {
                const response = await fetch(...args);
                const path = args[0];
                if (!response.ok || typeof path !== 'string' ||
                    !path.startsWith('/proxy/api.exiledexchange2.dev/proxy/') ||
                    !path.endsWith('/overviewData.json')) return response;
                const data = await response.clone().json().catch(() => null);
                if (!Array.isArray(data?.itemOverviews)) return response;
                let changed = false;
                for (const group of data.itemOverviews) {
                    if (!Array.isArray(group?.lines)) continue;
                    const valid = group.lines.filter(line => Number.isFinite(line?.primaryValue) &&
                        Array.isArray(line.sparkline?.data));
                    if (valid.length < group.lines.length) {
                        group.lines = valid;
                        changed = true;
                    }
                }
                return changed ? Response.json(data) : response;
            };
        })();
        """

    // When the saved league is missing or has ended, EE2 1.0.101 picks the third trade
    // league, expecting Standard and Hardcore first. GGG now lists the challenge league
    // first, so EE2 picked Standard. List the permanent leagues first again.
    static let leagueOrder = """
        (() => {
            const fetch = window.fetch.bind(window);
            const permanent = ['Standard', 'Hardcore'];
            window.fetch = async (...args) => {
                const response = await fetch(...args);
                const path = args[0];
                if (!response.ok || typeof path !== 'string' || !path.startsWith('/proxy/') ||
                    !path.endsWith('/api/trade2/data/leagues')) return response;
                const data = await response.clone().json().catch(() => null);
                if (!Array.isArray(data?.result)) return response;
                const sorted = [...permanent.flatMap(id => data.result.filter(league => league?.id === id)),
                                ...data.result.filter(league => !permanent.includes(league?.id))];
                if (sorted.every((league, i) => league === data.result[i])) return response;
                return Response.json({...data, result: sorted});
            };
        })();
        """

    // EE2 saves settings changed in this client, such as the league, only when the page
    // loses focus. The native panel closes without blurring it. Let EE2 save, then wait
    // until its socket has sent the message.
    static let settingsSync = """
        (() => {
            const sockets = new Set();
            const send = WebSocket.prototype.send;
            WebSocket.prototype.send = function (...args) {
                sockets.add(this);
                return send.apply(this, args);
            };
            const pause = ms => new Promise(resolve => setTimeout(resolve, ms));
            window.ee2SaveSettings = async () => {
                window.dispatchEvent(new Event('blur'));
                await pause(0);
                for (let i = 0; i < 50 && [...sockets].some(socket =>
                    socket.readyState === WebSocket.OPEN && socket.bufferedAmount > 0); i++) await pause(10);
            };
        })();
        """

    static let saveSettings = "await window.ee2SaveSettings?.();"

    static let paste = #"""
        const input = document.querySelector('#overlay-window textarea[placeholder][rows="1"]');
        const panel = document.getElementById('price-window');
        if (!input || !panel) return 0;
        input.value = item;
        input.dispatchEvent(new Event('input', { bubbles: true }));
        await Promise.resolve();
        if (!panel.offsetWidth) throw new Error('EE2 did not open the price check');

        // EE2 1.0.101 folds some runes into DPS, defences or pseudo stats.
        // Its Vue FiltersBlock still has the parsed sources and real trade IDs.
        function findFilters(node) {
            const component = node?.component;
            if (component?.type?.name === 'FiltersBlock' && component.props?.item?.rawText === item)
                return component.props;
            if (component) return findFilters(component.subTree);
            if (Array.isArray(node?.children)) {
                for (const child of node.children) {
                    const match = findFilters(child);
                    if (match) return match;
                }
            }
        }
        function restoreRunes(lines) {
            const block = findFilters(document.getElementById('app')?._vnode);
            if (!Array.isArray(block?.item?.statsByType) || !Array.isArray(block.stats) ||
                !Object.isExtensible(block.stats)) return;
            const key = text => text.replace(/[+-]?(?:\d+(?:\.\d+)?|#)/g, '#').toLowerCase();
            for (const {type, stat, sources} of block.item.statsByType) {
                if (type !== 'rune' || !Array.isArray(sources) || !sources.length) continue;
                const tradeId = stat?.trade?.ids?.rune;
                if (!Array.isArray(tradeId) || !tradeId.length || stat.trade.option) continue;
                if (block.stats.some(f => tradeId.some(id => f.tradeId?.includes(id)))) continue;
                const translation = sources[0].stat?.translation;
                if (!translation?.string) continue;
                // EE2 trades damage ranges by their mean. Keep the actual endpoints in the label.
                const text = lines.find(line => key(line) === key(translation.string)) ?? translation.string;
                const sign = translation.negate ? -1 : 1;
                const value = sign * sources.reduce((sum, s) => sum + s.contributes?.value, 0);
                if (!Number.isFinite(value)) continue;
                const better = (stat.better ?? 1) * sign;
                const roll = {
                    value, default: {min: value, max: value}, dp: !!stat.dp || !Number.isInteger(value),
                    isNegated: !!translation.negate, tradeInvert: !!stat.trade.inverted !== !!translation.negate,
                    min: better >= 0 ? value : undefined, max: better <= 0 ? value : undefined
                };
                block.stats.push({tag: 'rune', statRef: stat.ref, tradeId, sources, roll, text, disabled: true});
            }
        }
        const runes = Array.from(item.matchAll(/^(.+) \(rune\)$/gm), match => match[1]);
        const unique = item.split('\n', 2).includes('Rarity: Unique');
        function updateFilters() {
            // Without roll ranges, EE2 treats unique stats as fixed. Reveal them
            // only for an empty list. The Hidden switch replaces the visible list.
            if (unique && panel.innerText.includes('No relevant stats were found')) {
                const hidden = [...panel.querySelectorAll('button')].find(button =>
                    button.textContent.trim() === 'Hidden' && button.querySelector('.fa-toggle-off'));
                hidden?.click();
            }
            if (runes.length) restoreRunes(runes);
        }
        // The first paste can arrive before leagues load. Don't delay showing the panel.
        panel.pendingFilters?.disconnect();
        if (unique || runes.length) {
            if (panel.innerText.includes('Loading leagues')) {
                panel.pendingFilters = new MutationObserver((_, observer) => {
                    if (panel.innerText.includes('Loading leagues')) return;
                    observer.disconnect();
                    delete panel.pendingFilters;
                    updateFilters();
                });
                panel.pendingFilters.observe(panel, {childList: true, subtree: true});
            } else {
                updateFilters();
                await Promise.resolve();
            }
        }
        if (!panel.dataset.watchingClose) {
            panel.dataset.watchingClose = '1';
            new MutationObserver(() => {
                if (!panel.offsetWidth && input.offsetWidth) window.webkit.messageHandlers.priceClosed.postMessage(true);
            }).observe(panel.parentElement, { attributes: true, attributeFilter: ['style'] });
        }
        return panel.offsetWidth;
        """#

    // Closing the native panel also disconnects this browser client from EE2.
    func dismiss() {
        watch?.invalidate()
        watch = nil
        if let web { Self.release(web, save: isVisible) }
        orderOut(nil)
        contentView = nil
        web = nil
        ownerPID = nil
        endpoint = nil
        failure = nil
    }

    /// Settings can only change in a panel the player has seen. Keep that view alive
    /// until EE2 has saved them.
    private static func release(_ view: WKWebView, save: Bool) {
        view.navigationDelegate = nil
        guard save else { view.stopLoading(); return }
        Task {
            _ = try? await view.callAsyncJavaScript(saveSettings, contentWorld: .page)
            view.stopLoading()
        }
    }

    override func close() {
        dismiss()
        super.close()
        onClose?()
    }

    private final class CloseHandler: NSObject, WKScriptMessageHandler {
        weak var panel: EE2Window?
        init(_ panel: EE2Window) { self.panel = panel }
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            if message.frameInfo.isMainFrame, message.webView === panel?.web { panel?.close() }
        }
    }

    private final class FirstMouseWebView: WKWebView {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let url = action.request.url
        if let url, url == endpoint, action.targetFrame?.isMainFrame == true {
            decisionHandler(.allow)
            return
        }
        if let url, url.scheme == "https", action.targetFrame == nil || action.navigationType == .linkActivated {
            NSWorkspace.shared.open(url)
        }
        decisionHandler(.cancel)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if webView === web { failure = error }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        if webView === web { failure = error }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if webView === web { failure = WindowError.notReady }
    }

    enum WindowError: LocalizedError {
        case notRunning, unavailable, notReady
        var errorDescription: String? {
            switch self {
            case .notRunning: return "Open Exiled Exchange 2 first."
            case .unavailable: return "Couldn't find the Exiled Exchange 2 local client. Restart EE2 and try again."
            case .notReady: return "EE2 didn't load its price check. Check Open in Browser in EE2."
            }
        }
    }
}
