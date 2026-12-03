import Foundation
import SceneKit

/// R4 后处理三项独立开关：Tonemap / Bloom / DOF 均可单独关闭，
/// 档位映射与单测都以这个结构为准，不直接读 `SCNCamera` 属性。
struct PostProcessSettings: Equatable {
    var tonemap: Bool
    var bloom: Bool
    var dof: Bool
}

/// R4 画质三档（低 / 中 / 高）：水面档位、反射、焦散、后处理开关全部由本枚举统一出口。
/// 场景不再直接依赖旧的 `WaterQualityChoice`；该类型保留不删，供旧偏好迁移与 C 侧设置页使用。
enum QualityTier: String, CaseIterable, Identifiable {
    case low
    case medium
    case high

    var id: String { rawValue }

    /// UserDefaults 持久化键（与 C 侧设置页 / 迁移逻辑共用）。
    static let storageKey = "taidiao.qualityTier"

    /// 读取持久化档位；空值或非法字符串回落 medium——旧版本写入未知值时不崩溃、不掉进低画质。
    static var current: QualityTier {
        let stored = UserDefaults.standard.string(forKey: storageKey) ?? ""
        return QualityTier(rawValue: stored) ?? .medium
    }

    var displayName: String {
        switch self {
        case .low: return "低"
        case .medium: return "中"
        case .high: return "高"
        }
    }

    /// 低：无后处理（tonemap / bloom / dof 全关）；
    /// 中：Tonemap + Bloom，无 DOF；
    /// 高：全开（含 DOF）。
    var post: PostProcessSettings {
        switch self {
        case .low:
            return PostProcessSettings(tonemap: false, bloom: false, dof: false)
        case .medium:
            return PostProcessSettings(tonemap: true, bloom: true, dof: false)
        case .high:
            return PostProcessSettings(tonemap: true, bloom: true, dof: true)
        }
    }

    /// 水面档位：低 → basic（单层色 + 顶点波，无折射 / 反射 / 焦散）；中 / 高 → standard。
    var waterQuality: WaterFactory.Quality {
        switch self {
        case .low: return .basic
        case .medium, .high: return .standard
        }
    }

    /// 反射探针开关，与水面档位一一对应；basic 档水面不建反射层。
    var reflectionEnabled: Bool {
        switch self {
        case .low: return false
        case .medium, .high: return true
        }
    }

    /// 焦散层开关，与水面档位一一对应；basic 档水底不建 additive 焦散。
    var causticsEnabled: Bool {
        switch self {
        case .low: return false
        case .medium, .high: return true
        }
    }
}
