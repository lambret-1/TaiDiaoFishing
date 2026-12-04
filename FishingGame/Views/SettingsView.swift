import SwiftUI

/// 设置页（独立全屏 fullScreenCover：完成按钮 + 边缘左滑返回）
/// 议题一：L-03 开关文案对齐；S-03 版本读构建注入。
/// 议题二：V-04 提竿入口开关（默认仅点水面）；V-06 调目/钓目可调 + 实时预览露目。
struct SettingsView: View {

    @Environment(\.dismiss) private var dismiss
    @AppStorage("soundOn") private var soundOn = true
    @AppStorage("hapticsOn") private var hapticsOn = true
    @AppStorage("liftButton") private var keepLiftButton = false
    @AppStorage(RendererMode.storageKey) private var rendererMode = RendererMode.spritekit
    @AppStorage(QualityTier.storageKey) private var qualityTier = QualityTier.medium
    @AppStorage("taidiao.lighting") private var lightingPreset = "day"
    @ObservedObject private var diagnostics = RenderDiagnostics.shared
    @AppStorage("debugHUD") private var showDebugHUD = false
    @AppStorage("taidiao.tuning.floatEyes") private var floatEyes = 4
    @AppStorage("taidiao.tuning.fishEyes") private var fishEyes = 2

    private var tuning: TuningSetup {
        TuningSetup(floatEyes: floatEyes, fishEyes: fishEyes)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TuningPreview(tuning: tuning)
                        .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
                    VStack(alignment: .leading, spacing: 8) {
                        LabeledContent("调目（1–8）", value: "\(floatEyes) 目")
                        Slider(value: Binding(
                            get: { Double(floatEyes) },
                            set: { floatEyes = Int($0.rounded()) }
                        ), in: 1...8, step: 1)
                        .accessibilityLabel("调目")
                        .accessibilityValue("\(floatEyes) 目")

                        LabeledContent("钓目（0–8）", value: "\(fishEyes) 目")
                        Slider(value: Binding(
                            get: { Double(fishEyes) },
                            set: { fishEyes = Int($0.rounded()) }
                        ), in: 0...8, step: 1)
                        .accessibilityLabel("钓目")
                        .accessibilityValue("\(fishEyes) 目")
                    }
                    .padding(.vertical, 4)

                    LabeledContent("当前档位", value: tuning.label)
                    LabeledContent("手感", value: tuning.bluntnessText)
                    Text(recommendationText)
                        .font(DS.Typography.rounded(12))
                        .foregroundStyle(DS.Palette.inkDim.swiftUI)
                } header: {
                    Text("漂目（调目 / 钓目）")
                } footer: {
                    Text("调目越高越钝：真口窗口更短；钓目越大越钝：真口幅度变小、黑漂变慢。改动下一杆生效。")
                }

                Section {
                    Toggle("底部保留提竿按钮", isOn: $keepLiftButton)
                    LabeledContent("当前提竿方式", value: keepLiftButton ? "点水面 + 按钮" : "仅点水面")
                } header: {
                    Text("操作")
                } footer: {
                    Text("默认点水面即提竿（左侧 60pt 边缘留给左滑返回手势），按钮仅作兜底。")
                }

                Section {
                    Picker("渲染后端", selection: $rendererMode) {
                        ForEach(RendererMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    if rendererMode == .scene3d {
                        // R4：水面三档能力由 QualityTier.waterQuality 承接，切档即时写入并即时生效。
                        Picker("画质档", selection: $qualityTier) {
                            ForEach(QualityTier.allCases) { tier in
                                Text(tier.displayName).tag(tier)
                            }
                        }
                        Picker("光照预设", selection: $lightingPreset) {
                            ForEach(LightingRig.Preset.allCases) { preset in
                                Text(preset.displayName).tag(preset.rawValue)
                            }
                        }
                    }
                    // 只读行：展示当前机型由默认策略判定出的渲染后端与画质档，不提供修改。
                    LabeledContent("默认渲染策略", value: strategyDescription)
                    if showDebugHUD {
                        // 复用既有输入延迟采样，不新增采集；预算 50ms 对应 input.latencyMax。
                        LabeledContent("实测输入延迟",
                                       value: String(format: "%.1f ms（预算 ≤50ms）",
                                                     diagnostics.lastInputLatencyMs))
                    }
                } header: {
                    Text("画面")
                } footer: {
                    Text("低：无后处理 / 无反射 / 焦散关；中：Tonemap + Bloom + 反射；高：全开含 DOF。3D 为 CR-3D-001 路径；2D 为已验收表现层，3D 不可用时自动回落 2D。")
                }

                Section("反馈") {
                    Toggle("环境与中鱼音效", isOn: $soundOn)
                    Toggle("震动反馈", isOn: $hapticsOn)
                }

                Section("玩法口径") {
                    LabeledContent("真口漂相", value: "顿口 / 顶漂 / 移漂 / 黑漂")
                    LabeledContent("假口漂相", value: "轻点 / 连续点动 / 乱口")
                    LabeledContent("提竿时机", value: "真口果断 · 假口稳住")
                }

                Section("内容") {
                    NavigationLink {
                        CodexView()
                    } label: {
                        Label("图鉴", systemImage: "book")
                    }
                    NavigationLink {
                        AchievementsView()
                    } label: {
                        Label("成就", systemImage: "rosette")
                    }
                    NavigationLink {
                        TasksView()
                    } label: {
                        Label("每日任务", systemImage: "checklist")
                    }
                    NavigationLink {
                        ShopView()
                    } label: {
                        Label("装备商店", systemImage: "creditcard")
                    }
                }

                Section("关于") {
                    LabeledContent("版本", value: AppVersion.display + (showDebugHUD ? " · Debug" : ""))
                        .onLongPressGesture(minimumDuration: VisualSpec.DebugHUD.longPressSec) {
                            showDebugHUD.toggle()
                            RenderDiagnostics.shared.setRenderer(RendererMode.current)
                        }
                    LabeledContent("漂相规则", value: "化绍新教学口径")
                    LabeledContent("工程结构", value: "Paul Hudson 实践")
                }

                Section("数据") {
                    Button("清空渔获记录", role: .destructive) {
                        StatsStore.shared.reset()
                    }
                    .accessibilityHint("清空总尾数、大鱼数与最近渔获，不可撤销")
                }
            }
            .navigationTitle("设置")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("完成") { dismiss() }
                        .font(DS.Typography.rounded(16, weight: .semibold))
                        .frame(minHeight: 44)
                        .accessibilityLabel("完成")
                }
            }
        }
        .gesture(edgeSwipeToDismiss)
    }

    /// 当前机型的默认策略文案：如「A15 及以上 → 3D 中画质」。
    private var strategyDescription: String {
        let model = DeviceTier.hardwareModel
        let renderer = RenderPreference.defaultRenderer(forHardware: model)
        let quality = RenderPreference.defaultQuality(forHardware: model)
        let rendererText = renderer == .scene3d ? "3D" : "2D"
        return "\(RenderPreference.hardwareClass(forHardware: model)) → \(rendererText) \(quality.displayName)画质"
    }

    private var recommendationText: String {
        let casual = TuningSetup.recommended(for: .casual)
        let standard = TuningSetup.recommended(for: .standard)
        let master = TuningSetup.recommended(for: .master)
        return "推荐：休闲 \(casual.label) / 标准 \(standard.label) / 大师 \(master.label)"
    }

    private var edgeSwipeToDismiss: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                if value.startLocation.x < 60, value.translation.width > 120 {
                    dismiss()
                }
            }
    }
}

/// 调钓预览：7 目漂尾 + 水面线，直观显示静止露目（V-06）
private struct TuningPreview: View {

    let tuning: TuningSetup

    private var segments: Int { VisualSpec.Float.eyeSegments }
    private var rest: Int { tuning.restEyes }

    var body: some View {
        HStack(spacing: 14) {
            ZStack(alignment: .bottom) {
                VStack(spacing: 1) {
                    ForEach((0..<segments).reversed(), id: \.self) { index in
                        Rectangle()
                            .fill(index % 2 == 0
                                  ? Color(red: 1.0, green: 0.18, blue: 0.26)
                                  : Color(red: 0.08, green: 0.09, blue: 0.10))
                            .frame(width: 12, height: 12)
                    }
                }
                Rectangle()
                    .fill(Color(red: 0.17, green: 0.43, blue: 0.62).opacity(0.55))
                    .frame(height: 12 * CGFloat(segments - rest) + CGFloat(segments - rest) * 1)
            }
            .frame(width: 44)

            VStack(alignment: .leading, spacing: 4) {
                Text("静止露 \(rest) 目")
                    .font(DS.Typography.rounded(15, weight: .bold))
                    .foregroundStyle(DS.Palette.inkLight.swiftUI)
                Text("漂尾 7 目 · 水下 \(segments - rest) 目")
                    .font(DS.Typography.rounded(12))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI)
                Text("真口幅度 ×\(String(format: "%.2f", tuning.amplitudeScale)) · 窗口 ×\(String(format: "%.2f", tuning.windowScale))")
                    .font(DS.Typography.rounded(11))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}
