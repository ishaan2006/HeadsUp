import AudioToolbox
import Foundation

@MainActor
public final class AlertController {
    private var lastState: HazardState?
    public init() {}

    public func announce(_ state: HazardState) {
        guard state != lastState else { return }
        lastState = state
        switch state {
        case .caution: AudioServicesPlaySystemSound(1057)
        case .urgent: AudioServicesPlaySystemSound(1005)
        case .sensorUncertain: AudioServicesPlaySystemSound(1053)
        case .tracking, .paused: break
        }
    }
}
