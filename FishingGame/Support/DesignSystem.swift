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

    enum Typography {
        static func rounded(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
            .system(size: size, weight: weight, design: .rounded)
        }
    }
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
