import UIKit

// MARK: - 震动

/// v1.4.0（议题一 S-02）：文字报点删除后，震动是玩家唯一可依赖的即时提示之一，
/// 故改为常驻发生器 + prepare() 预热，消除首次触发的 Taptic 启动延迟。
enum Haptics {

    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let notification = UINotificationFeedbackGenerator()

    private static var enabled: Bool {
        UserDefaults.standard.object(forKey: "hapticsOn") == nil
            ? true
            : UserDefaults.standard.bool(forKey: "hapticsOn")
    }

    /// 开钓前预热（必须在主线程）
    static func prepare() {
        medium.prepare()
        light.prepare()
        heavy.prepare()
        notification.prepare()
    }

    /// 真口漂相出现：中等力度轻震（提示三件套之一；声音提示已按会二决议移除）
    static func biteTick() {
        guard enabled else { return }
        medium.impactOccurred()
        medium.prepare()
    }

    /// 中鱼
    static func hooked() {
        guard enabled else { return }
        notification.notificationOccurred(.success)
        notification.prepare()
    }

    /// 空竿 / 吐饵
    static func miss() {
        guard enabled else { return }
        light.impactOccurred()
        light.prepare()
    }

    /// 惊鱼
    static func scare() {
        guard enabled else { return }
        heavy.impactOccurred()
        heavy.prepare()
    }
}
