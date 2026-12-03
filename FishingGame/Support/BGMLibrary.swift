import AVFoundation
import Foundation

/// 音画同步预算（DOC-AUDIO §5）：≤ 2 帧 @60fps，≈ 33.3ms。
/// 抽成独立命名空间，单测可直接比对帧预算常量，不依赖引擎实例与音频会话。
enum AudioMix {
    /// 允许的最大同步帧（audio.syncFrames = 2）
    static let syncBudgetFrames: Int = 2
    /// 标称渲染帧率（fps）
    static let nominalFrameRate: Double = 60.0
    /// 同步预算（秒）：帧数 / 帧率
    static var syncBudgetSec: Double {
        Double(syncBudgetFrames) / nominalFrameRate
    }
}

/// R4 三套程序化 BGM（契约 §6）。
/// 全部运行时合成，不引外部音频文件；生成失败返回 nil，引擎降级为无 BGM，
/// 不影响既有环境音与事件音效。
enum BGMTrack: String, CaseIterable {
    case leisure
    case tense
    case rare

    /// 循环时长（秒）：休闲 / 中鱼紧张 8s，稀有鱼 10s。
    var loopSeconds: Double {
        switch self {
        case .leisure, .tense: return 8.0
        case .rare: return 10.0
        }
    }
}

/// BGM 合成库：纯函数式生成 PCM 数据，不起 AVAudioEngine，单测可直接调用。
/// 确定性约束：不使用随机数，所有声部由固定频率与固定节奏表算出，同曲每次合成结果一致。
enum BGMLibrary {

    /// 统一规格：44.1kHz / 单声道 / Float32（与现有环境音、事件音缓冲一致）
    static let sampleRate: Double = 44_100
    /// 首尾交叉拼接长度：50ms。
    /// 为什么必须做交叉：循环点若在波形非零处硬切，下一圈起点与上一圈终点电平跳变，
    /// 会听到「咔」的爆音；因此首尾各取 50ms 接缝带，用两侧共同平均波形替换，
    /// 保证接缝两侧逐样本一致，而不是在非零样本上截断。
    static let loopCrossfadeSec: Double = 0.05
    /// BGM 峰值归一化目标：低于事件音峰值 0.25（−12dBFS）约 8dB，
    /// 避免 BGM 盖过人声级水花音效（DOC-AUDIO §7.2）。
    private static let bgmPeak: Double = 0.12

    // MARK: - 对外入口

    /// 纯数据入口：返回 Float 样本数组；格式异常或帧长非法时返回 nil。
    static func samples(for track: BGMTrack) -> [Float]? {
        let frames = Int(track.loopSeconds * sampleRate)
        guard frames > 0 else { return nil }
        var mix = [Double](repeating: 0, count: frames)
        switch track {
        case .leisure: composeLeisure(into: &mix, frames: frames)
        case .tense: composeTense(into: &mix, frames: frames)
        case .rare: composeRare(into: &mix, frames: frames)
        }
        applySeamCrossfade(&mix, frames: frames)
        normalize(&mix, peak: bgmPeak)
        return mix.map { Float($0) }
    }

    /// 包装成 PCM 缓冲；格式 / 容量 / 通道指针任一失败即返回 nil（上层走降级路径，不崩）。
    static func makeBuffer(for track: BGMTrack) -> AVAudioPCMBuffer? {
        guard let samples = samples(for: track) else { return nil }
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else {
            return nil
        }
        let capacity = AVAudioFrameCount(samples.count)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else {
            return nil
        }
        buffer.frameLength = capacity
        guard let channel = buffer.floatChannelData?[0] else { return nil }
        for i in samples.indices {
            channel[i] = samples[i]
        }
        return buffer
    }

    // MARK: - 三套乐谱（固定频率 + 固定节奏表，无随机）

    /// leisure 休闲：慢速和弦垫 + 轻微水滴点音；音高落在 110–220Hz 五声音阶区间。
    private static func composeLeisure(into mix: inout [Double], frames: Int) {
        let seconds = BGMTrack.leisure.loopSeconds
        // 和弦垫：A2 / E3 / A3，包络按整周期呼吸（一个 LFO 周期 = 曲长），
        // 保证包络在循环首尾取值一致，不依赖接缝交叉兜底电平跳变。
        let pad: [(freq: Double, weight: Double)] = [
            (110.0, 0.50),
            (165.0, 0.30),
            (220.0, 0.22)
        ]
        // 五声音阶水滴点音（110–220Hz），时刻与频率均固定。
        let drops: [(time: Double, freq: Double)] = [
            (0.60, 110.0),
            (2.20, 137.5),
            (3.80, 146.875),
            (5.40, 165.0),
            (7.00, 192.5)
        ]
        for i in 0..<frames {
            let t = Double(i) / sampleRate
            let breath = 0.7 + 0.3 * sin(2 * Double.pi * t / seconds)
            var s = 0.0
            for note in pad {
                s += note.weight * sin(2 * Double.pi * note.freq * t)
                // 第二谐波弱混入，垫音更暖，不增加声部数量
                s += note.weight * 0.22 * sin(2 * Double.pi * 2 * note.freq * t)
            }
            mix[i] = s * 0.5 * breath
        }
        for drop in drops {
            let start = Int(drop.time * sampleRate)
            let noteFrames = Int(0.45 * sampleRate)
            guard start >= 0, start < frames else { continue }   // 越界音符直接跳过，避免非法 Range 崩溃
            for i in start..<min(frames, start + noteFrames) {
                let dt = Double(i - start) / sampleRate
                let env = exp(-dt / 0.12)
                var plink = sin(2 * Double.pi * drop.freq * dt)
                plink += 0.15 * sin(2 * Double.pi * 2 * drop.freq * dt)
                mix[i] += 0.32 * env * plink
            }
        }
    }

    /// tense 中鱼紧张：每 0.25s 一个脉冲，音高 8 步上行模进；8s 内 32 个脉冲整周期平铺。
    private static func composeTense(into mix: inout [Double], frames: Int) {
        let seconds = BGMTrack.tense.loopSeconds
        let slot = 0.25
        let slots = Int(seconds / slot)
        for k in 0..<slots {
            // 脉冲起点偏移半格，避开首尾 50ms 接缝带，接缝处只留平稳底噪
            let t0 = Double(k) * slot + slot / 2.0
            let start = Int(t0 * sampleRate)
            let semitone = Double(k % 8)
            let freq = 110.0 * pow(2.0, semitone / 12.0)
            let pulseFrames = Int(0.16 * sampleRate)
            guard start >= 0, start < frames else { continue }   // 越界脉冲直接跳过，避免非法 Range 崩溃
            for i in start..<min(frames, start + pulseFrames) {
                let dt = Double(i - start) / sampleRate
                let env = exp(-dt / 0.05)
                var pulse = sin(2 * Double.pi * freq * dt)
                pulse += 0.30 * sin(2 * Double.pi * 2 * freq * dt)
                pulse += 0.15 * sin(2 * Double.pi * 3 * freq * dt)
                mix[i] += 0.30 * env * pulse
            }
        }
        // 持续低频底音制造紧张感；整周期正弦，循环首尾相位一致。
        for i in 0..<frames {
            let t = Double(i) / sampleRate
            mix[i] += 0.08 * sin(2 * Double.pi * 110.0 * t)
        }
    }

    /// rare 稀有鱼：明亮琶音 + 高频泛音 shimmer；10s 内每 0.5s 一步，共 20 步。
    private static func composeRare(into mix: inout [Double], frames: Int) {
        let seconds = BGMTrack.rare.loopSeconds
        let arp = [220.0, 277.18, 329.63, 440.0, 554.37, 659.25]
        let step = 0.5
        let steps = Int(seconds / step)
        for k in 0..<steps {
            let t0 = Double(k) * step + 0.1
            let start = Int(t0 * sampleRate)
            let freq = arp[k % arp.count]
            let noteFrames = Int(0.42 * sampleRate)
            guard start >= 0, start < frames else { continue }   // 越界音符直接跳过，避免非法 Range 崩溃
            for i in start..<min(frames, start + noteFrames) {
                let dt = Double(i - start) / sampleRate
                let env = exp(-dt / 0.14)
                var note = sin(2 * Double.pi * freq * dt)
                note += 0.25 * sin(2 * Double.pi * 2 * freq * dt)
                mix[i] += 0.28 * env * note
            }
        }
        // 高频泛音：LFO 一个周期对齐曲长，缓慢起伏，模拟稀有鱼出场的明亮光晕。
        for i in 0..<frames {
            let t = Double(i) / sampleRate
            let lfo = 0.5 + 0.5 * sin(2 * Double.pi * t / seconds)
            mix[i] += 0.06 * lfo * sin(2 * Double.pi * 880.0 * t)
            mix[i] += 0.04 * lfo * sin(2 * Double.pi * 1320.0 * t)
        }
    }

    // MARK: - 后处理

    /// 接缝交叉：首尾 50ms 替换为两侧逐样本平均，循环点两侧电平一致，杜绝硬切爆音。
    private static func applySeamCrossfade(_ mix: inout [Double], frames: Int) {
        let cross = min(Int(loopCrossfadeSec * sampleRate), frames / 2)
        guard cross > 1 else { return }
        for i in 0..<cross {
            let head = mix[i]
            let tail = mix[frames - cross + i]
            let avg = (head + tail) / 2.0
            mix[i] = avg
            mix[frames - cross + i] = avg
        }
    }

    /// 峰值归一化：整曲峰值压到 bgmPeak；静音缓冲（峰值≈0）保持原样，不做除零。
    private static func normalize(_ mix: inout [Double], peak: Double) {
        var maxAbs = 0.0
        for v in mix {
            maxAbs = max(maxAbs, abs(v))
        }
        guard maxAbs > 1e-9 else { return }
        let gain = peak / maxAbs
        for i in mix.indices {
            mix[i] *= gain
        }
    }
}
