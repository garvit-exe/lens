import Cocoa
import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {

    var statusItem: NSStatusItem!
    var menu: NSMenu!

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        guard let button = statusItem.button else { return }

        button.target = self
        button.action = #selector(handleClick(_:))
        button.sendAction(on:[.leftMouseUp, .rightMouseUp])

        menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Preferences...", action: #selector(openPreferences), keyEquivalent: ","))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q"))
        
        updateIcon()
        
        NotificationCenter.default.addObserver(self, selector: #selector(updateIcon), name: UserDefaults.didChangeNotification, object: nil)
    }

    @objc func updateIcon() {
        DispatchQueue.main.async {
            let type = UserDefaults.standard.string(forKey: "menuIcon") ?? "camera"
            
            if type == "custom", let data = UserDefaults.standard.data(forKey: "customIconData"), let image = NSImage(data: data) {
                let resized = NSImage(size: NSSize(width: 18, height: 18))
                resized.lockFocus()
                image.draw(in: NSRect(x: 0, y: 0, width: 18, height: 18))
                resized.unlockFocus()
                resized.isTemplate = true
                
                self.statusItem.button?.image = resized
            } else {
                self.statusItem.button?.image = NSImage(systemSymbolName: type, accessibilityDescription: nil)
            }
        }
    }

    @objc func handleClick(_ sender: AnyObject?) {
        guard let event = NSApp.currentEvent else { return }

        if event.type == .rightMouseUp {
            statusItem.menu = menu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
            return
        }

        if event.type == .leftMouseUp {
            FloatingWindowManager.shared.toggleWindow(from: statusItem.button)
        }
    }

    @objc func openPreferences() {
        FloatingWindowManager.shared.openPreferences()
    }

    @objc func quitApp() {
        NSApp.terminate(nil)
    }
}
