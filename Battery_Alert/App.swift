// App.swift
// BatteryGuard
// Hauptentry für Menüleisten-App (LSUIElement)

import SwiftUI
import AppKit
import Combine

@main
struct BatteryGuardApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Settings { EmptyView() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var monitor = BatteryMonitor()
    private var cancellables = Set<AnyCancellable>()
    private var blinkTimer: Timer?
    private var isBlinkVisible = true

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Die App arbeitet bewusst nur in der Menüleiste und bekommt kein Dock-Symbol.
        NSApplication.shared.setActivationPolicy(.accessory)

        configureStatusItem()
        bindMonitorUpdates()
        observeSystemWake()
        configurePopover()
    }

    deinit {
        blinkTimer?.invalidate()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    // MARK: - Setup
    private func configureStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.imagePosition = .imageLeading
            button.action = #selector(togglePopover(_:))
            button.target = self
            updateStatusItem()
        }
    }

    private func bindMonitorUpdates() {
        monitor.$currentState
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.updateStatusItem() }
            .store(in: &cancellables)

        monitor.$isAlarmActive
            .receive(on: RunLoop.main)
            .sink { [weak self] isActive in self?.setBlinking(isActive) }
            .store(in: &cancellables)
    }

    private func observeSystemWake() {
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(systemDidWake(_:)),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
    }

    private func configurePopover() {
        popover = NSPopover()
        popover.behavior = .transient
        popover.contentSize = NSSize(width: 400, height: 650)
        popover.contentViewController = NSHostingController(rootView: MenuBarView(monitor: monitor))
    }

    // MARK: - Statusleisten-Anzeige
    private func updateStatusItem() {
        guard let button = statusItem?.button else { return }

        let state = monitor.currentState
        let symbolName = batterySymbolName(for: state)

        if monitor.isAlarmActive {
            button.image = alarmStatusImage(symbolName: symbolName, percentage: state.percentage)
            button.title = ""
            button.contentTintColor = nil
            button.alphaValue = 1.0
        } else {
            let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "BatteryGuard \(state.percentage)%")
            image?.isTemplate = true
            button.image = image
            button.title = "\(state.percentage)%"
            button.contentTintColor = nil
            button.alphaValue = 1.0
        }

        button.toolTip = statusToolTip(for: state)
    }

    private func setBlinking(_ isActive: Bool) {
        // Im Alarmzustand wird das rote Badge periodisch neu gezeichnet.
        if isActive {
            guard blinkTimer == nil else {
                updateStatusItem()
                return
            }

            isBlinkVisible = true
            updateStatusItem()
            blinkTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                guard let self else { return }
                self.isBlinkVisible.toggle()
                self.updateStatusItem()
            }
        } else {
            blinkTimer?.invalidate()
            blinkTimer = nil
            isBlinkVisible = true
            updateStatusItem()
        }
    }

    private func alarmStatusImage(symbolName: String, percentage: Int) -> NSImage {
        // NSStatusItem kann SwiftUI nicht direkt rendern; darum entsteht das Alarm-Badge als NSImage.
        let size = NSSize(width: 62, height: 22)
        let image = NSImage(size: size)
        image.lockFocus()

        let bounds = NSRect(origin: .zero, size: size)
        let backgroundColor = isBlinkVisible ? NSColor.systemRed : NSColor.controlAccentColor.withAlphaComponent(0.35)
        backgroundColor.setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6).fill()

        if let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) {
            let configuration = NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
                .applying(.init(paletteColors: [.white]))
            symbol.withSymbolConfiguration(configuration)?.draw(
                in: NSRect(x: 6, y: 4, width: 16, height: 14),
                from: .zero,
                operation: .sourceOver,
                fraction: 1
            )
        }

        let text = "\(percentage)%" as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.white
        ]
        text.draw(in: NSRect(x: 25, y: 3, width: 32, height: 16), withAttributes: attributes)

        image.unlockFocus()
        image.isTemplate = false
        image.accessibilityDescription = "BatteryGuard Alarm \(percentage)%"
        return image
    }

    private func statusToolTip(for state: BatteryState) -> String {
        if monitor.isAlarmActive {
            return "BatteryGuard: Alarm, \(state.percentage)%"
        }

        return state.isOnACPower ? "BatteryGuard: Netzbetrieb, \(state.percentage)%" : "BatteryGuard: Akkubetrieb, \(state.percentage)%"
    }

    private func batterySymbolName(for state: BatteryState) -> String {
        if state.isOnACPower || state.isCharging {
            return "battery.100.bolt"
        }

        switch state.percentage {
        case 0..<20:
            return "battery.0"
        case 20..<40:
            return "battery.25"
        case 40..<65:
            return "battery.50"
        case 65..<90:
            return "battery.75"
        default:
            return "battery.100"
        }
    }

    // MARK: - Aktionen
    @objc private func systemDidWake(_ notification: Notification) {
        monitor.handleSystemWake()
    }

    @objc private func togglePopover(_ sender: Any?) {
        if let button = statusItem.button {
            if popover.isShown {
                popover.performClose(sender)
            } else {
                popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            }
        }
    }
}
