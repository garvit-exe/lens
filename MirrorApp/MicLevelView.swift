import SwiftUI
import Combine

class AudioMeterTracker: ObservableObject {
    static let shared = AudioMeterTracker()
    @Published var level: Float = 0
}

struct MicLevelView: View {
    @ObservedObject private var tracker = AudioMeterTracker.shared
    private let segmentCount = 15

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<segmentCount, id: \.self) { index in
                let threshold = Float(index) / Float(segmentCount)
                let isActive = tracker.level > threshold
                
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.white.opacity(isActive ? 1.0 : 0.2))
                    .frame(width: 4, height: 12)
                    .animation(.easeOut(duration: 0.1), value: isActive)
            }
        }
    }
}
