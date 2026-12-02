import SwiftUI
import UIKit

/// 双端颜色令牌：SwiftUI 用 .swiftUI，SpriteKit 用 .ui。
struct DSColor: Equatable {
    let ui: UIColor
    var swiftUI: Color { Color(ui) }

    init(_ hex: UInt32, alpha: CGFloat = 1) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        self.ui = UIColor(red: r, green: g, blue: b, alpha: alpha)
    }
}

// MARK: - 设计令牌

enum DS {
    enum Palette {
        // 界面
        static let background = DSColor(0x0E1622)
        static let surface = DSColor(0x15293E)
        static let surfaceAlt = DSColor(0x1D3450)
        static let inkLight = DSColor(0xEAF3FA)
        static let inkDim = DSColor(0x93A9BC)
        static let accent = DSColor(0x27C2A0)
        static let danger = DSColor(0xE4574F)
        static let warn = DSColor(0xF0A64B)
        static let floatRed = DSColor(0xE24A5B)
        // 场景
        static let sky = DSColor(0xBFE0F2)
        static let waterTop = DSColor(0x2C6E9E)
        static let waterMid = DSColor(0x184F7C)
        static let waterDeep = DSColor(0x0C3556)
    }

    enum Spacing {
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 24
    }

    enum Radius {
        static let sm: CGFloat = 10
        static let md: CGFloat = 16
        static let lg: CGFloat = 22
    }

    /// 字号令牌（M-02：支持动态字体）
    ///
    /// `scale` 由 RootView 依据 `dynamicTypeSize` 写入；所有文本通过 `rounded(_:weight:)`
    /// 取值，字号 = 设计值 × scale，随系统「文字大小」缩放（上限 1.6 倍，避免版式崩塌）。
    enum Typography {

        private(set) static var scale: CGFloat = 1.0

        static func updateScale(for size: DynamicTypeSize) {
            scale = factor(for: size)
        }

        static func factor(for size: DynamicTypeSize) -> CGFloat {
            switch size {
            case .xSmall: return 0.85
            case .small: return 0.90
            case .medium: return 0.95
            case .large: return 1.00
            case .xLarge: return 1.08
            case .xxLarge: return 1.16
            case .xxxLarge: return 1.24
            case .accessibility1: return 1.36
            case .accessibility2: return 1.48
            case .accessibility3: return 1.60
            case .accessibility4: return 1.60
            case .accessibility5: return 1.60
            @unknown default: return 1.00
            }
        }

        static func rounded(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
            let scaled = max(9, (size * scale).rounded())
            return .system(size: scaled, weight: weight, design: .rounded)
        }
    }
}

// MARK: - 版本信息（S-03：与构建注入的 VERSION 单一来源）

/// 版本全部读取自 Info.plist（由 CI 用 `VERSION` 注入 MARKETING_VERSION /
/// CURRENT_PROJECT_VERSION），代码里不再出现任何硬编码版本号。
enum AppVersion {

    static var short: String {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              !raw.isEmpty else { return "0.0.0" }
        return raw
    }

    static var build: String {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
              !raw.isEmpty else { return "0" }
        return raw
    }

    /// 例：v1.3.1 (42)
    static var display: String { "v\(short) (\(build))" }
}

// MARK: - 通用按钮样式（覆盖按压态）

struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
