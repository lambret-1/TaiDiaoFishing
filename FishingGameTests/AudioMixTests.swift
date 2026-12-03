import AVFoundation
import XCTest
@testable import FishingGame

/// R4 音频混音回归用例：纯数据 / 常量校验，不启动 AVAudioEngine、不激活音频会话。
/// 覆盖：三套 BGM 时长与采样率、循环接缝无爆音、交叉淡化常量、卡点同步预算常量。
final class AudioMixTests: XCTestCase {

    // MARK: - 工具

    private func makeBuffer(_ track: BGMTrack) -> AVAudioPCMBuffer? {
        BGMLibrary.makeBuffer(for: track)
    }

    private func peak(of buffer: AVAudioPCMBuffer) -> Float {
        guard let channel = buffer.floatChannelData?[0] else { return 0 }
        var peak: Float = 0
        for i in 0..<Int(buffer.frameLength) {
            peak = max(peak, abs(channel[i]))
        }
        return peak
    }

    // MARK: - ① 时长与采样率

    func testBGMFormatAndDuration() {
        // 曲目声明时长：leisure / tense 8s，rare 10s
        XCTAssertEqual(BGMTrack.leisure.loopSeconds, 8.0, accuracy: 0.01)
        XCTAssertEqual(BGMTrack.tense.loopSeconds, 8.0, accuracy: 0.01)
        XCTAssertEqual(BGMTrack.rare.loopSeconds, 10.0, accuracy: 0.01)

        for track in BGMTrack.allCases {
            guard let buffer = makeBuffer(track) else {
                XCTFail("BGM 缓冲生成失败: \(track.rawValue)")
                return
            }
            let actualSec = Double(buffer.frameLength) / BGMLibrary.sampleRate
            XCTAssertEqual(actualSec, track.loopSeconds, accuracy: 0.01, "\(track.rawValue) 时长")
            XCTAssertEqual(buffer.format.sampleRate, BGMLibrary.sampleRate, accuracy: 0.01)
            XCTAssertEqual(buffer.format.channelCount, UInt32(1), "\(track.rawValue) 应为单声道")
            XCTAssertGreaterThan(peak(of: buffer), 0.0, "\(track.rawValue) 峰值不应为零")
        }
    }

    // MARK: - ② 循环点无爆音

    func testLoopSeamNoClick() {
        let crossFrames = Int(BGMLibrary.loopCrossfadeSec * BGMLibrary.sampleRate)
        for track in BGMTrack.allCases {
            guard let buffer = makeBuffer(track) else {
                XCTFail("BGM 缓冲生成失败: \(track.rawValue)")
                return
            }
            guard let channel = buffer.floatChannelData?[0] else {
                XCTFail("\(track.rawValue) 通道指针不可用")
                return
            }
            let frames = Int(buffer.frameLength)
            let peak = peak(of: buffer)
            guard peak > 1e-9 else {
                XCTFail("\(track.rawValue) 峰值为零，无法归一化比对")
                return
            }
            // 峰值归一化后，首尾 50ms 逐样本差绝对值应 < 0.02（接缝两侧一致，无硬切跳变）
            var maxDiff: Float = 0
            for i in 0..<crossFrames {
                let head = channel[i] / peak
                let tail = channel[frames - crossFrames + i] / peak
                maxDiff = max(maxDiff, abs(head - tail))
            }
            XCTAssertLessThan(maxDiff, 0.02, "\(track.rawValue) 循环接缝样本差超限")
        }
    }

    // MARK: - ③ 交叉淡化常量

    func testCrossfadeConstant() {
        // ≥0.8s：短于此会听出「切换」而不是「过渡」（VisualSpec.Audio3D 只读口径）
        XCTAssertGreaterThanOrEqual(VisualSpec.Audio3D.bgmCrossfadeSec, 0.8)
    }

    // MARK: - ④ 卡点预算常量

    func testSyncBudgetConstant() {
        // 同步预算取 2 帧；@60fps 下 2.0/60.0 ≈ 33.3ms，偏差 ≤1ms
        XCTAssertEqual(AudioMix.syncBudgetFrames, 2)
        let budgetMs = AudioMix.syncBudgetSec * 1000.0
        let referenceMs = 2.0 / 60.0 * 1000.0
        XCTAssertEqual(budgetMs, referenceMs, accuracy: 1.0)
    }
}
