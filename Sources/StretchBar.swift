import AppKit
import ServiceManagement

@main
@MainActor
final class StretchBar: NSObject, NSApplicationDelegate {
    private static let hoverRevealKey = "revealOnHover"
    private static let toggleName = "StretchBar.Toggle"
    private static let spacerName = "StretchBar.Spacer"
    private static let positionPrefix = "NSStatusItem Preferred Position "
    private let defaults = UserDefaults.standard
    private let statusBar = NSStatusBar.system
    private let center = NotificationCenter.default
    private var toggle: NSStatusItem!
    private var spacer: NSStatusItem?
    private var spacerAnchorPosition: Double?
    private var collapseTimer: Timer?
    private var hoverTimer: Timer?
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var menuBarRegions: [NSRect] = []
    private var suppressHover = false
    private var isCollapsed = false

    static func main() {
        let application = NSApplication.shared
        let delegate = StretchBar()
        application.setActivationPolicy(.accessory)
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        defaults.register(defaults: [Self.hoverRevealKey: true])
        updateMenuBarRegions()
        toggle = statusBar.statusItem(withLength: statusBar.thickness)
        toggle.autosaveName = Self.toggleName
        toggle.isVisible = true
        if let button = toggle.button {
            button.target = self
            button.action = #selector(togglePressed(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        if togglePosition == nil {
            installSpacer()
        }

        center.addObserver(
            self, selector: #selector(displaysChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
        setCollapsed(defaults.bool(forKey: "collapseOnLaunch"))
    }

    func applicationWillTerminate(_ notification: Notification) {
        collapseTimer?.invalidate()
        stopHoverMonitoring()
        center.removeObserver(self)
        if let spacer { statusBar.removeStatusItem(spacer) }
        statusBar.removeStatusItem(toggle)
    }

    @objc private func togglePressed(_ button: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            makeMenu().popUp(positioning: nil, at: NSPoint(x: button.bounds.minX, y: button.bounds.minY), in: button)
        } else {
            toggleFromMenu()
        }
    }

    private func setCollapsed(_ collapsed: Bool) {
        isCollapsed = collapsed
        if collapsed {
            installSpacer()
            spacer?.length = collapsedWidth
        } else {
            spacer?.length = 0
        }
        let label = collapsed ? "Mostra le icone" : "Nascondi le icone"
        let arrow = NSImage(systemSymbolName: collapsed ? "chevron.right" : "chevron.left", accessibilityDescription: label)?
            .withSymbolConfiguration(.init(pointSize: 12, weight: .bold))
        arrow?.isTemplate = true
        toggle.button?.image = arrow
        toggle.button?.setAccessibilityLabel(label)
        toggle.button?.toolTip = "\(label) · Clic destro per le opzioni"
        updateHoverMonitoring()
        scheduleCollapse()
    }

    @objc private func displaysChanged() {
        updateMenuBarRegions()
        if isCollapsed { spacer?.length = collapsedWidth }
    }

    private func updateMenuBarRegions() {
        menuBarRegions = NSScreen.screens.map { screen in
            let frame = screen.frame
            let height = max(statusBar.thickness, screen.safeAreaInsets.top) + 6
            return NSRect(x: frame.minX, y: frame.maxY - height, width: frame.width, height: height)
        }
    }

    private func pointerIsNearMenuBar() -> Bool {
        let pointer = NSEvent.mouseLocation
        return menuBarRegions.contains { region in
            pointer.x >= region.minX && pointer.x < region.maxX
                && pointer.y >= region.minY && pointer.y <= region.maxY
        }
    }

    private func updateHoverMonitoring() {
        guard isCollapsed, defaults.bool(forKey: Self.hoverRevealKey) else {
            stopHoverMonitoring()
            return
        }
        guard globalMouseMonitor == nil, localMouseMonitor == nil else { return }

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            self?.mouseMoved()
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { [weak self] event in
            self?.mouseMoved()
            return event
        }
    }

    private func stopHoverMonitoring() {
        hoverTimer?.invalidate()
        hoverTimer = nil
        if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
        globalMouseMonitor = nil
        localMouseMonitor = nil
    }

    private func mouseMoved() {
        guard pointerIsNearMenuBar() else {
            suppressHover = false
            hoverTimer?.invalidate()
            hoverTimer = nil
            return
        }
        guard !suppressHover, hoverTimer == nil else { return }
        hoverTimer = Timer.scheduledTimer(
            timeInterval: 0.18, target: self,
            selector: #selector(revealFromHover), userInfo: nil, repeats: false
        )
    }

    @objc private func revealFromHover() {
        hoverTimer = nil
        guard isCollapsed, !suppressHover, pointerIsNearMenuBar(), NSEvent.pressedMouseButtons == 0 else { return }
        setCollapsed(false)
    }

    private var collapsedWidth: CGFloat {
        let widestScreen = NSScreen.screens.map(\.frame.width).max() ?? 1024
        return min(widestScreen.rounded(.up) + 32, 10_000)
    }

    private var togglePosition: Double? {
        (defaults.object(forKey: Self.positionPrefix + Self.toggleName) as? NSNumber)?.doubleValue
    }

    private func installSpacer() {
        let position = togglePosition
        if let spacer {
            guard position != spacerAnchorPosition else { return }
            statusBar.removeStatusItem(spacer)
        }
        // AppKit stores menu-bar positions as distances ordered from right to left.
        // On first launch the two items are created together in the default order.
        let spacerPositionKey = Self.positionPrefix + Self.spacerName
        if let position {
            defaults.set(position + 1, forKey: spacerPositionKey)
        } else {
            defaults.removeObject(forKey: spacerPositionKey)
        }

        let item = statusBar.statusItem(withLength: 0)
        item.autosaveName = Self.spacerName
        item.isVisible = true
        item.button?.isEnabled = false
        item.button?.alphaValue = 0
        spacer = item
        spacerAnchorPosition = position
    }

    private func scheduleCollapse(retryAfter delay: TimeInterval? = nil) {
        collapseTimer?.invalidate()
        collapseTimer = nil
        let interval = defaults.integer(forKey: "collapseDelay")
        guard !isCollapsed, interval > 0 else { return }

        let timer = Timer(
            timeInterval: delay ?? TimeInterval(interval), target: self,
            selector: #selector(collapseTimerFired), userInfo: nil, repeats: false
        )
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .default)
        collapseTimer = timer
    }

    @objc private func collapseTimerFired() {
        if pointerIsNearMenuBar() {
            scheduleCollapse(retryAfter: 5)
        } else {
            setCollapsed(true)
        }
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu(title: "StretchBar")
        menu.addItem(menuItem(isCollapsed ? "Mostra le icone" : "Nascondi le icone", #selector(toggleFromMenu)))
        let revealOnHover = menuItem("Mostra avvicinando il puntatore", #selector(changeHoverReveal))
        revealOnHover.state = defaults.bool(forKey: Self.hoverRevealKey) ? .on : .off
        menu.addItem(revealOnHover)

        let autoCollapse = NSMenuItem(title: "Nascondi automaticamente", action: nil, keyEquivalent: "")
        let delays = NSMenu()
        for seconds in [0, 5, 15, 30, 60] {
            let item = menuItem(seconds == 0 ? "Mai" : "Dopo \(seconds) secondi", #selector(changeDelay(_:)))
            item.tag = seconds
            item.state = defaults.integer(forKey: "collapseDelay") == seconds ? .on : .off
            delays.addItem(item)
        }
        autoCollapse.submenu = delays
        menu.addItem(autoCollapse)

        let startCollapsed = menuItem("Nascondi le icone all’avvio", #selector(changeStartCollapsed))
        startCollapsed.state = defaults.bool(forKey: "collapseOnLaunch") ? .on : .off
        menu.addItem(startCollapsed)

        let loginStatus = SMAppService.mainApp.status
        let loginTitle = loginStatus == .requiresApproval ? "Approva avvio al login…" : "Apri al login"
        let login = menuItem(loginTitle, #selector(changeLoginItem))
        login.state = loginStatus == .enabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())
        menu.addItem(menuItem("Come spostare le icone…", #selector(showInstructions)))
        menu.addItem(menuItem("Esci da StretchBar", #selector(NSApplication.terminate(_:)), target: NSApp))
        return menu
    }

    private func menuItem(_ title: String, _ action: Selector, target: AnyObject? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = target ?? self
        return item
    }

    @objc private func toggleFromMenu() {
        suppressHover = !isCollapsed && pointerIsNearMenuBar()
        setCollapsed(!isCollapsed)
    }

    @objc private func changeHoverReveal() {
        defaults.set(!defaults.bool(forKey: Self.hoverRevealKey), forKey: Self.hoverRevealKey)
        updateHoverMonitoring()
    }

    @objc private func changeDelay(_ sender: NSMenuItem) {
        defaults.set(sender.tag, forKey: "collapseDelay")
        scheduleCollapse()
    }

    @objc private func changeStartCollapsed() {
        defaults.set(!defaults.bool(forKey: "collapseOnLaunch"), forKey: "collapseOnLaunch")
    }

    @objc private func changeLoginItem() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled:
                try service.unregister()
            case .requiresApproval:
                SMAppService.openSystemSettingsLoginItems()
            default:
                try service.register()
            }
        } catch {
            showAlert("Impossibile modificare l’avvio al login", detail: error.localizedDescription)
        }
    }

    @objc private func showInstructions() {
        setCollapsed(false)
        showAlert(
            "Organizza le icone della barra menu",
            detail: "Tieni premuto ⌘ e trascina a sinistra della freccia le icone da nascondere. "
                + "Sposta a destra le icone che vuoi tenere visibili."
        )
    }

    private func showAlert(_ title: String, detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.addButton(withTitle: "OK")
        if #available(macOS 14, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        alert.runModal()
    }
}

