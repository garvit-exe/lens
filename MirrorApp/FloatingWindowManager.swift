import Cocoa
import SwiftUI

class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

class FloatingWindowManager: NSObject, NSWindowDelegate {

    static let shared = FloatingWindowManager()

    private var window: FloatingPanel?
    private var prefsController: NSWindowController?
    
    private var isResetting = false

    func toggleWindow(from button: NSStatusBarButton?) {
        if let win = window, win.isVisible {
            closeWindow()
        } else {
            showWindow(from: button)
        }
    }

    func showWindow(from button: NSStatusBarButton?) {
        if window == nil { createWindow() }
        guard let window = window else { return }
        
        CameraManager.shared.applyMirrorPreferences()

        let rememberPos = UserDefaults.standard.bool(forKey: "rememberPosition")
        let rememberSize = UserDefaults.standard.bool(forKey: "rememberSize")
        let shape = UserDefaults.standard.string(forKey: "windowShape") ?? "rectangle"

        var w: CGFloat = 360
        var h: CGFloat = 240
        if rememberSize {
            let savedW = CGFloat(UserDefaults.standard.double(forKey: "windowW"))
            let savedH = CGFloat(UserDefaults.standard.double(forKey: "windowH"))
            if savedW > 0 && savedH > 0 { w = savedW; h = savedH }
        }

        if shape == "circle" {
            window.contentAspectRatio = NSSize(width: 1, height: 1)
            w = h
        } else {
            window.contentAspectRatio = NSSize(width: 16, height: 9)
            w = h * (16.0 / 9.0)
        }
        
        window.setContentSize(NSSize(width: w, height: h))

        if rememberPos, UserDefaults.standard.object(forKey: "windowX") != nil {
            let savedX = CGFloat(UserDefaults.standard.double(forKey: "windowX"))
            let savedY = CGFloat(UserDefaults.standard.double(forKey: "windowY"))
            window.setFrameOrigin(NSPoint(x: savedX, y: savedY))
        } else {
            positionWindowUnderStatusItem(button)
        }

        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        CameraManager.shared.startSession()
    }

    func closeWindow() {
        window?.orderOut(nil)
        CameraManager.shared.stopSession()
    }

    private func createWindow() {
        let contentView = ContentView(cameraManager: CameraManager.shared)
        let hosting = NSHostingView(rootView: contentView)

        let panel = FloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 240),
            styleMask:[.borderless, .nonactivatingPanel, .resizable],
            backing: .buffered, defer: false
        )

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = hosting
        
        panel.delegate = self

        self.window = panel
    }
    
    func windowDidMove(_ notification: Notification) { if !isResetting { saveWindowFrame() } }
    func windowDidResize(_ notification: Notification) { if !isResetting { saveWindowFrame() } }

    private func saveWindowFrame() {
        guard let win = window else { return }
        UserDefaults.standard.set(win.frame.origin.x, forKey: "windowX")
        UserDefaults.standard.set(win.frame.origin.y, forKey: "windowY")
        UserDefaults.standard.set(win.frame.size.width, forKey: "windowW")
        UserDefaults.standard.set(win.frame.size.height, forKey: "windowH")
    }
    
    func applyShapeAspect() {
        guard let win = window else { return }
        let shape = UserDefaults.standard.string(forKey: "windowShape") ?? "rectangle"
        let isCircle = shape == "circle"
        
        win.contentAspectRatio = isCircle ? NSSize(width: 1, height: 1) : NSSize(width: 16, height: 9)
        
        var frame = win.frame
        let oldMaxY = frame.maxY
        
        if isCircle {
            frame.size = NSSize(width: frame.height, height: frame.height)
        } else {
            frame.size = NSSize(width: frame.height * (16.0/9.0), height: frame.height)
        }
        
        frame.origin.y = oldMaxY - frame.height
        win.setFrame(frame, display: true, animate: true)
    }

    func resetWindowSize() {
        UserDefaults.standard.removeObject(forKey: "windowW")
        UserDefaults.standard.removeObject(forKey: "windowH")
        
        guard let win = window else { return }
        let shape = UserDefaults.standard.string(forKey: "windowShape") ?? "rectangle"
        let isCircle = shape == "circle"
        
        let targetSize = isCircle ? NSSize(width: 240, height: 240) : NSSize(width: 360, height: 240)
        
        isResetting = true
        var newFrame = win.frame
        let oldMaxY = newFrame.maxY
        newFrame.size = targetSize
        newFrame.origin.y = oldMaxY - targetSize.height
        
        win.setFrame(newFrame, display: true, animate: win.isVisible)
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.isResetting = false }
    }

    func resetWindowPosition() {
        UserDefaults.standard.removeObject(forKey: "windowX")
        UserDefaults.standard.removeObject(forKey: "windowY")
        
        guard let win = window,
              let delegate = NSApp.delegate as? AppDelegate,
              let button = delegate.statusItem.button,
              let windowFrame = button.window else { return }
        
        let buttonFrame = windowFrame.convertToScreen(button.frame)
        
        isResetting = true
        var newFrame = win.frame
        newFrame.origin.x = buttonFrame.midX - newFrame.width / 2
        newFrame.origin.y = buttonFrame.minY - newFrame.height - 6
        
        win.setFrame(newFrame, display: true, animate: win.isVisible)
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.isResetting = false }
    }

    private func positionWindowUnderStatusItem(_ button: NSStatusBarButton?) {
        guard let button = button, let window = window, let windowFrame = button.window else { return }
        let buttonFrame = windowFrame.convertToScreen(button.frame)
        window.setFrameOrigin(NSPoint(x: buttonFrame.midX - window.frame.width / 2, y: buttonFrame.minY - window.frame.height - 6))
    }

    func openPreferences() {
        if prefsController == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 480, height: 440),
                styleMask: [.titled, .closable, .fullSizeContentView],
                backing: .buffered, defer: false
            )
            window.center()
            window.title = "Preferences"
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: PreferencesView())
            
            window.level = .floating
            
            prefsController = NSWindowController(window: window)
        }
        
        guard let pw = prefsController?.window else { return }
        
        if pw.isMiniaturized { pw.deminiaturize(nil) }
        
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        prefsController?.window?.makeKeyAndOrderFront(nil)
        NSApp.setActivationPolicy(.accessory)
        pw.makeKeyAndOrderFront(nil)
    }
}
