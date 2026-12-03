import Foundation

/// R3 LOD 档位：近景放样网格 / 中景低模放样 / 远景双面 billboard 占位。
enum FishLODLevel: Int, CaseIterable {
    case lod0 = 0
    case lod1 = 1
    case lod2 = 2

    /// 诊断与调试 HUD 使用的档位名
    var label: String { "lod\(rawValue)" }
}

/// 距离 → LOD 的纯策略：不持有节点状态，便于单测逐阈值核对。
enum FishLODPolicy {
    static let nearMeters: Double = VisualSpec.Fish3D.lodNearMeters
    static let farMeters: Double = VisualSpec.Fish3D.lodFarMeters

    /// 距离（米）→ LOD。
    /// 边界含等号：=near 仍为 lod0，=far 仍为 lod1；
    /// NaN / 负值 / 0 一律回退 lod0，避免脏距离把鱼切到远景占位档。
    static func level(forDistance distance: Double) -> FishLODLevel {
        guard distance.isFinite, distance > 0 else { return .lod0 }
        if distance <= nearMeters { return .lod0 }
        if distance <= farMeters { return .lod1 }
        return .lod2
    }
}
