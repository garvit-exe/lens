import AVFoundation
import AppKit
import Combine

class CameraManager: NSObject, ObservableObject, AVCaptureAudioDataOutputSampleBufferDelegate, AVCapturePhotoCaptureDelegate, @unchecked Sendable {

    static let shared = CameraManager()

    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let audioOutput = AVCaptureAudioDataOutput()
    private let queue = DispatchQueue(label: "camera.queue")
    
    private var currentVideoInput: AVCaptureDeviceInput?
    private var currentAudioInput: AVCaptureDeviceInput?
    
    @Published var micLevel: Float = 0
    
    @Published var isMirrored: Bool = true {
        didSet { UserDefaults.standard.set(isMirrored, forKey: "lastUsedMirrorState") }
    }

    @Published var availableCameras: [AVCaptureDevice] = []
    @Published var availableMics: [AVCaptureDevice] = []
    
    @Published var selectedCameraID: String = ""
    @Published var selectedMicID: String = ""

    private var smoothedAudioLevel: Float = 0

    override init() {
        super.init()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.refreshDevices() }
        setupSession()
        
        NotificationCenter.default.addObserver(self, selector: #selector(refreshDevices), name: AVCaptureDevice.wasConnectedNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(refreshDevices), name: AVCaptureDevice.wasDisconnectedNotification, object: nil)
    }
    
    func applyMirrorPreferences() {
        let behavior = UserDefaults.standard.string(forKey: "mirrorBehavior") ?? "alwaysMirrored"
        if behavior == "alwaysMirrored" {
            isMirrored = true
        } else if behavior == "alwaysNormal" {
            isMirrored = false
        } else {
            isMirrored = UserDefaults.standard.bool(forKey: "lastUsedMirrorState")
        }
    }

    @objc private func refreshDevices() {
        DispatchQueue.main.async {
            var videoTypes: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera, .external]
            if #available(macOS 13.0, *) { videoTypes.append(.continuityCamera) }
            self.availableCameras = AVCaptureDevice.DiscoverySession(deviceTypes: videoTypes, mediaType: .video, position: .unspecified).devices
            self.availableMics = AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified).devices
        }
    }

    private func setupSession() {
        queue.async {
            self.session.beginConfiguration()
            self.session.sessionPreset = .medium

            if let videoDevice = AVCaptureDevice.default(for: .video), let videoInput = try? AVCaptureDeviceInput(device: videoDevice), self.session.canAddInput(videoInput) {
                self.session.addInput(videoInput)
                self.currentVideoInput = videoInput
                DispatchQueue.main.async { self.selectedCameraID = videoDevice.uniqueID }
            }

            if let audioDevice = AVCaptureDevice.default(for: .audio), let audioInput = try? AVCaptureDeviceInput(device: audioDevice), self.session.canAddInput(audioInput) {
                self.session.addInput(audioInput)
                self.currentAudioInput = audioInput
                DispatchQueue.main.async { self.selectedMicID = audioDevice.uniqueID }
            }

            if self.session.canAddOutput(self.photoOutput) { self.session.addOutput(self.photoOutput) }
            if self.session.canAddOutput(self.audioOutput) {
                self.session.addOutput(self.audioOutput)
                self.audioOutput.setSampleBufferDelegate(self, queue: DispatchQueue(label: "audio.level.queue"))
            }

            self.session.commitConfiguration()
        }
    }

    func selectCamera(_ id: String) {
        guard id != selectedCameraID else { return }
        selectedCameraID = id
        queue.async {
            guard let device = self.availableCameras.first(where: { $0.uniqueID == id }), let newInput = try? AVCaptureDeviceInput(device: device) else { return }
            self.session.beginConfiguration()
            if let current = self.currentVideoInput { self.session.removeInput(current) }
            if self.session.canAddInput(newInput) {
                self.session.addInput(newInput)
                self.currentVideoInput = newInput
            } else if let fallback = self.currentVideoInput {
                self.session.addInput(fallback)
                DispatchQueue.main.async { self.selectedCameraID = fallback.device.uniqueID }
            }
            self.session.commitConfiguration()
        }
    }

    func selectMic(_ id: String) {
        guard id != selectedMicID else { return }
        selectedMicID = id
        queue.async {
            guard let device = self.availableMics.first(where: { $0.uniqueID == id }), let newInput = try? AVCaptureDeviceInput(device: device) else { return }
            self.session.beginConfiguration()
            if let current = self.currentAudioInput { self.session.removeInput(current) }
            if self.session.canAddInput(newInput) {
                self.session.addInput(newInput)
                self.currentAudioInput = newInput
            } else if let fallback = self.currentAudioInput {
                self.session.addInput(fallback)
                DispatchQueue.main.async { self.selectedMicID = fallback.device.uniqueID }
            }
            self.session.commitConfiguration()
        }
    }

    func startSession() { queue.async { if !self.session.isRunning { self.session.startRunning() } } }

    func stopSession() {
        queue.async { if self.session.isRunning { self.session.stopRunning() } }
        DispatchQueue.main.async { self.micLevel = 0 }
    }

    func capturePhoto() { photoOutput.capturePhoto(with: AVCapturePhotoSettings(), delegate: self) }

    nonisolated func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard !UserDefaults.standard.bool(forKey: "hideAudioMeter") else { return }
        guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer), let formatDesc = CMSampleBufferGetFormatDescription(sampleBuffer), let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(formatDesc) else { return }

        var length = 0, totalLength = 0
        var dataPointer: UnsafeMutablePointer<Int8>?
        CMBlockBufferGetDataPointer(blockBuffer, atOffset: 0, lengthAtOffsetOut: &length, totalLengthOut: &totalLength, dataPointerOut: &dataPointer)
        guard let data = dataPointer, totalLength > 0 else { return }

        let isFloat = (asbd.pointee.mFormatFlags & kAudioFormatFlagIsFloat) != 0
        var rms: Float = 0.0

        if isFloat {
            let sampleCount = totalLength / MemoryLayout<Float32>.size
            let samples = UnsafeBufferPointer(start: data.withMemoryRebound(to: Float32.self, capacity: sampleCount) { $0 }, count: sampleCount)
            var sum: Float = 0
            for i in 0..<sampleCount { sum += samples[i] * samples[i] }
            rms = sqrt(sum / Float(sampleCount))
        } else {
            let sampleCount = totalLength / MemoryLayout<Int16>.size
            let samples = UnsafeBufferPointer(start: data.withMemoryRebound(to: Int16.self, capacity: sampleCount) { $0 }, count: sampleCount)
            var sum: Float = 0
            for i in 0..<sampleCount { let sample = Float(samples[i]) / 32767.0; sum += sample * sample }
            rms = sqrt(sum / Float(sampleCount))
        }
        
        let db = rms > 0 ? 20 * log10(rms) : -100.0
        var level = (db - -45.0) / (0.0 - -45.0)
        level = max(0.0, min(level, 1.0))
        if level < 0.05 { level = 0 }

        DispatchQueue.main.async {
            let manager = CameraManager.shared
            manager.smoothedAudioLevel = level > manager.smoothedAudioLevel ? level : manager.smoothedAudioLevel * 0.85
            AudioMeterTracker.shared.level = manager.smoothedAudioLevel < 0.02 ? 0 : manager.smoothedAudioLevel
        }
    }

    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard let data = photo.fileDataRepresentation() else { return }
        DispatchQueue.main.async {
            guard let image = NSImage(data: data), let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let jpeg = rep.representation(using: .jpeg, properties: [:]) else { return }
            if UserDefaults.standard.bool(forKey: "autoSaveSnapshots") {
                if let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first {
                    let formatter = DateFormatter()
                    formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
                    try? jpeg.write(to: downloads.appendingPathComponent("MirrorApp_\(formatter.string(from: Date())).jpg"))
                }
            } else {
                let panel = NSSavePanel()
                panel.nameFieldStringValue = "snapshot.jpg"
                panel.level = .floating
                panel.begin { response in if response == .OK, let url = panel.url { try? jpeg.write(to: url) } }
            }
        }
    }
}
