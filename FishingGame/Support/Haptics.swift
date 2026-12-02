import UIKit

// MARK: - 震动

enum Haptics {

    private static var enabled: Bool {
        UserDefaults.standard.object(forKey: "hapticsOn") == nil
            ? true
            : UserDefaults.standard.bool(forKey: "hapticsOn")
    }

    /// 真口漂相出现：中等力度轻震（提示三件套之一；声音提示已按会二决议移除）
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
