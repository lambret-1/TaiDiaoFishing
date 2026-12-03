import Foundation
import SceneKit
import UIKit

/// 跃水 / 落水水花：独立于鱼体的抛物线颗粒层。
///
/// 为什么用确定性分散而不是随机数：同一尾鱼两次跃水的颗粒分布要可复现，便于真机逐帧比对；
/// 颗粒数取 `VisualSpec.Fish3D.splashDropletCount`，0.6s 内落回水面 y≈0 后全部隐藏。
final class FishSplashNode {

    let root = SCNNode()

    private struct Droplet {
        let node: SCNNode
        var active: Bool
        var life: Double
        var origin: SCNVector3
        var velocity: SCNVector3
    }

    private var droplets: [Droplet] = []

    /// 颗粒存活上限（s）：水花短促，超时无论落点都隐藏，避免残留悬空颗粒。
    private static let lifetimeSeconds: Double = 0.6
    /// 抛物线下落加速度（m/s²）：水花行程很短，不取真实 9.8，避免颗粒砸穿水面。
    private static let gravity: Double = -3.2
    private static let radius: CGFloat = 0.006
    /// 初始上抛速度 / 水平扩散基准（m/s）。
    private static let baseLift: Double = 0.55
    private static let baseSpread: Double = 0.35
    /// 大鱼水花扩散放大系数。
    private static let bigSpreadScale: Double = 1.25

    init() {
        let material = SCNMaterial()
        material.diffuse.contents = UIColor(red: 1, green: 1, blue: 1, alpha: 0.85)
        material.lightingModel = .constant
        material.transparency = 1.0
        material.isDoubleSided = true

        let count = VisualSpec.Fish3D.splashDropletCount
        for _ in 0..<count {
            let sphere = SCNSphere(radius: Self.radius)
            sphere.materials = [material]
            let node = SCNNode(geometry: sphere)
            node.isHidden = true
            // 介于鱼影(10)与鱼体(20)之间：水花贴水面，不遮挡鱼体。
            node.renderingOrder = 12
            root.addChildNode(node)
            droplets.append(Droplet(node: node, active: false, life: 0,
                                    origin: SCNVector3Zero, velocity: SCNVector3Zero))
        }
    }

    /// 在水面位置触发一次水花；`big` 为大鱼时水平扩散放大一档。
    func fire(at position: SCNVector3, big: Bool) {
        let count = max(1, droplets.count)
        let spread = Self.baseSpread * (big ? Self.bigSpreadScale : 1)
        for index in droplets.indices {
            // 黄金角式均分 + 序号正弦抖动：方向不堆叠，也不依赖随机数。
            let angle = Double(index) / Double(count) * 2 * Double.pi
            let jitter = 0.7 + 0.3 * sin(Double(index) * 2.399963)
            let vx = cos(angle) * spread * jitter
            let vz = sin(angle) * spread * jitter
            let vy = Self.baseLift * (0.75 + 0.25 * jitter)
            droplets[index].active = true
            droplets[index].life = 0
            droplets[index].origin = position
            droplets[index].velocity = SCNVector3(Float(vx), Float(vy), Float(vz))
            droplets[index].node.isHidden = false
        }
    }

    /// 每帧推进颗粒抛物线；落回水面 y≈0 或超过存活上限即隐藏。
    func update(dt: Double) {
        let clamped = min(max(dt.isFinite ? dt : 0, 0), 0.1)
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0
        for index in droplets.indices {
            guard droplets[index].active else { continue }
            droplets[index].life += clamped
            let life = droplets[index].life
            if life >= Self.lifetimeSeconds {
                deactivate(index)
                continue
            }
            let origin = droplets[index].origin
            let velocity = droplets[index].velocity
            let y = origin.y + velocity.y * Float(life) + Float(0.5 * Self.gravity * life * life)
            if y <= 0 {
                deactivate(index)
                continue
            }
            let x = origin.x + velocity.x * Float(life)
            let z = origin.z + velocity.z * Float(life)
            droplets[index].node.position = SCNVector3(x, y, z)
        }
        SCNTransaction.commit()
    }

    /// 全部归位隐藏（一局结束 / 鱼影关闭时调用）。
    func reset() {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0
        for index in droplets.indices {
            deactivate(index)
        }
        SCNTransaction.commit()
    }

    private func deactivate(_ index: Int) {
        droplets[index].active = false
        droplets[index].life = 0
        droplets[index].node.isHidden = true
    }
}
