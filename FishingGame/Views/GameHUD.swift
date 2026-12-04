import SwiftUI

// MARK: - 对局视觉令牌（UI 重做 v2.2）
//
// 与首页/商店的蓝色令牌隔离，只作用于对局页与钓组抽屉：
// 深青水体 + 暖沙强调，取消大面积薄荷绿。

enum GameTheme {

    static let ink = Color(red: 0.969, green: 0.957, blue: 0.925)      // #F7F4EC
    static let dim = ink.opacity(0.58)
    static let faint = ink.opacity(0.40)
    static let warm = Color(red: 0.914, green: 0.722, blue: 0.447)     // #E9B872
    static let warmDeep = Color(red: 0.165, green: 0.106, blue: 0.031)
    static let stroke = Color.white.opacity(0.10)

    static let sheetTop = Color(red: 0.071, green: 0.118, blue: 0.133)
    static let sheetBottom = Color(red: 0.035, green: 0.071, blue: 0.086)
    static let scrim = Color.black.opacity(0.50)

    static func glass(corner: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: corner, style: .continuous)
            .fill(.ultraThinMaterial)
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(Color(red: 0.03, green: 0.07, blue: 0.09).opacity(0.52))
            )
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(stroke, lineWidth: 1)
            )
    }
}

// MARK: - 顶栏：返回 / 钓场 / 暂停

struct GameTopBar: View {

    let place: String
    let depth: String
    let onBack: () -> Void
    let onPause: () -> Void

    var body: some View {
        ZStack {
            HStack {
                circleButton(icon: "chevron.left", label: "结束本局", action: onBack)
                Spacer(minLength: 0)
                circleButton(icon: "pause.fill", label: "暂停", action: onPause)
            }

            HStack(spacing: 6) {
                Image(systemName: "mappin")
                    .font(.system(size: 9, weight: .semibold))
                Text(place)
                    .font(DS.Typography.rounded(11, weight: .semibold))
                Circle().fill(GameTheme.faint).frame(width: 2.5, height: 2.5)
                Text("水深 \(depth)")
                    .font(DS.Typography.rounded(11))
                    .foregroundStyle(GameTheme.dim)
            }
            .foregroundStyle(GameTheme.ink)
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(GameTheme.glass(corner: 15))
            .accessibilityElement(children: .combine)
        }
    }

    private func circleButton(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(GameTheme.ink)
                .frame(width: 36, height: 36)
                .background(GameTheme.glass(corner: 18))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(label)
    }
}

// MARK: - 主胶囊：露目 / 调钓 / 尾数 / 连竿

struct GameStatusCapsule: View {

    let eyes: Double
    let floatEyes: Int
    let fishEyes: Int
    let caught: Int
    let streak: Int
    let onEyesTap: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onEyesTap) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("露 目")
                        .font(DS.Typography.rounded(9, weight: .medium))
                        .tracking(2)
                        .foregroundStyle(GameTheme.faint)
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(String(format: "%.1f", eyes))
                            .font(.system(size: 30, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(GameTheme.ink)
                        Text("目")
                            .font(DS.Typography.rounded(11))
                            .foregroundStyle(GameTheme.dim)
                    }
                }
                .frame(minWidth: 104, minHeight: 52, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("当前露出 \(String(format: "%.1f", eyes)) 目")
            .accessibilityHint("打开漂相说明")

            divider(height: 26)

            VStack(alignment: .leading, spacing: 1) {
                Text("调 钓")
                    .font(DS.Typography.rounded(9, weight: .medium))
                    .tracking(1)
                    .foregroundStyle(GameTheme.faint)
                HStack(spacing: 2) {
                    Text("\(floatEyes)")
                        .font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
                    Text("·")
                        .font(DS.Typography.rounded(12))
                        .foregroundStyle(GameTheme.faint)
                    Text("\(fishEyes)")
                        .font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
                }
                .foregroundStyle(GameTheme.ink)
            }
            .frame(minWidth: 74, alignment: .leading)

            Spacer(minLength: 8)

            stat(title: "尾数", value: "\(caught)", unit: "尾")
            divider(height: 18)
            stat(title: "连竿", value: "\(streak)", unit: "次")
        }
        .padding(.horizontal, 16)
        .frame(height: 64)
        .background(GameTheme.glass(corner: 18))
        .accessibilityElement(children: .contain)
    }

    private func stat(title: String, value: String, unit: String) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(title)
                .font(DS.Typography.rounded(9, weight: .medium))
                .tracking(0.6)
                .foregroundStyle(GameTheme.faint)
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(value)
                    .font(.system(size: 14, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(GameTheme.ink)
                Text(unit)
                    .font(DS.Typography.rounded(9))
                    .foregroundStyle(GameTheme.dim)
            }
        }
        .frame(minWidth: 44)
    }

    private func divider(height: CGFloat) -> some View {
        LinearGradient(colors: [.white.opacity(0.02), .white.opacity(0.16), .white.opacity(0.02)],
                       startPoint: .top, endPoint: .bottom)
            .frame(width: 1, height: height)
            .padding(.horizontal, 12)
    }
}

// MARK: - 左下钓组入口

struct GearEntryButton: View {

    let summary: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "figure.fishing")
                    .font(.system(size: 12, weight: .medium))
                Text("钓组")
                    .font(DS.Typography.rounded(11, weight: .semibold))
                Text(summary)
                    .font(.system(size: 10, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(GameTheme.dim)
                    .lineLimit(1)
            }
            .foregroundStyle(GameTheme.ink)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(GameTheme.glass(corner: 16))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel("钓组，\(summary)")
        .accessibilityHint("查看竿线漂与水深")
    }
}

// MARK: - 钓组半屏

struct GearSheetView: View {

    struct Row: Identifiable {
        let id = UUID()
        let name: String
        let value: String
        var note: String? = nil
    }

    let subtitle: String
    let rows: [Row]
    let canChum: Bool
    let onChum: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color.white.opacity(0.20))
                .frame(width: 36, height: 4)
                .padding(.top, 10)
                .padding(.bottom, 14)

            HStack(alignment: .firstTextBaseline) {
                Text("钓组")
                    .font(DS.Typography.rounded(17, weight: .semibold))
                    .foregroundStyle(GameTheme.ink)
                Spacer()
                if canChum {
                    Button(action: onChum) {
                        Label("打窝", systemImage: "leaf.fill")
                            .font(DS.Typography.rounded(11, weight: .semibold))
                            .foregroundStyle(GameTheme.warm)
                            .padding(.horizontal, 10)
                            .frame(height: 28)
                            .background(GameTheme.warm.opacity(0.14), in: Capsule())
                            .frame(minHeight: 40)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)

            Text(subtitle)
                .font(DS.Typography.rounded(10.5))
                .foregroundStyle(GameTheme.faint)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 2)
                .padding(.bottom, 10)

            ScrollView {
                VStack(spacing: 0) {
                    ForEach(rows) { row in
                        HStack(alignment: .firstTextBaseline) {
                            Text(row.name)
                                .font(DS.Typography.rounded(13))
                                .foregroundStyle(GameTheme.dim)
                            Spacer(minLength: 16)
                            Text(row.value)
                                .font(DS.Typography.rounded(13.5, weight: .medium))
                                .foregroundStyle(GameTheme.ink)
                            if let note = row.note {
                                Text(note)
                                    .font(DS.Typography.rounded(11))
                                    .foregroundStyle(GameTheme.faint)
                            }
                        }
                        .frame(height: 44)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(Color.white.opacity(0.06)).frame(height: 0.5)
                        }
                    }
                }
                .padding(.horizontal, 20)
            }

            Button {
                dismiss()
            } label: {
                Text("收起")
                    .font(DS.Typography.rounded(13, weight: .medium))
                    .foregroundStyle(GameTheme.ink.opacity(0.80))
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                    )
            }
            .buttonStyle(PressableButtonStyle())
            .padding(.horizontal, 20)
            .padding(.top, 6)
            .padding(.bottom, 8)
        }
        .background(
            LinearGradient(colors: [GameTheme.sheetTop, GameTheme.sheetBottom],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        )
        .presentationDetents([.height(430)])
        .presentationDragIndicator(.hidden)
    }
}

// MARK: - 结束本局确认

struct EndSessionDialog: View {

    let onContinue: () -> Void
    let onEnd: () -> Void

    var body: some View {
        ZStack {
            GameTheme.scrim
                .ignoresSafeArea()
                .onTapGesture(perform: onContinue)

            VStack(spacing: 0) {
                Text("结束本局？")
                    .font(DS.Typography.rounded(15, weight: .semibold))
                    .foregroundStyle(GameTheme.ink)
                    .padding(.top, 22)

                Text("本局渔获仍会计入统计，\n已调好的钓组会保留。")
                    .font(DS.Typography.rounded(11.5))
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .foregroundStyle(GameTheme.dim)
                    .padding(.top, 8)
                    .padding(.bottom, 18)

                HStack(spacing: 10) {
                    Button(action: onContinue) {
                        Text("继续作钓")
                            .font(DS.Typography.rounded(13, weight: .medium))
                            .foregroundStyle(GameTheme.ink.opacity(0.82))
                            .frame(maxWidth: .infinity)
                            .frame(height: 42)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(PressableButtonStyle())

                    Button(action: onEnd) {
                        Text("结束")
                            .font(DS.Typography.rounded(13, weight: .semibold))
                            .foregroundStyle(GameTheme.warmDeep)
                            .frame(maxWidth: .infinity)
                            .frame(height: 42)
                            .background(GameTheme.warm, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(PressableButtonStyle())
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 18)
            }
            .frame(maxWidth: 318)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(red: 0.055, green: 0.102, blue: 0.118))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.45), radius: 30, y: 16)
            )
            .padding(.horizontal, 36)
            .transition(.scale(scale: 0.96).combined(with: .opacity))
        }
        .accessibilityAddTraits(.isModal)
    }
}

// MARK: - 兜底提竿圆钮（设置开启时）

struct FloatingLiftButton: View {

    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .bold))
                Text("提竿")
                    .font(DS.Typography.rounded(10, weight: .semibold))
            }
            .foregroundStyle(GameTheme.warmDeep)
            .frame(width: 72, height: 72)
            .background(
                Circle()
                    .fill(GameTheme.warm)
                    .shadow(color: .black.opacity(0.30), radius: 12, y: 6)
            )
            .frame(width: 88, height: 88)
            .contentShape(Circle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel("提竿")
        .accessibilityHint("看到真口漂相时提竿")
    }
}
