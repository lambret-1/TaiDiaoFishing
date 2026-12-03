import Foundation
import SceneKit
import UIKit

/// R3 鱼体着色器：geometry 入口做体波顶点位移 + 解析式法线修正，surface 入口只做深度雾混色。
///
/// 为什么体波放在 geometry 入口：正弦行波在 CPU 侧逐顶点推会破坏 60fps，
/// 顶点着色阶段按 u/s 解析位移，零 CPU 开销；法线随 dz/dx 同步修正，避免摆动后高光塌陷。
enum FishShaderLibrary {

    static let timeKey = "uFishTime"
    static let tailHzKey = "uFishTailHz"
    static let lengthKey = "uFishLength"
    static let ampHeadKey = "uFishAmpHead"     // 米（峰峰/2）
    static let ampTailKey = "uFishAmpTail"     // 米（峰峰/2）
    static let waveLenKey = "uFishWaveLen"      // 米
    static let fogKey = "uFishFog"             // 0…0.25
    static let fogColorKey = "uFishFogColor"    // UIColor

    /// geometry 入口：沿体轴的正弦行波，头端摆幅小、尾端摆幅大。
    /// u=(x+L/2)/L，s=1-u；包络 env = ampHead + (ampTail-ampHead)·s²；
    /// phase = 2π·tailHz·time − 2π·s·L/waveLen；position.z += env·sin(phase)。
    static func bodyGeometryModifier() -> String {
        """
        uniform float uFishTime;
        uniform float uFishTailHz;
        uniform float uFishLength;
        uniform float uFishAmpHead;
        uniform float uFishAmpTail;
        uniform float uFishWaveLen;

        #pragma body
        vec3 p = _geometry.position.xyz;
        float L = uFishLength;
        float u = (p.x + L * 0.5) / L;
        float s = 1.0 - u;
        float env = uFishAmpHead + (uFishAmpTail - uFishAmpHead) * s * s;
        float phase = 6.2831853 * uFishTailHz * uFishTime
                    - 6.2831853 * s * L / uFishWaveLen;

        // 解析式求 dz/dx：包络随 s 变化 + 相位随 x 推进两项之和，
        // 用它把原法线剪切成位移后曲面的法线，避免顶点横移后光照仍按静态网格计算。
        float dEnvDx = -2.0 * (uFishAmpTail - uFishAmpHead) * s / L;
        float dPhaseDx = 6.2831853 / uFishWaveLen;
        float dzdx = dEnvDx * sin(phase) + env * cos(phase) * dPhaseDx;

        p.z += env * sin(phase);
        _geometry.position.xyz = p;

        vec3 n = _geometry.normal.xyz;
        // 把法线绕 Y 轴反向旋转 θ=atan(dz/dx)：位移后的曲面相当于原曲面倾斜 θ，
        // 直接用 n.x -= dzdx 会让法线在体侧被拉长、在背部不转动，高光位置会错。
        float theta = atan(dzdx);
        float ct = cos(theta);
        float st = sin(theta);
        n = normalize(vec3(n.x * ct - n.z * st, n.y, n.x * st + n.z * ct));
        _geometry.normal.xyz = n;
        """
    }

    /// surface 入口：只做雾混色，禁止改 alpha（鱼体不透明度恒由材质 transparency 控制）。
    static func bodySurfaceModifier() -> String {
        """
        uniform float uFishFog;
        uniform vec3 uFishFogColor;

        #pragma body
        _surface.diffuse.rgb = mix(_surface.diffuse.rgb, uFishFogColor.rgb, clamp(uFishFog, 0.0, 0.25));
        """
    }

    /// 把形态与摆频换算成的米制 uniform 写入材质；时间 / 雾量由 rig 每帧或按需刷新。
    static func applyUniforms(to material: SCNMaterial, morphology: FishMorphology, tailHz: Double) {
        let length = morphology.lengthMeters
        // 峰峰值换算成半幅振幅（位移围绕中线上下各摆 amp）
        let ampHead = VisualSpec.Fish3D.wavePeakToPeakHeadL * length / 2.0
        let ampTail = VisualSpec.Fish3D.wavePeakToPeakTailL * length / 2.0
        let waveLen = VisualSpec.FishMotion.waveLengthL * length

        material.setValue(NSNumber(value: 0.0), forKey: timeKey)
        material.setValue(NSNumber(value: tailHz), forKey: tailHzKey)
        material.setValue(NSNumber(value: length), forKey: lengthKey)
        material.setValue(NSNumber(value: ampHead), forKey: ampHeadKey)
        material.setValue(NSNumber(value: ampTail), forKey: ampTailKey)
        material.setValue(NSNumber(value: waveLen), forKey: waveLenKey)
        material.setValue(NSNumber(value: 0.0), forKey: fogKey)
        let fogHex = VisualSpec.Light.anchors["submerged"] ?? 0x123F63
        material.setValue(VisualColor.ui(fogHex), forKey: fogColorKey)
    }
}
