import Foundation
import QuartzCore
import SwiftUI
import UIKit

/// R1 运行时可观测（议题五）：FPS（1s 滑动均值 + p95 帧时间）、最近一次输入延迟、当前 renderer。
/// 只在 Debug HUD 开启时累积；数据可导出为文本，便于真机验收 T-02。
final class RenderDiagnostics: ObservableObject {

    static let shared = RenderDiagnostics()

    /// 1s 滑动均值
    @Published private(set) var fps: Double = 0
    /// 最近 120 帧的 p95 帧时间（ms）
    @Published private(set) var p95FrameMs: Double = 0
    /// 最近一次 touch down → 首帧响应（ms）
    @Published private(set) var lastInputLatencyMs: Double = 0
    /// 当前渲染后端
    @Published private(set) var rendererName: String = RendererMode.current.rawValue
    /// 采样机型（导出用）
    @Published private(set) var deviceModel: String = UIDevice.current.model

    private var frameTimes: [Double] = []            // 最近 120 帧（ms）
    private let p95Window = 120
    private var windowStart: CFTimeInterval = 0
    private var framesInWindow = 0
    private var lastFrame: CFTimeInterval = 0
    private var pendingInput: CFTimeInterval?

    private init() {}

    // MARK: - 采样

    func frame(now: CFTimeInterval) {
        if lastFrame > 0 {
            let ms = (now - lastFrame) * 1000
            frameTimes.append(ms)
            if frameTimes.count > p95Window { frameTimes.removeFirst(frameTimes.count - p95Window) }
            framesInWindow += 1
        }
        lastFrame = now
        if windowStart == 0 { windowStart = now }
        let span = now - windowStart
        if span >= VisualSpec.DebugHUD.windowSec {
            fps = Double(framesInWindow) / span
            framesInWindow = 0
            windowStart = now
            p95FrameMs = percentile95(frameTimes)
        }
        // 输入延迟：记录 touch down 后的第一帧
        if let down = pendingInput {
            lastInputLatencyMs = (now - down) * 1000
            pendingInput = nil
        }
    }

    func inputDown(now: CFTimeInterval = CACurrentMediaTime()) {
        pendingInput = now
    }

    func setRenderer(_ mode: RendererMode) {
        rendererName = mode.rawValue
    }

    private func percentile95(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let index = min(sorted.count - 1, Int(Double(sorted.count) * 0.95))
        return sorted[index]
    }

    // MARK: - 导出

    func exportText() -> String {
        """
        台钓看漂 · Render Diagnostics
        时间：\(Self.formatter.string(from: Date()))
        机型：\(deviceModel) · \(UIDevice.current.systemName) \(UIDevice.current.systemVersion)
        Renderer：\(rendererName)
        FPS（1s 均值）：\(String(format: "%.1f", fps))
        p95 帧时间：\(String(format: "%.1f", p95FrameMs)) ms
        最近输入延迟：\(String(format: "%.1f", lastInputLatencyMs)) ms
        采样帧数：\(frameTimes.count)
        """
    }

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()
}

/// Debug HUD 开关与展示（R1）：设置页长按版本号 1s 切换。
struct DebugHUDView: View {

    @ObservedObject private var diag = RenderDiagnostics.shared
    @State private var showShare = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("FPS \(String(format: "%.1f", diag.fps)) · p95 \(String(format: "%.1f", diag.p95FrameMs))ms")
            Text("IN \(String(format: "%.1f", diag.lastInputLatencyMs))ms · \(diag.rendererName)")
        }
        .font(.system(size: 11, weight: .semibold, design: .monospaced))
        .foregroundColor(.white)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.black.opacity(0.55))
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .onTapGesture { showShare = true }
        .sheet(isPresented: $showShare) {
            ExportSheet(text: diag.exportText())
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("调试面板，点击导出数据")
    }
}

/// 导出面板：纯文本复制/分享
struct ExportSheet: View {

    @Environment(\.dismiss) private var dismiss
    let text: String

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(text)
                    .font(.system(size: 13, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
            .navigationTitle("导出诊断数据")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("完成") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    ShareLink(item: text) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("分享诊断文本")
                }
            }
        }
    }
}
