import Foundation
import SceneKit

/// R4 场景美术构建结果：对外报告实测三角面数与合批后的 draw call 数，
/// 供预算单测与场景诊断核对（单测不解析内部 source 布局，只读这三个计数）。
struct SceneryBuild {
    /// 挂到场景根下的装饰节点；合批几何挂在该节点或其子节点上。
    let node: SCNNode
    /// 实测三角面总数（与几何索引逐条对齐，不估算）。
    let triangleCount: Int
    /// 合批后的估算 draw call 数（一类装饰合并为 1 次提交）。
    let drawCallCount: Int
}
