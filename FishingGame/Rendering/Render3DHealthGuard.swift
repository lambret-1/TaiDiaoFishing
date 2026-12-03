import Foundation
import Metal
import SwiftUI

/// 3D 健康守卫：两道判活闸——
/// 1. 启动判活：`MTLCreateSystemDefaultDevice()` 为 nil 说明设备拿不到 Metal 默认设备，立即回落 2D；
/// 2. 首帧看门狗：进入 3D 后 2.0s 内 `RenderDiagnostics` 渲染帧计数仍为 0，视为 3D 场景未起帧，回落 2D。
///
/// 为什么由守卫统一收口：判活失败的回落动作（写偏好、记原因、会话内只提示一次）与场景解耦，
/// GameView 只订阅 `fallbackThisSession` 展示非阻断提示，不改 GameViewModel 的判定与 HUD 行为。
final class Render3DHealthGuard: ObservableObject {

    static let shared = Render3DHealthGuard()

    /// 进入 3D 后等待首帧的最长时间（s）：超时仍无渲染帧即判 3D 不可用
    private let watchdogSeconds: TimeInterval = 2.0

    /// 首帧看门狗令牌：拿到第一帧后清空，超时回调发现令牌变了就放弃判定，避免误伤正常场景。
    private var watchdogToken: UUID?
    /// Metal 探测只做一次：判活结果在单次会话内不变，避免重复回落。
    private var didProbeMetal = false

    /// 本次会话是否已发生 3D → 2D 回落（驱动 GameView 顶部一次性提示条）。
    @Published private(set) var fallbackThisSession = false

    private init() {}

    /// 进入对局时调用：仅在当前选择 3D 时判活；2D 路径不探测、不回落。
    func evaluate() {
        guard RendererMode.current == .scene3d else { return }
        guard !didProbeMetal else { return }
        didProbeMetal = true

        // 判活一：设备无可用 Metal 默认设备 → 立即回落 2D。
        guard MTLCreateSystemDefaultDevice() != nil else {
            recordFallback(reason: "no-metal-device")
            return
        }

        // 判活二：首帧看门狗。主队列延迟回看诊断帧计数；期间场景出帧会调 markAlive() 作废令牌。
        let token = UUID()
        watchdogToken = token
        let delay = watchdogSeconds
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.watchdogToken == token else { return }
            self.watchdogToken = nil
            if RenderDiagnostics.shared.renderedFrameCount == 0 {
                self.recordFallback(reason: "first-frame-timeout")
            }
        }
    }

    /// 场景产出第一帧后调用：撤销看门狗，确认 3D 已正常起帧。
    func markAlive() {
        watchdogToken = nil
    }

    /// 回落收口：写 2D 偏好并记录原因，同时置位会话内回落标记供提示条消费。
    private func recordFallback(reason: String) {
        RenderPreference.fallbackToSpriteKit(reason: reason)
        if Thread.isMainThread {
            fallbackThisSession = true
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.fallbackThisSession = true
            }
        }
    }
}
