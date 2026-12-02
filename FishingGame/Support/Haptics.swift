import UIKit
import AudioToolbox

// MARK: - 震动

enum Haptics {

    private static var enabled: Bool {
        UserDefaults.standard.object(forKey: "hapticsOn") == nil
            ? true
            : UserDefaults.standard.bool(forKey: "hapticsOn")
    }

    /// 真口漂相出现：中等力度，提示眼神跟上
    static func biteTick() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    /// 中鱼
    static func hooked() {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    /// 空竿 / 吐饵
    static func miss() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    /// 惊鱼
    static func scare() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
    }
}

// MARK: - 系统音效

enum SFX {

    private static var enabled: Bool {
        UserDefaults.standard.object(forKey: "soundOn") == nil
            ? true
            : UserDefaults.standard.bool(forKey: "soundOn")
    }

    /// 真口出现
    static func tick() {
        guard enabled else { return }
        AudioServicesPlaySystemSound(1057)
    }

    /// 中鱼水花
    static func splash() {
        guard enabled else { return }
        AudioServicesPlaySystemSound(1336)
    }

    /// 惊鱼
    static func scare() {
        guard enabled else { return }
        AudioServicesPlaySystemSound(1054)
    }
}
