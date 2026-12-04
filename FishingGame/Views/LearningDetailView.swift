import SwiftUI

/// 学习资料详情页（由目录页 `NavigationStack` push，系统返回按钮 + 边缘手势返回）。
///
/// 进入即写入已读与最近阅读；结论高亮块 → 矢量图解 → 正文 → 要点 → 常见错误 →
/// 关联机制入口。关联跳转：`.tuningSettings` 走 `onOpenTuning`，`.startFishing`
/// 走 `onStartFishing`；`.qualitySettings` 外层未提供闭包，隐藏按钮。
struct LearningDetailView: View {

    let article: LearningArticle

    private let onStartFishing: () -> Void
    private let onOpenTuning: () -> Void

    @ObservedObject private var store = LearningProgressStore.shared

    init(article: LearningArticle,
         onStartFishing: @escaping () -> Void = {},
         onOpenTuning: @escaping () -> Void = {}) {
        self.article = article
        self.onStartFishing = onStartFishing
        self.onOpenTuning = onOpenTuning
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                headerBlock
                conclusionBlock
                LearningDiagramView(diagram: article.diagram)
                bodySection
                pointsSection
                mistakesSection
                relatedSection
            }
            .padding(.horizontal, DS.Spacing.lg)
            .padding(.vertical, DS.Spacing.md)
        }
        .background(
            LinearGradient(
                colors: [DS.Palette.background.swiftUI, DS.Palette.waterDeep.swiftUI],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        )
        .navigationTitle(article.category.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { store.markRead(article.id) }
    }

    // MARK: - 标题

    private var headerBlock: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text(article.category.displayName)
                .font(DS.Typography.rounded(12, weight: .semibold))
                .foregroundStyle(articleCategoryColor.swiftUI)
            Text(article.title)
                .font(DS.Typography.rounded(22, weight: .bold))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
                .fixedSize(horizontal: false, vertical: true)
                .minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(article.category.displayName)，\(article.title)")
    }

    // MARK: - 结论

    private var conclusionBlock: some View {
        HStack(alignment: .top, spacing: DS.Spacing.md) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(DS.Palette.accent.swiftUI)
            Text(article.conclusion)
                .font(DS.Typography.rounded(15, weight: .semibold))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.Palette.accent.swiftUI.opacity(0.14),
                    in: RoundedRectangle(cornerRadius: DS.Radius.md))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("一句话结论：\(article.conclusion)")
    }

    // MARK: - 正文（行高 1.6）

    private var bodySection: some View {
        let bodySize: CGFloat = 15
        return VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            SectionTitle(text: "正文")
            Text(article.body)
                .font(DS.Typography.rounded(bodySize))
                .foregroundStyle(DS.Palette.inkLight.swiftUI.opacity(0.92))
                .lineSpacing(bodySize * 0.6)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("正文：\(article.body)")
        }
    }

    // MARK: - 要点编号列表

    private var pointsSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            SectionTitle(text: "关键要点")
            ForEach(Array(article.points.enumerated()), id: \.offset) { index, point in
                HStack(alignment: .top, spacing: DS.Spacing.md) {
                    Text("\(index + 1)")
                        .font(DS.Typography.rounded(12, weight: .bold))
                        .foregroundStyle(DS.Palette.background.swiftUI)
                        .frame(width: 22, height: 22)
                        .background(DS.Palette.accent.swiftUI, in: Circle())
                    Text(point)
                        .font(DS.Typography.rounded(14))
                        .foregroundStyle(DS.Palette.inkLight.swiftUI.opacity(0.92))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("要点 \(index + 1)：\(point)")
            }
        }
    }

    // MARK: - 常见错误（警示色）

    private var mistakesSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            SectionTitle(text: "常见错误")
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                ForEach(Array(article.mistakes.enumerated()), id: \.offset) { index, mistake in
                    HStack(alignment: .top, spacing: DS.Spacing.sm) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(DS.Palette.danger.swiftUI)
                        Text(mistake)
                            .font(DS.Typography.rounded(14))
                            .foregroundStyle(DS.Palette.inkLight.swiftUI.opacity(0.92))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("错误 \(index + 1)：\(mistake)")
                }
            }
            .padding(DS.Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DS.Palette.danger.swiftUI.opacity(0.12),
                        in: RoundedRectangle(cornerRadius: DS.Radius.md))
            .overlay(
                RoundedRectangle(cornerRadius: DS.Radius.md)
                    .strokeBorder(DS.Palette.danger.swiftUI.opacity(0.35), lineWidth: 1)
            )
        }
    }

    // MARK: - 关联机制入口

    @ViewBuilder
    private var relatedSection: some View {
        // ViewBuilder 里不能用 guard-else 返回 EmptyView；用 if let 包住 switch 才是合法分支。
        if let related = article.related, related != .qualitySettings {
            switch related {
            case .tuningSettings:
                relatedButton(title: related.displayName,
                              systemImage: "slider.horizontal.3",
                              action: onOpenTuning)
            case .startFishing:
                relatedButton(title: related.displayName,
                              systemImage: "figure.fishing",
                              action: onStartFishing)
            case .qualitySettings:
                EmptyView()
            }
        }
    }

    private func relatedButton(title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: DS.Spacing.sm) {
                Image(systemName: systemImage)
                    .font(.system(size: 17, weight: .semibold))
                Text(title)
                    .font(DS.Typography.rounded(16, weight: .bold))
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .medium))
            }
            .foregroundStyle(DS.Palette.inkLight.swiftUI)
            .padding(.horizontal, DS.Spacing.lg)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(DS.Palette.accent.swiftUI,
                        in: RoundedRectangle(cornerRadius: DS.Radius.lg))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(title)
    }

    private var articleCategoryColor: DSColor {
        switch article.category {
        case .floatBasics: return DS.Palette.accent
        case .tuning: return DS.Palette.warn
        case .gear: return DS.Palette.sky
        case .field: return DS.Palette.waterTop
        }
    }
}

// MARK: - 小节标题

private struct SectionTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(DS.Typography.rounded(14, weight: .semibold))
            .foregroundStyle(DS.Palette.inkDim.swiftUI)
    }
}

// MARK: - 图解（纯 SwiftUI 矢量 / SF Symbols，不引用外部位图）

/// 15 种图解按 `LearningDiagram` 标识绘制；每种图解带一句话无障碍说明。
struct LearningDiagramView: View {

    let diagram: LearningDiagram

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            figure
            caption
        }
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity)
        .background(DS.Palette.surface.swiftUI,
                    in: RoundedRectangle(cornerRadius: DS.Radius.md))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Self.description(for: diagram))
    }

    @ViewBuilder
    private var figure: some View {
        switch diagram {
        case .floatOverview:        FloatOverviewFigure()
        case .dunKou:              FloatMotionFigure(motion: .dun)
        case .dingPiao:            FloatMotionFigure(motion: .ding)
        case .yiPiao:              FloatMotionFigure(motion: .yi)
        case .heiPiao:             FloatMotionFigure(motion: .hei)
        case .fakeTrio:            FakeTrioFigure()
        case .tuneFourTwo:         TuneFourTwoFigure()
        case .tuneVsFishEyes:      TuneVsFishEyesFigure()
        case .leadVsSensitivity:   LeadSensitivityFigure()
        case .lineRig:             LineRigFigure()
        case .rodStiffness:        RodStiffnessFigure()
        case .baitChum:            BaitChumFigure()
        case .speciesHabits:       SpeciesHabitsFigure()
        case .strikeTiming:        StrikeTimingFigure()
        case .fightLine:           FightLineFigure()
        }
    }

    private var caption: some View {
        Text(Self.captionText(for: diagram))
            .font(DS.Typography.rounded(11))
            .foregroundStyle(DS.Palette.inkDim.swiftUI)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: 文案

    private static func description(for diagram: LearningDiagram) -> String {
        switch diagram {
        case .floatOverview:
            return "图解：四种真口顿口、顶漂、移漂、黑漂，与三种假口轻点、连点、乱口对照"
        case .dunKou:
            return "图解：漂尾七目，顿口短促下顿一到二目"
        case .dingPiao:
            return "图解：漂尾向上送起一到三目"
        case .yiPiao:
            return "图解：漂身横向斜向移动"
        case .heiPiao:
            return "图解：整支浮漂没入水面以下"
        case .fakeTrio:
            return "图解：轻点单触、连点反复啄食、乱口上下抖动三种波形"
        case .tuneFourTwo:
            return "图解：调目四目、钓目二目、静止露目三条水位线"
        case .tuneVsFishEyes:
            return "图解：调目越高越钝，钓目相对调目越大越钝"
        case .leadVsSensitivity:
            return "图解：吃铅增大、灵敏度下降的双轴取舍曲线"
        case .lineRig:
            return "图解：主线承力、子线分叉缓冲、鱼钩对口选号"
        case .rodStiffness:
            return "图解：19 调最挺、28 调居中、37 调最软三种竿身弯曲"
        case .baitChum:
            return "图解：窝料在钓点向外扩散形成鱼窝"
        case .speciesHabits:
            return "图解：草鱼中上层、鲫鱼近岸、鲤鱼贴底、青鱼沉底的泳层分布"
        case .strikeTiming:
            return "图解：真口窗口时间轴，窗口内提竿刺鱼"
        case .fightLine:
            return "图解：遛鱼拉力曲线与断线阈值线，超出阈值风险上升"
        }
    }

    private static func captionText(for diagram: LearningDiagram) -> String {
        switch diagram {
        case .floatOverview:        return "真口四种果断提竿，假口三种稳住不提"
        case .dunKou:              return "顿口 ↓ 1–2 目，短促有力一次到位"
        case .dingPiao:            return "顶漂 ↑ 1–3 目，整支漂身上送"
        case .yiPiao:              return "移漂横向斜拉，起步后加速拐弯"
        case .heiPiao:             return "黑漂整支没入，当下即提竿"
        case .fakeTrio:            return "轻点 · 连点 · 乱口，试探间隙留回位"
        case .tuneFourTwo:         return "空钩调四目，挂饵钓二目，静止露二目"
        case .tuneVsFishEyes:      return "调高目偏钝，钓目偏大偏钝"
        case .leadVsSensitivity:   return "吃铅越大越稳，灵敏度越低"
        case .lineRig:             return "主线粗于子线，钩门对口选号"
        case .rodStiffness:        return "硬竿回鱼快，软竿护线缓冲"
        case .baitChum:            return "少量多次打窝，窝点对准钓点"
        case .speciesHabits:       return "按鱼种泳层与嘴型配饵配线"
        case .strikeTiming:        return "真口窗口内抖腕刺鱼，不早不晚"
        case .fightLine:           return "阈值之内留余量，超出阈值风险线性上升"
        }
    }
}

// MARK: - 图解子视图

/// 七目漂尾竖格。
private struct FloatTail: View {
    let submerged: Bool

    private let total = 7

    var body: some View {
        VStack(spacing: 1) {
            ForEach(0..<total, id: \.self) { index in
                Rectangle()
                    .fill(index % 2 == 0
                          ? DS.Palette.floatRed.swiftUI
                          : DS.Palette.surfaceAlt.swiftUI)
                    .frame(width: 10, height: 12)
            }
        }
        .opacity(submerged ? 0.35 : 1)
    }
}

/// 漂相动作图解：顿口 / 顶漂 / 移漂 / 黑漂。
private struct FloatMotionFigure: View {

    enum Motion {
        case dun
        case ding
        case yi
        case hei
    }

    let motion: Motion

    var body: some View {
        HStack(spacing: DS.Spacing.lg) {
            ZStack(alignment: .bottom) {
                FloatTail(submerged: motion == .hei)
                Rectangle()
                    .fill(DS.Palette.waterTop.swiftUI.opacity(0.55))
                    .frame(height: 2)
                    .offset(y: motion == .hei ? -54 : -18)
            }
            .frame(height: 96)

            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                HStack(spacing: DS.Spacing.sm) {
                    Image(systemName: arrowName)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(DS.Palette.accent.swiftUI)
                    Text(amplitudeText)
                        .font(DS.Typography.rounded(13, weight: .semibold))
                        .foregroundStyle(DS.Palette.inkLight.swiftUI)
                }
                Text(motionText)
                    .font(DS.Typography.rounded(11))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 110)
    }

    private var arrowName: String {
        switch motion {
        case .dun: return "arrow.down"
        case .ding: return "arrow.up"
        case .yi: return "arrow.left.and.right"
        case .hei: return "arrow.down.to.line"
        }
    }

    private var amplitudeText: String {
        switch motion {
        case .dun: return "↓ 1–2 目"
        case .ding: return "↑ 1–3 目"
        case .yi: return "横向斜拉"
        case .hei: return "整支没入"
        }
    }

    private var motionText: String {
        switch motion {
        case .dun: return "短促下沉，一次到位，力量感足"
        case .ding: return "漂身持续上送，方向单一向上"
        case .yi: return "含饵游开，线组被横向带动"
        case .hei: return "漂尾整体没入水下，不等浮起"
        }
    }
}

/// 真口 / 假口总览：七枚图标对照。
private struct FloatOverviewFigure: View {

    private struct Entry: Identifiable {
        let id: String
        let icon: String
        let label: String
        let isTrue: Bool
    }

    private let entries: [Entry] = [
        Entry(id: "dun", icon: "arrow.down", label: "顿口", isTrue: true),
        Entry(id: "ding", icon: "arrow.up", label: "顶漂", isTrue: true),
        Entry(id: "yi", icon: "arrow.left.and.right", label: "移漂", isTrue: true),
        Entry(id: "hei", icon: "arrow.down.circle", label: "黑漂", isTrue: true),
        Entry(id: "tap", icon: "dot.radiowaves.left", label: "轻点", isTrue: false),
        Entry(id: "peck", icon: "ellipsis", label: "连点", isTrue: false),
        Entry(id: "mess", icon: "waveform", label: "乱口", isTrue: false)
    ]

    private let columns = [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]

    var body: some View {
        LazyVGrid(columns: columns, spacing: DS.Spacing.md) {
            ForEach(entries) { entry in
                VStack(spacing: 4) {
                    Image(systemName: entry.icon)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(entry.isTrue
                                         ? DS.Palette.accent.swiftUI
                                         : DS.Palette.warn.swiftUI)
                    Text(entry.label)
                        .font(DS.Typography.rounded(11, weight: .medium))
                        .foregroundStyle(DS.Palette.inkLight.swiftUI)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, DS.Spacing.sm)
                .background(DS.Palette.surfaceAlt.swiftUI.opacity(0.35),
                            in: RoundedRectangle(cornerRadius: DS.Radius.sm))
            }
        }
    }
}

/// 假口三兄弟：轻点 / 连点 / 乱口波形。
private struct FakeTrioFigure: View {

    var body: some View {
        HStack(spacing: DS.Spacing.md) {
            waveColumn(style: .tap, label: "轻点", note: "0.25 目")
            waveColumn(style: .peck, label: "连点", note: "0.35 目")
            waveColumn(style: .mess, label: "乱口", note: "抖动")
        }
    }

    private func waveColumn(style: WaveformShape.Style, label: String, note: String) -> some View {
        VStack(spacing: DS.Spacing.sm) {
            WaveformShape(style: style)
                .stroke(DS.Palette.warn.swiftUI, lineWidth: 2)
                .frame(height: 44)
            Text(label)
                .font(DS.Typography.rounded(12, weight: .semibold))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
            Text(note)
                .font(DS.Typography.rounded(10))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct WaveformShape: Shape {

    enum Style {
        case tap
        case peck
        case mess
    }

    let style: Style

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let midY = rect.midY
        let step = rect.width / 6

        switch style {
        case .tap:
            path.move(to: CGPoint(x: 0, y: midY))
            path.addLine(to: CGPoint(x: step * 2, y: midY))
            path.addLine(to: CGPoint(x: step * 2.5, y: midY + 10))
            path.addLine(to: CGPoint(x: step * 3, y: midY))
            path.addLine(to: CGPoint(x: rect.width, y: midY))
        case .peck:
            path.move(to: CGPoint(x: 0, y: midY))
            for index in 0..<3 {
                let x0 = step * CGFloat(index * 2)
                path.addLine(to: CGPoint(x: x0 + step * 0.6, y: midY + 8))
                path.addLine(to: CGPoint(x: x0 + step * 1.2, y: midY))
            }
            path.addLine(to: CGPoint(x: rect.width, y: midY))
        case .mess:
            let jag: [CGFloat] = [0, -12, 8, -10, 12, -6, 10, 0]
            for (index, offset) in jag.enumerated() {
                let x = rect.width * CGFloat(index) / CGFloat(jag.count - 1)
                let point = CGPoint(x: x, y: midY + offset)
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
        }
        return path
    }
}

/// 调四钓二：调目 / 钓目 / 露目三条水位线。
private struct TuneFourTwoFigure: View {

    var body: some View {
        HStack(spacing: DS.Spacing.md) {
            ZStack(alignment: .bottom) {
                FloatTail(submerged: false)
                Rectangle()
                    .fill(DS.Palette.waterTop.swiftUI.opacity(0.55))
                    .frame(height: 2)
                    .offset(y: -18)
            }
            .frame(height: 96)

            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                waterline(label: "调目 · 4 目", color: DS.Palette.accent.swiftUI)
                waterline(label: "钓目 · 2 目", color: DS.Palette.warn.swiftUI)
                waterline(label: "露目 · 2 目", color: DS.Palette.sky.swiftUI)
            }
            Spacer(minLength: 0)
        }
        .frame(height: 110)
    }

    private func waterline(label: String, color: Color) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            Rectangle()
                .fill(color)
                .frame(height: 2)
                .frame(width: 28)
            Text(label)
                .font(DS.Typography.rounded(12, weight: .medium))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
            Spacer(minLength: 0)
        }
    }
}

/// 调目 / 钓目灵钝对照双条。
private struct TuneVsFishEyesFigure: View {

    var body: some View {
        VStack(spacing: DS.Spacing.md) {
            gaugeRow(title: "调目", low: "低 · 灵", high: "高 · 钝", marker: 0.7)
            gaugeRow(title: "钓目（相对调目）", low: "小 · 灵", high: "大 · 钝", marker: 0.6)
        }
    }

    private func gaugeRow(title: String, low: String, high: String, marker: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(DS.Typography.rounded(12, weight: .semibold))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
            HStack(spacing: DS.Spacing.sm) {
                Text(low)
                    .font(DS.Typography.rounded(10))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI)
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(DS.Palette.surfaceAlt.swiftUI)
                        Capsule()
                            .fill(DS.Palette.accent.swiftUI.opacity(0.55))
                            .frame(width: proxy.size.width * marker)
                    }
                }
                .frame(height: 8)
                Text(high)
                    .font(DS.Typography.rounded(10))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI)
            }
        }
    }
}

/// 吃铅 - 灵敏度双轴反向曲线。
private struct LeadSensitivityFigure: View {

    var body: some View {
        VStack(spacing: DS.Spacing.sm) {
            HStack(spacing: DS.Spacing.sm) {
                Text("灵敏度 高")
                    .font(DS.Typography.rounded(10))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI)
                chart
                Text("低")
                    .font(DS.Typography.rounded(10))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI)
            }
            HStack {
                Text("吃铅 1.2 g")
                Spacer()
                Text("1.8 g")
                Spacer()
                Text("2.5 g")
            }
            .font(DS.Typography.rounded(10))
            .foregroundStyle(DS.Palette.inkDim.swiftUI)
        }
    }

    private var chart: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            ZStack(alignment: .bottomLeading) {
                Path { axis in
                    axis.move(to: CGPoint(x: 0, y: 0))
                    axis.addLine(to: CGPoint(x: 0, y: height))
                    axis.move(to: CGPoint(x: 0, y: height))
                    axis.addLine(to: CGPoint(x: width, y: height))
                }
                .stroke(DS.Palette.inkDim.swiftUI.opacity(0.35), lineWidth: 1)

                Path { line in
                    line.move(to: CGPoint(x: 4, y: 6))
                    line.addLine(to: CGPoint(x: width - 4, y: height - 6))
                }
                .stroke(DS.Palette.accent.swiftUI, lineWidth: 2)
            }
        }
        .frame(height: 72)
    }
}

/// 线组：主线 / 子线 / 钩。
private struct LineRigFigure: View {

    var body: some View {
        HStack(spacing: DS.Spacing.lg) {
            ZStack {
                // 主线
                Path { path in
                    path.move(to: CGPoint(x: 60, y: 0))
                    path.addLine(to: CGPoint(x: 60, y: 44))
                    path.addLine(to: CGPoint(x: 38, y: 84))
                    path.move(to: CGPoint(x: 60, y: 44))
                    path.addLine(to: CGPoint(x: 82, y: 84))
                }
                .stroke(DS.Palette.inkLight.swiftUI, lineWidth: 2)
                Circle()
                    .stroke(DS.Palette.warn.swiftUI, lineWidth: 2)
                    .frame(width: 10, height: 10)
                    .position(x: 38, y: 90)
                Circle()
                    .stroke(DS.Palette.warn.swiftUI, lineWidth: 2)
                    .frame(width: 10, height: 10)
                    .position(x: 82, y: 90)
            }
            .frame(width: 120, height: 100)

            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                rigLabel(name: "主线", note: "承力抛投，略粗于子线")
                rigLabel(name: "子线", note: "隐蔽缓冲，分叉护主线")
                rigLabel(name: "鱼钩", note: "按嘴型选钩门大小")
            }
            Spacer(minLength: 0)
        }
        .frame(height: 110)
    }

    private func rigLabel(name: String, note: String) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            Text(name)
                .font(DS.Typography.rounded(12, weight: .semibold))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
            Text(note)
                .font(DS.Typography.rounded(10))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
        }
    }
}

/// 竿调性：19 / 28 / 37 三种弯曲曲线。
private struct RodStiffnessFigure: View {

    var body: some View {
        HStack(alignment: .bottom, spacing: DS.Spacing.md) {
            rodCurve(bend: 0.15, label: "19 调", note: "最挺")
            rodCurve(bend: 0.4, label: "28 调", note: "居中")
            rodCurve(bend: 0.7, label: "37 调", note: "最软")
        }
    }

    private func rodCurve(bend: CGFloat, label: String, note: String) -> some View {
        VStack(spacing: DS.Spacing.sm) {
            Path { path in
                path.move(to: CGPoint(x: 6, y: 90))
                path.addQuadCurve(
                    to: CGPoint(x: 60, y: 90 - 70 * bend),
                    control: CGPoint(x: 34, y: 90 - 80 * bend)
                )
            }
            .stroke(DS.Palette.accent.swiftUI, lineWidth: 2.5)
            .frame(height: 90)
            Text(label)
                .font(DS.Typography.rounded(12, weight: .semibold))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
            Text(note)
                .font(DS.Typography.rounded(10))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
        }
        .frame(maxWidth: .infinity)
    }
}

/// 打窝扩散：同心涟漪。
private struct BaitChumFigure: View {

    var body: some View {
        ZStack {
            ForEach([70, 48, 26], id: \.self) { size in
                Circle()
                    .stroke(DS.Palette.waterTop.swiftUI.opacity(0.7), lineWidth: 2)
                    .frame(width: CGFloat(size), height: CGFloat(size))
            }
            Circle()
                .fill(DS.Palette.warn.swiftUI)
                .frame(width: 12, height: 12)
        }
        .frame(height: 110)
        .frame(maxWidth: .infinity)
    }
}

/// 四鱼泳层：上 / 中 / 底三层分布。
private struct SpeciesHabitsFigure: View {

    var body: some View {
        VStack(spacing: DS.Spacing.sm) {
            layerRow(layer: "中上层", species: "草鱼 · 追草截口", symbol: "fish")
            layerRow(layer: "近岸草边", species: "鲫鱼 · 口轻聚群", symbol: "fish")
            layerRow(layer: "底层", species: "鲤鱼拱食 · 青鱼沉底", symbol: "fish")
        }
    }

    private func layerRow(layer: String, species: String, symbol: String) -> some View {
        HStack(spacing: DS.Spacing.md) {
            Text(layer)
                .font(DS.Typography.rounded(11, weight: .semibold))
                .foregroundStyle(DS.Palette.sky.swiftUI)
                .frame(width: 72, alignment: .leading)
            Image(systemName: symbol)
                .font(.system(size: 16))
                .foregroundStyle(DS.Palette.accent.swiftUI)
            Text(species)
                .font(DS.Typography.rounded(12))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
            Spacer(minLength: 0)
        }
        .padding(DS.Spacing.sm)
        .background(DS.Palette.surfaceAlt.swiftUI.opacity(0.35),
                    in: RoundedRectangle(cornerRadius: DS.Radius.sm))
    }
}

/// 提竿窗口时间轴。
private struct StrikeTimingFigure: View {

    var body: some View {
        VStack(spacing: DS.Spacing.sm) {
            HStack(spacing: 0) {
                segment(color: DS.Palette.surfaceAlt.swiftUI, title: "过早", note: "鱼未入口")
                segment(color: DS.Palette.accent.swiftUI.opacity(0.7), title: "真口窗口", note: "抖腕刺鱼")
                segment(color: DS.Palette.surfaceAlt.swiftUI, title: "过晚", note: "鱼已吐饵")
            }
            .frame(height: 56)
            HStack {
                Text("未入口")
                Spacer()
                Text("时间 →")
                Spacer()
                Text("已吐饵")
            }
            .font(DS.Typography.rounded(10))
            .foregroundStyle(DS.Palette.inkDim.swiftUI)
        }
    }

    private func segment(color: Color, title: String, note: String) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(DS.Typography.rounded(12, weight: .semibold))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
            Text(note)
                .font(DS.Typography.rounded(10))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(color.opacity(0.35))
    }
}

/// 遛鱼拉力曲线与阈值线。
private struct FightLineFigure: View {

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            ZStack(alignment: .bottomLeading) {
                // 阈值虚线
                Path { path in
                    let y = height * 0.45
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: width, y: y))
                }
                .stroke(DS.Palette.danger.swiftUI, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))

                // 拉力曲线
                Path { path in
                    path.move(to: CGPoint(x: 0, y: height * 0.85))
                    path.addQuadCurve(
                        to: CGPoint(x: width, y: height * 0.12),
                        control: CGPoint(x: width * 0.55, y: height * 0.6)
                    )
                }
                .stroke(DS.Palette.accent.swiftUI, lineWidth: 2.5)
            }
        }
        .frame(height: 96)

        HStack {
            Text("断线阈值线")
                .font(DS.Typography.rounded(10))
                .foregroundStyle(DS.Palette.danger.swiftUI)
            Spacer()
            Text("超出阈值 · 风险线性上升")
                .font(DS.Typography.rounded(10))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
        }
    }
}
