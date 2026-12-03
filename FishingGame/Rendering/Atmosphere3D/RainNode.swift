import Foundation
import SceneKit
import UIKit

/// R4 雨丝层：单 draw call 的线段雨幕。竖直下落、出界回到顶部循环回收，
/// 随相机平移跟随；阴雨预设关闭时整层隐藏，不产生任何 draw call。
///
/// 顶点数据每帧重写：SceneKit 的 `SCNGeometry.sources` 是只读属性，动态顶点只能
/// 以整个 `SCNGeometry` 换新（索引与材质对象复用，不重复分配）。600 条雨丝即
/// 1200 个顶点 / 14.4KB，单帧重写成本远低于一次材质状态切换。
final class RainNode {

    let root = SCNNode()

    /// 单条雨丝的运行状态（局部坐标，相对雨幕根节点）。
    private struct Streak {
        var x: Float
        var y: Float
        var z: Float
    }

    private let count: Int
    private let fallSpeed: Float
    private let streakLength: Float
    private let alpha: CGFloat

    /// 雨幕在相机局部坐标内的覆盖范围（米）：两侧包覆钓位，前方留雨、后方不留雨丝。
    private let spreadX: Float = 3.5
    private let spreadZFront: Float = 2.0
    private let spreadZBack: Float = -3.0
    private let topY: Float = 2.6
    private let bottomY: Float = -0.4

    private var streaks: [Streak] = []
    /// 线段索引与材质整层复用；只有顶点源每帧替换。
    private lazy var element = Self.lineElement(streakCount: count)
    private lazy var material: SCNMaterial = Self.lineMaterial(alpha: alpha)

    init() {
        let spec = VisualSpec.Atmosphere3D.self
        // 条数上限 600；透明度上限 0.25；速度 / 丝长全部取自氛围参数单。
        count = spec.rainCount
        fallSpeed = Float(spec.rainFallSpeedMps)
        streakLength = Float(spec.rainStreakM)
        alpha = CGFloat(spec.rainAlpha)
        streaks = (0..<spec.rainCount).map { _ in
            Streak(x: Float.random(in: -3.5...3.5),
                   y: Float.random(in: -0.4...2.6),
                   z: Float.random(in: -3.0...2.0))
        }
        root.name = "rain"
        // 默认隐藏：只有阴雨预设开启时才显示，避免晴天白跑一套雨幕。
        root.isHidden = true
    }

    /// 阴雨开关：关闭时整层隐藏，SceneKit 不再为其派发 draw call。
    func setEnabled(_ enabled: Bool) {
        root.isHidden = !enabled
    }

    /// 每帧推进雨丝下落；dt 由场景侧夹紧（0…0.1），挂起恢复不会大步长穿帮。
    func update(dt: TimeInterval, cameraPosition: SCNVector3) {
        guard !root.isHidden else { return }
        let step = fallSpeed * Float(dt)
        for index in streaks.indices {
            var streak = streaks[index]
            streak.y -= step
            if streak.y < bottomY {
                // 出界回收：回到顶部，横 / 纵深在雨幕范围内重撒，避免雨丝在底部堆成一条线。
                streak.y = topY + Float.random(in: 0...0.4)
                streak.x = Float.random(in: -spreadX...spreadX)
                streak.z = Float.random(in: spreadZBack...spreadZFront)
            }
            streaks[index] = streak
        }
        // 顶点换新；索引与材质复用，仍是一次 draw call。
        root.geometry = Self.geometry(vertices: Self.vertices(for: streaks, length: streakLength),
                                      element: element,
                                      material: material)
        // 雨幕只跟随相机平移；不跟随俯仰（与远景视差同一原则，避免抬头时雨丝跟着漂移）。
        root.position = SCNVector3(cameraPosition.x, 0, cameraPosition.z)
    }

    // MARK: - 几何装配

    private static func geometry(vertices: [SCNVector3],
                                 element: SCNGeometryElement,
                                 material: SCNMaterial) -> SCNGeometry {
        let source = SCNGeometrySource(vertices: vertices)
        let geo = SCNGeometry(sources: [source], elements: [element])
        geo.materials = [material]
        return geo
    }

    private static func vertices(for list: [Streak], length: Float) -> [SCNVector3] {
        var vertices: [SCNVector3] = []
        vertices.reserveCapacity(list.count * 2)
        for streak in list {
            // 每条雨丝两个端点：上端 + 下端（长度沿竖直方向）。
            vertices.append(SCNVector3(streak.x, streak.y, streak.z))
            vertices.append(SCNVector3(streak.x, streak.y - length, streak.z))
        }
        return vertices
    }

    private static func lineMaterial(alpha: CGFloat) -> SCNMaterial {
        let material = SCNMaterial()
        material.diffuse.contents = UIColor(white: 0.9, alpha: 1)
        material.lightingModel = .constant
        material.transparency = alpha
        material.writesToDepthBuffer = false
        material.isDoubleSided = true
        return material
    }

    private static func lineElement(streakCount: Int) -> SCNGeometryElement {
        var indices: [Int] = []
        indices.reserveCapacity(streakCount * 2)
        for i in 0..<streakCount {
            indices.append(i * 2)
            indices.append(i * 2 + 1)
        }
        // 与鱼体网格同一索引构造入口；线段图元按顶点对逐条绘制。
        return SCNGeometryElement(indices: indices, primitiveType: .line)
    }
}
