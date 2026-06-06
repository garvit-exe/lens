import SwiftUI
import Combine
import AVFoundation

struct ContentView: View {
    @ObservedObject var cameraManager: CameraManager
    @AppStorage("hideAudioMeter") private var hideAudioMeter = false
    @AppStorage("windowShape") private var windowShape = "rectangle"

    var body: some View {
        ZStack {
            CameraPreviewView(session: cameraManager.session, isMirrored: cameraManager.isMirrored)
                .id(cameraManager.selectedCameraID)
                .edgesIgnoringSafeArea(.all)

            VStack {
                HStack {
                    Spacer()
                    
                    Menu {
                        Menu("Camera") {
                            ForEach(cameraManager.availableCameras, id: \.uniqueID) { camera in
                                Button { cameraManager.selectCamera(camera.uniqueID) } label: {
                                    Text((cameraManager.selectedCameraID == camera.uniqueID ? "✓ " : "") + camera.localizedName)
                                }
                            }
                        }
                        
                        Menu("Microphone") {
                            ForEach(cameraManager.availableMics, id: \.uniqueID) { mic in
                                Button { cameraManager.selectMic(mic.uniqueID) } label: {
                                    Text((cameraManager.selectedMicID == mic.uniqueID ? "✓ " : "") + mic.localizedName)
                                }
                            }
                        }
                        
                        Divider()
                        Button("Flip Camera") { cameraManager.isMirrored.toggle() }
                        Button("Take Snapshot") { cameraManager.capturePhoto() }
                        
                    } label: {
                        Image(systemName: "ellipsis")
                            .foregroundColor(.white)
                            .padding(8)
                            .background(Color.black.opacity(0.3))
                            .clipShape(Circle())
                    }
                    .menuStyle(.borderlessButton)
                    .padding(.trailing, windowShape == "circle" ? 45 : 12)
                    .padding(.top, windowShape == "circle" ? 45 : 12)
                }

                Spacer()

                if !hideAudioMeter {
                    HStack {
                        MicLevelView()
                            .padding(.leading, windowShape == "circle" ? 45 : 16)
                            .padding(.bottom, windowShape == "circle" ? 45 : 16)
                        Spacer()
                    }
                }
            }
        }
        .background(.ultraThinMaterial)
        .clipShape(windowShape == "circle" ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: 16)))
        .onChange(of: windowShape) { _, _ in
            FloatingWindowManager.shared.applyShapeAspect()
        }
    }
}
