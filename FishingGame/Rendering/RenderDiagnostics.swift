import Foundation
import QuartzCore
import SwiftUI
import UIKit

/// 诊断导出失败的可读错误：不静默吞掉，HUD 弹 alert 展示给调试者。
enum RenderDiagnosticsExportError: Error, LocalizedError {
    case storageUnavailable
    case encodingFailed

    var errorDescription: String? {
        switch self {
        case .storageUnavailable: return "无法访问 App 沙盒 Documents 目录"
        case .encodingFailed: return "诊断 JSON 编码失败"
        }
    }
}

/// R1 运行时可观测（议题五）：FPS（1s 滑动均值 + p95 帧时间）、最近一次输入延迟、当前 renderer；
/// R3 补充鱼节点数 / 估算 draw call / LOD 与占位 billboard 标记，并可导出 JSON 到沙盒。
/// 只在 Debug HUD 开启时累积；数据可导出为文本或 JSON，便于真机验收 T-02。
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

    // MARK: R3 场景统计

    /// 当前场景内可见鱼体节点数（未中鱼时必须为 0）。
    @Published private(set) var fishNodeCount: Int = 0
    /// 估算 draw call 数（来自 rig 统计）。
    @Published private(set) var estimatedDrawCalls: Int = 0
    /// 当前 LOD 标签（lod0 / lod1 / lod2）。
    @Published private(set) var lodLabel: String = "lod0"
    /// 是否为 LOD2 双面 billboard 占位（USDZ 替换槽位）。
    @Published private(set) var placeholderBillboard: Bool = false
    /// 累计渲染帧数（只读）：供 3D 健康守卫首帧看门狗判活使用。
    @Published private(set) var renderedFrameCount: Int = 0

    // MARK: R5 长线上下文（水域 / 装备档 / 画质档）

    /// 当前水域 id（pond / reservoir / giant）。
    @Published private(set) var zoneID: String = WaterZone.pond.rawValue
    /// 当前穿戴竿 / 线 / 漂归档 id（与 `RodTier.itemID` 等对齐）。
    @Published private(set) var rodTier: String = ""
    @Published private(set) var lineTier: String = ""
    @Published private(set) var bobberTier: String = ""
    /// 当前画质档（low / medium / high）。
    @Published private(set) var qualityTier: String = QualityTier.current.rawValue

    private var frameTimes: [Double] = []            // 最近 120 帧（ms）
    private let p95Window = 120
    private var windowStart: CFTimeInterval = 0
    private var framesInWindow = 0
    private var lastFrame: CFTimeInterval = 0
    private var pendingInput: CFTimeInterval?

    private init() {}

    /// 诊断遥测用硬件标识（只读采集；不参与渲染决策、默认选择或推荐文案）。
    private static var diagnosticHardwareModel: String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let mirror = Mirror(reflecting: systemInfo.machine)
        return mirror.children.reduce(into: "") { result, element in
            guard let value = element.value as? Int8, value != 0 else { return }
            result.append(Character(UnicodeScalar(UInt8(value))))
        }
    }

    // MARK: - 采样

    func frame(now: CFTimeInterval) {
        // 累计渲染帧计数：健康守卫据此判断 3D 场景是否在看门狗宽限内真正起帧。
        renderedFrameCount += 1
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

    /// 每帧由 3D 场景回写鱼节点数与估算 draw call；负值兜底为 0。
    func setSceneStats(fishNodes: Int, drawCalls: Int) {
        fishNodeCount = max(0, fishNodes)
        estimatedDrawCalls = max(0, drawCalls)
    }

    /// 回写当前 LOD 与占位 billboard 标记（JSON `scene` 段使用）。
    func setSceneLOD(label: String, placeholderBillboard: Bool) {
        lodLabel = label
        self.placeholderBillboard = placeholderBillboard
    }

    /// 回写当前水域。
    func setZone(_ zone: WaterZone) {
        zoneID = zone.rawValue
    }

    /// 回写当前三件套档位归档 id。
    func setGear(rod: RodTier, line: LineTier, bobber: BobberTier) {
        rodTier = rod.itemID
        lineTier = line.itemID
        bobberTier = bobber.itemID
    }

    /// 回写画质档。
    func setQualityTier(_ tier: QualityTier) {
        qualityTier = tier.rawValue
    }

    private func percentile95(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let index = min(sorted.count - 1, Int(Double(sorted.count) * 0.95))
        return sorted[index]
    }

    // MARK: - 文本导出（保留原有纯文本能力）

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
        鱼节点数：\(fishNodeCount)
        估算 Draw Call：\(estimatedDrawCalls)
        LOD：\(lodLabel)\(placeholderBillboard ? "（占位 billboard）" : "")
        水域：\(zoneID)
        装备：\(rodTier) / \(lineTier) / \(bobberTier)
        画质档：\(qualityTier)
        """
    }

    // MARK: - JSON 导出

    /// 导出诊断 JSON 字符串；编码失败时返回带错误标记的最小合法 JSON，不抛异常。
    func exportJSON() -> String {
        let info = Bundle.main.infoDictionary
        let appVersion = info?["CFBundleShortVersionString"] as? String ?? "unknown"
        let build = info?["CFBundleVersion"] as? String ?? "unknown"

        let device: [String: String] = [
            // 硬件标识（如 iPhone15,3），区别于 UIDevice.current.model 的通用机型名。
            "model": Self.diagnosticHardwareModel,
            "name": UIDevice.current.name,
            "system": UIDevice.current.systemName,
            "systemVersion": UIDevice.current.systemVersion
        ]
        let perf: [String: Any] = [
            "fpsAvg": fps,
            "p95FrameMs": p95FrameMs,
            "inputLatencyMs": lastInputLatencyMs,
            "samples": frameTimes.count
        ]
        let scene: [String: Any] = [
            "fishNodeCount": fishNodeCount,
            "estimatedDrawCalls": estimatedDrawCalls,
            "lod": lodLabel,
            "placeholderBillboard": placeholderBillboard
        ]
        let gear: [String: String] = [
            "rod": rodTier,
            "line": lineTier,
            "bobber": bobberTier
        ]
        // 真机复测清单：模拟器无法覆盖手感 / 观感，逐条标注待复核项（机型信息仅作遥测，不参与渲染决策）。
        let notes: [String] = [
            "FPS / p95 帧时间需在真机 60fps 工况下复测",
            "LOD 切换距离（近 3m / 远 6m）需真机目测核对",
            "水花颗粒数量与扩散观感需真机逐帧复核",
            "水下鱼影剪影 alpha 与水体明度对比需真机截图比对",
            "3D 路径在真机需复核水面档位与会话回落 2D 表现"
        ]
        let payload: [String: Any] = [
            "schema": "taidiao-render-diagnostics",
            "schemaVersion": 1,
            "generatedAt": Self.isoFormatter.string(from: Date()),
            "app": ["version": appVersion, "build": build],
            "device": device,
            "renderer": rendererName,
            "waterQuality": WaterQualityChoice.current.rawValue,
            "zone": zoneID,
            "gear": gear,
            "qualityTier": qualityTier,
            "perf": perf,
            "scene": scene,
            "notes": notes
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload,
                                                     options: [.prettyPrinted, .sortedKeys]),
              let text = String(data: data, encoding: .utf8) else {
            return "{\"schema\":\"taidiao-render-diagnostics\",\"schemaVersion\":1,\"error\":\"encoding-failed\"}"
        }
        return text
    }

    /// 写入 App 沙盒 Documents，文件名 `RenderDiagnostics-<yyyyMMdd-HHmmss>.json`，返回文件 URL。
    func exportToSandbox() throws -> URL {
        guard let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            throw RenderDiagnosticsExportError.storageUnavailable
        }
        let stamp = Self.fileStampFormatter.string(from: Date())
        let url = dir.appendingPathComponent("RenderDiagnostics-\(stamp).json")
        guard let data = exportJSON().data(using: .utf8) else {
            throw RenderDiagnosticsExportError.encodingFailed
        }
        try data.write(to: url, options: .atomic)
        return url
    }

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let fileStampFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f
    }()
}

/// Debug HUD 开关与展示（R1）：设置页长按版本号 1s 切换。
struct DebugHUDView: View {

    @ObservedObject private var diag = RenderDiagnostics.shared
    @State private var showTextShare = false
    @State private var exportedURL: URL?
    @State private var showJSONShare = false
    @State private var exportError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // 文本区点击仍走原有纯文本导出；诊断按钮是独立 44pt 命中区，不与文本手势冲突。
            VStack(alignment: .leading, spacing: 2) {
                Text("FPS \(String(format: "%.1f", diag.fps)) · p95 \(String(format: "%.1f", diag.p95FrameMs))ms")
                Text("IN \(String(format: "%.1f", diag.lastInputLatencyMs))ms · \(diag.rendererName)")
                Text("鱼 \(diag.fishNodeCount) · DC \(diag.estimatedDrawCalls) · \(diag.lodLabel)")
            }
            .onTapGesture { showTextShare = true }

            Button {
                do {
                    exportedURL = try diag.exportToSandbox()
                    showJSONShare = true
                } catch {
                    exportError = error.localizedDescription
                }
            } label: {
                Label("导出诊断", systemImage: "arrow.down.doc")
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 8)
                    .frame(minHeight: 44)
            }
        }
        .foregroundColor(.white)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.black.opacity(0.55))
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .sheet(isPresented: $showTextShare) {
            ExportSheet(text: diag.exportText())
        }
        .sheet(isPresented: $showJSONShare) {
            if let url = exportedURL {
                JSONShareSheet(url: url)
            }
        }
        .alert("导出失败",
               isPresented: Binding(
                get: { exportError != nil },
                set: { if !$0 { exportError = nil } }
               )) {
            Button("好", role: .cancel) { exportError = nil }
        } message: {
            Text(exportError ?? "未知错误")
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("调试面板，点击文本导出纯数据，按钮导出诊断 JSON")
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

/// JSON 导出面板：文件已落沙盒，通过 ShareLink 分享 URL。
struct JSONShareSheet: View {

    @Environment(\.dismiss) private var dismiss
    let url: URL

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text("诊断 JSON 已写入沙盒")
                        .font(.system(size: 14, weight: .semibold))
                    Text(url.lastPathComponent)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(.secondary)
                    Text("可通过分享面板保存到文件或发送给调试设备。")
                        .font(.system(size: 12))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationTitle("导出诊断 JSON")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("完成") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    ShareLink(item: url) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("分享诊断 JSON")
                }
            }
        }
    }
}
