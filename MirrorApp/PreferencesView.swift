import SwiftUI
import ServiceManagement
import UniformTypeIdentifiers

struct PreferencesView: View {
    @AppStorage("mirrorBehavior") private var mirrorBehavior = "alwaysMirrored"
    @AppStorage("windowShape") private var windowShape = "rectangle"
    @AppStorage("menuIcon") private var menuIcon = "camera"
    @AppStorage("customIconData") private var customIconData = Data()
    
    @AppStorage("hideAudioMeter") private var hideAudioMeter = false
    @AppStorage("autoSaveSnapshots") private var autoSaveSnapshots = false
    @AppStorage("launchAtLogin") private var launchAtLogin = false
    
    @AppStorage("rememberPosition") private var rememberPosition = false
    @AppStorage("rememberSize") private var rememberSize = false

    var body: some View {
        TabView {
            // MARK: - GENERAL TAB
            Form {
                Section(header: Text("Camera Behavior").font(.headline).padding(.bottom, 4)) {
                    Picker("Mirroring:", selection: $mirrorBehavior) {
                        Text("Always Mirrored").tag("alwaysMirrored")
                        Text("Always Normal").tag("alwaysNormal")
                        Text("Remember Last State").tag("remember")
                    }
                    .pickerStyle(.menu)
                    
                    Toggle("Auto-save snapshots to Downloads folder", isOn: $autoSaveSnapshots)
                }
                .padding(.bottom, 16)
                
                Section(header: Text("System").font(.headline).padding(.bottom, 4)) {
                    Toggle("Launch at Login", isOn: $launchAtLogin)
                        .onChange(of: launchAtLogin) { _, newValue in
                            if newValue { try? SMAppService.mainApp.register() }
                            else { try? SMAppService.mainApp.unregister() }
                        }
                }
            }
            .padding(32)
            .tabItem { Label("General", systemImage: "gear") }
            
            // MARK: - APPEARANCE TAB
            Form {
                Section(header: Text("Window Style").font(.headline).padding(.bottom, 4)) {
                    Picker("Shape:", selection: $windowShape) {
                        Text("Rectangle").tag("rectangle")
                        Text("Circle").tag("circle")
                    }
                    .pickerStyle(.segmented)
                    
                    Toggle("Hide Audio Meter", isOn: $hideAudioMeter)
                        .padding(.top, 4)
                }
                .padding(.bottom, 16)
                
                Section(header: Text("Menu Bar Icon").font(.headline).padding(.bottom, 4)) {
                    HStack(spacing: 16) {
                        ForEach(["camera", "eye", "macwindow"], id: \.self) { icon in
                            Button(action: { menuIcon = icon }) {
                                Image(systemName: icon)
                                    .font(.system(size: 16))
                                    .frame(width: 36, height: 36)
                                    .background(menuIcon == icon ? Color.accentColor : Color(NSColor.controlBackgroundColor))
                                    .foregroundColor(menuIcon == icon ? .white : .primary)
                                    .cornerRadius(8)
                                    .shadow(color: .black.opacity(0.1), radius: 1, y: 1)
                            }
                            .buttonStyle(.plain)
                        }
                        
                        Divider().frame(height: 24)
                        
                        Button(action: { selectCustomIcon() }) {
                            Image(systemName: "photo.badge.plus")
                                .font(.system(size: 16))
                                .frame(width: 36, height: 36)
                                .background(menuIcon == "custom" ? Color.accentColor : Color(NSColor.controlBackgroundColor))
                                .foregroundColor(menuIcon == "custom" ? .white : .primary)
                                .cornerRadius(8)
                                .shadow(color: .black.opacity(0.1), radius: 1, y: 1)
                        }
                        .buttonStyle(.plain)
                        .help("Upload Custom Icon")
                    }
                }
                .padding(.bottom, 16)
                
                Section(header: Text("Window Memory").font(.headline).padding(.bottom, 4)) {
                    HStack(alignment: .top, spacing: 40) {
                        VStack(alignment: .leading, spacing: 8) {
                            Toggle("Remember Position", isOn: $rememberPosition)
                            Button("Reset Position") {
                                FloatingWindowManager.shared.resetWindowPosition()
                            }
                            .buttonStyle(.link)
                        }
                        
                        VStack(alignment: .leading, spacing: 8) {
                            Toggle("Remember Size", isOn: $rememberSize)
                            Button("Reset Size") {
                                FloatingWindowManager.shared.resetWindowSize()
                            }
                            .buttonStyle(.link)
                        }
                    }
                }
            }
            .padding(32)
            .tabItem { Label("Appearance", systemImage: "macwindow") }
            
        }
        .frame(width: 480, height: 460)
        .onAppear { launchAtLogin = SMAppService.mainApp.status == .enabled }
    }
    
    // MARK: - Custom Icon Logic
    private func selectCustomIcon() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.image]
        
        if panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) {
            customIconData = data
            menuIcon = "camera"
            menuIcon = "custom"
        }
    }
}
