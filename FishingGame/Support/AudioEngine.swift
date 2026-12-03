import AVFoundation
import Darwin
import Foundation

/// 三层混音引擎（会二决议）：
/// - 环境层：运行时合成粉噪 → 缓冲内两级低通 → 6s 无缝循环，稳态 ≈ −24dBFS（水岸底噪）
/// - 事件层：合成水花（attack 30ms / decay 120ms / 峰值 −12dBFS）与惊鱼轻掠
/// - 主混音：`.ambient` 会话，真静音（音量归零），中断恢复 200ms 淡入防爆音
/// 全部运行时合成，资源增量 0 字节（阿发红线：≤1.5MB）。
/// 阿声红线：真口出现瞬间零声音——本引擎不为真口播放任何事件音，
/// 提示由浮漂次级下压动画 + 轻震动承担。
/// 注：AVAudioUnitLowPass 为 macOS-only，故低通直接烘焙进合成缓冲（iOS 无该节点）。
///
/// v1.4.0（议题一修复）：
/// - M-05：6s 环境缓冲与事件缓冲改到后台串行队列合成，首局开钓不再在主线程做 26 万次迭代。
/// - M-04：淡入淡出改为可取消（token 版本号），快速「收竿→再开钓」不会被旧回调 pause 成全程无声。
/// - M-06：会话/引擎启动失败不再静默，回调 onStartupFailure 由上层提示。
final class AudioEngine: NSObject {

    static let shared = AudioEngine()

    /// 启动失败回调（主线程）；M-06
    var onStartupFailure: ((String) -> Void)?

    // MARK: 响度规格（决议）

    private enum Spec {
        static let sampleRate: Double = 44_100
        static let ambientGain: Float = 0.06      // 稳态 ≈ −24 dBFS
        static let eventPeak: Float = 0.25       // −12 dBFS
        static let attack: Double = 0.03          // 30ms
        static let decay: Double = 0.12           // 120ms
        static let fadeResume: Double = 0.2      // 中断恢复淡入
        static let ambientLoopSeconds: Double = 6
        static let bgmGain: Float = 0.12         // BGM 稳态音量（低于事件音 ≥8dB）
    }

    // MARK: 节点

    private let engine = AVAudioEngine()
    private let ambientPlayer = AVAudioPlayerNode()
    private let eventPlayer = AVAudioPlayerNode()
    /// 双 BGM player：交叉淡化时一进一出，禁止瞬时切歌（契约 §6）
    private let bgmPlayerA = AVAudioPlayerNode()
    private let bgmPlayerB = AVAudioPlayerNode()

    // MARK: 缓冲（后台合成，M-05）

    private struct Buffers {
        let ambient: AVAudioPCMBuffer
        let splashSmall: AVAudioPCMBuffer
        let splashBig: AVAudioPCMBuffer
        let scare: AVAudioPCMBuffer
    }

    private var buffers: Buffers?
    private var isPreparing = false
    private let prepareQueue = DispatchQueue(label: "com.taidiao.audio.prepare", qos: .userInitiated)

    private var ambientLoopScheduled = false

    // MARK: BGM 状态（R4）

    /// 已合成的 BGM 缓冲缓存；旧曲淡出完成后释放对应条目
    private var bgmBuffers: [BGMTrack: AVAudioPCMBuffer] = [:]
    private var activeBGMPlayer: AVAudioPlayerNode?
    private var activeBGMTrack: BGMTrack?
    /// 上层请求的当前曲目；引擎未启动时先记下，启动后挂接
    private var requestedBGM: BGMTrack?
    /// BGM 淡变代次：与主混音 fadeToken 同理，作废在途 ramp 回调
    private var bgmFadeToken = UUID()

    // MARK: 卡点测量（R4）

    /// 最近 50 条「触发 → 实际播放」时间差（ms），只追加、不阻塞播放链路
    private var syncRecords: [(event: String, ms: Double)] = []

    // MARK: 状态

    private var isRunning = false
    private var wantsActive = false
    /// 淡入淡出代次：新一次淡变或重新激活会作废旧回调（M-04）
    private var fadeToken = UUID()

    // MARK: - 初始化

    private override init() {
        super.init()
        connectGraph()
        observeMuteKey()
        observeInterruptions()
    }

    // MARK: 生命周期

    /// 进入对局：启动引擎与环境层（淡入 200ms）
    func activate() {
        wantsActive = true
        fadeToken = UUID()          // 作废在途淡出，避免旧回调把引擎 pause 掉（M-04）
        prepareIfNeeded()
        if isRunning {
            fadeMaster(to: soundOn ? 1 : 0, duration: 0.15)
            return
        }
        guard buffers != nil else { return }   // 缓冲就绪后自动启动
        startEngine(fadeDuration: Spec.fadeResume)
    }

    /// 收竿：200ms 淡出后暂停
    func deactivate() {
        wantsActive = false
        guard isRunning else { return }
        fadeMaster(to: 0, duration: Spec.fadeResume) { [weak self] in
            guard let self else { return }
            self.ambientPlayer.pause()
            self.eventPlayer.pause()
            self.bgmPlayerA.pause()
            self.bgmPlayerB.pause()
            self.engine.pause()
            self.isRunning = false
        }
    }

    /// 后台合成缓冲（只做一次），完成后若仍在等待激活则自动启动
    private func prepareIfNeeded() {
        guard buffers == nil, !isPreparing else { return }
        isPreparing = true
        prepareQueue.async { [weak self] in
            guard let self else { return }
            let built = Buffers(
                ambient: AudioEngine.synthAmbient(seconds: Spec.ambientLoopSeconds),
                splashSmall: AudioEngine.synthSplash(seconds: 0.45, thump: false),
                splashBig: AudioEngine.synthSplash(seconds: 0.6, thump: true),
                scare: AudioEngine.synthScare(seconds: 0.35)
            )
            DispatchQueue.main.async {
                self.buffers = built
                self.isPreparing = false
                if self.wantsActive, !self.isRunning {
                    self.startEngine(fadeDuration: Spec.fadeResume)
                }
            }
        }
    }

    private func startEngine(fadeDuration: Double) {
        guard let buffers else {
            prepareIfNeeded()
            return
        }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.ambient, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            reportFailure("音频会话不可用 · 已静音继续")
            return
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            reportFailure("音频引擎启动失败 · 已静音继续")
            return
        }
        isRunning = true
        engine.mainMixerNode.outputVolume = 0
        if !ambientLoopScheduled {
            ambientPlayer.scheduleBuffer(buffers.ambient, at: nil, options: .loops, completionHandler: nil)
            ambientLoopScheduled = true
        }
        if !ambientPlayer.isPlaying { ambientPlayer.play() }
        if !eventPlayer.isPlaying { eventPlayer.play() }
        resumeBGMAfterEngineStart()
        fadeMaster(to: soundOn ? 1 : 0, duration: fadeDuration)
    }

    private func reportFailure(_ message: String) {
        DispatchQueue.main.async { [weak self] in
            self?.onStartupFailure?(message)
        }
    }

    // MARK: 事件层

    /// 中鱼水花（小鱼清脆 / 大鱼低沉带体腔）
    func playSplash(big: Bool) {
        guard isRunning, soundOn, let buffers else { return }
        eventPlayer.scheduleBuffer(big ? buffers.splashBig : buffers.splashSmall, at: nil, completionHandler: nil)
    }

    /// 惊鱼轻掠（低于环境 +6dB，不上报点）
    func playScare() {
        guard isRunning, soundOn, let buffers else { return }
        eventPlayer.scheduleBuffer(buffers.scare, at: nil, completionHandler: nil)
    }

    // MARK: BGM（R4：双 player 交叉淡化）

    /// 当前请求 / 正在播放的 BGM 曲目；无 BGM 时为 nil。
    var currentBGM: BGMTrack? { requestedBGM }

    /// 切换 BGM：同一曲不重启；切换时新曲从 0 淡入、旧曲在
    /// `VisualSpec.Audio3D.bgmCrossfadeSec` 内淡出后停止并释放缓冲。
    /// 缓冲合成失败时降级为无 BGM，不影响环境音与事件音。
    func setBGM(_ track: BGMTrack) {
        guard requestedBGM != track else { return }   // 同一曲不打断循环缓冲
        requestedBGM = track
        guard isRunning else { return }                // 引擎起来后在 startEngine 挂接
        transitionBGM(to: track)
    }

    // MARK: 卡点测量（R4）

    /// 记录一次「事件触发 → 实际播放」的时间差。
    /// - Parameters:
    ///   - event: 事件标识（仅用于诊断归类，不参与播放决策）
    ///   - hostTime: 触发时刻的主机时钟秒数，取 `Self.currentHostTimeSeconds()`。
    /// 为什么用主机时钟：主机时钟（mach_absolute_time 同源）单调递增且与音频渲染
    /// 时间轴一致，不会被系统时间回拨或调度抖动污染；本方法只做数组追加，
    /// 不触碰播放链路，不构成阻塞。
    func markAudioTrigger(_ event: String, at hostTime: CFTimeInterval) {
        let now = Self.currentHostTimeSeconds()
        var ms = (now - hostTime) * 1000.0
        if ms < 0 { ms = 0 }   // 时钟同源单调，负值仅来自调度错位，钳到 0 避免污染统计
        syncRecords.append((event, ms))
        if syncRecords.count > 50 {
            syncRecords.removeFirst(syncRecords.count - 50)
        }
    }

    /// 最近一次卡点测量结果（ms）；尚无记录时为 0。
    var lastSyncMs: Double { syncRecords.last?.ms ?? 0 }

    /// 当前主机时钟秒数（AVAudioTime 主机时钟换算），供触发方在同一时间轴上取点。
    static func currentHostTimeSeconds() -> CFTimeInterval {
        AVAudioTime.seconds(forHostTime: mach_absolute_time())
    }

    // MARK: BGM 内部实现

    /// 引擎启动 / 中断恢复后挂接 BGM：从未播放过则直接起播；已在播则恢复 player。
    private func resumeBGMAfterEngineStart() {
        guard let track = requestedBGM else { return }
        guard let activeBGMPlayer else {
            startBGMImmediately(track)
            return
        }
        if !activeBGMPlayer.isPlaying { activeBGMPlayer.play() }
    }

    /// 取（并缓存）某首 BGM 的合成缓冲；合成失败返回 nil，上层降级为无 BGM。
    private func bgmBuffer(for track: BGMTrack) -> AVAudioPCMBuffer? {
        if let cached = bgmBuffers[track] { return cached }
        guard let buffer = BGMLibrary.makeBuffer(for: track) else { return nil }
        bgmBuffers[track] = buffer
        return buffer
    }

    /// 直接起播指定曲目（用于引擎首次启动，无淡入对比对象）。
    private func startBGMImmediately(_ track: BGMTrack) {
        guard let buffer = bgmBuffer(for: track) else { return }
        let player = bgmPlayerA
        player.stop()
        player.volume = 0
        player.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
        player.play()
        activeBGMPlayer = player
        activeBGMTrack = track
        player.volume = Spec.bgmGain
    }

    /// 双 player 交叉淡化：新曲进空闲 player 从 0  ramp 到稳态音量，
    /// 旧曲同时从稳态音量 ramp 到 0；ramp 结束后旧曲停止并释放缓冲。
    /// 为什么用双 player + 音量 ramp 而不是 schedule 切换：单 player 换缓冲会在
    /// 接缝处瞬时截断，听感是「切歌」；双 player 重叠播放 + 线性音量斜坡才是过渡。
    private func transitionBGM(to track: BGMTrack) {
        guard let newBuffer = bgmBuffer(for: track) else {
            fadeOutActiveBGM()
            return
        }
        let outPlayer = activeBGMPlayer
        let oldTrack = activeBGMTrack
        let inPlayer: AVAudioPlayerNode = (activeBGMPlayer === bgmPlayerA) ? bgmPlayerB : bgmPlayerA
        inPlayer.stop()
        inPlayer.volume = 0
        inPlayer.scheduleBuffer(newBuffer, at: nil, options: .loops, completionHandler: nil)
        inPlayer.play()
        activeBGMPlayer = inPlayer
        activeBGMTrack = track

        let crossfade = VisualSpec.Audio3D.bgmCrossfadeSec
        bgmFadeToken = UUID()
        let token = bgmFadeToken
        let steps = 10
        let stepTime = max(crossfade / Double(steps), 0.01)
        let target = Spec.bgmGain
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            for i in 1...steps {
                Thread.sleep(forTimeInterval: stepTime)
                let w = Float(i) / Float(steps)
                DispatchQueue.main.async {
                    guard let self, self.bgmFadeToken == token else { return }
                    inPlayer.volume = target * w
                    outPlayer?.volume = target * (1 - w)
                }
            }
            DispatchQueue.main.async {
                guard let self, self.bgmFadeToken == token else { return }
                outPlayer?.stop()
                outPlayer?.volume = 0
                // 旧曲缓冲释放；新曲留在缓存便于后续回切
                if let oldTrack, oldTrack != track {
                    self.bgmBuffers[oldTrack] = nil
                }
            }
        }
    }

    /// 合成失败 / 主动清场：旧曲在一个交叉淡化周期内淡出后停止，不挂新曲。
    private func fadeOutActiveBGM() {
        guard let outPlayer = activeBGMPlayer else { return }
        bgmFadeToken = UUID()
        let token = bgmFadeToken
        let crossfade = VisualSpec.Audio3D.bgmCrossfadeSec
        let steps = 10
        let stepTime = max(crossfade / Double(steps), 0.01)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            for i in 1...steps {
                Thread.sleep(forTimeInterval: stepTime)
                let w = Float(i) / Float(steps)
                DispatchQueue.main.async {
                    guard let self, self.bgmFadeToken == token else { return }
                    outPlayer.volume = Spec.bgmGain * (1 - w)
                }
            }
            DispatchQueue.main.async {
                guard let self, self.bgmFadeToken == token else { return }
                outPlayer.stop()
                outPlayer.volume = 0
                self.activeBGMPlayer = nil
                self.activeBGMTrack = nil
                self.bgmBuffers.removeAll()
            }
        }
    }

    // MARK: 静音开关（真静音：主混音归零 + 事件层停发）

    private var soundOn: Bool {
        UserDefaults.standard.object(forKey: "soundOn") == nil
            ? true
            : UserDefaults.standard.bool(forKey: "soundOn")
    }

    private func observeMuteKey() {
        UserDefaults.standard.addObserver(self, forKeyPath: "soundOn", options: [.new], context: nil)
    }

    override func observeValue(
        forKeyPath keyPath: String?,
        of object: Any?,
        change: [NSKeyValueChangeKey: Any]?,
        context: UnsafeMutableRawPointer?
    ) {
        if keyPath == "soundOn" {
            guard isRunning else { return }
            fadeMaster(to: soundOn ? 1 : 0, duration: 0.15)
        } else {
            super.observeValue(forKeyPath: keyPath, of: object, change: change, context: context)
        }
    }

    // MARK: 中断处理（恢复 200ms 淡入防爆音）

    private func observeInterruptions() {
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self else { return }
            guard let info = note.userInfo,
                  let typeRaw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else { return }
            switch type {
            case .began:
                self.isRunning = false
            case .ended:
                if self.wantsActive {
                    self.startEngine(fadeDuration: Spec.fadeResume)
                }
            @unknown default:
                break
            }
        }
    }

    // MARK: 主混音淡入淡出（分步斜坡，可取消）

    private func fadeMaster(to target: Float, duration: Double, completion: (() -> Void)? = nil) {
        fadeToken = UUID()
        let token = fadeToken
        let mixer = engine.mainMixerNode
        let start = mixer.outputVolume
        let steps = 10
        let stepTime = max(duration / Double(steps), 0.01)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            for i in 1...steps {
                Thread.sleep(forTimeInterval: stepTime)
                let value = start + (target - start) * Float(i) / Float(steps)
                DispatchQueue.main.async {
                    guard let self, self.fadeToken == token else { return }
                    mixer.outputVolume = value
                }
            }
            DispatchQueue.main.async {
                guard let self, self.fadeToken == token else { return }
                mixer.outputVolume = target
                completion?()
            }
        }
    }

    // MARK: 图连接

    private func connectGraph() {
        engine.attach(ambientPlayer)
        engine.attach(eventPlayer)
        engine.attach(bgmPlayerA)
        engine.attach(bgmPlayerB)
        let format = AudioEngine.format
        engine.connect(ambientPlayer, to: engine.mainMixerNode, format: format)
        engine.connect(eventPlayer, to: engine.mainMixerNode, format: format)
        engine.connect(bgmPlayerA, to: engine.mainMixerNode, format: format)
        engine.connect(bgmPlayerB, to: engine.mainMixerNode, format: format)
        ambientPlayer.volume = Spec.ambientGain
        eventPlayer.volume = 1
        bgmPlayerA.volume = 0
        bgmPlayerB.volume = 0
        engine.mainMixerNode.outputVolume = 0
    }

    // MARK: 运行时合成（静态：后台队列可用）

    private static let format = AVAudioFormat(standardFormatWithSampleRate: Spec.sampleRate, channels: 1)!

    private static func makeBuffer(frames: Int) -> AVAudioPCMBuffer {
        let buffer = AVAudioPCMBuffer(
            pcmFormat: format,
            frameCapacity: AVAudioFrameCount(frames)
        )!
        buffer.frameLength = AVAudioFrameCount(frames)
        return buffer
    }

    /// 粉噪（Paul Kellet）→ 两级一阶低通（≈480Hz 转折）× 6s 整周期呼吸包络 → 循环无缝
    private static func synthAmbient(seconds: Double) -> AVAudioPCMBuffer {
        let frames = Int(seconds * Spec.sampleRate)
        let buffer = makeBuffer(frames: frames)
        guard let channel = buffer.floatChannelData?[0] else { return buffer }
        var b0 = 0.0, b1 = 0.0, b2 = 0.0, b3 = 0.0, b4 = 0.0, b5 = 0.0
        var lp1 = 0.0, lp2 = 0.0
        let alpha = 0.12
        for i in 0..<frames {
            let white = Double.random(in: -1...1)
            b0 = 0.99886 * b0 + white * 0.0555179
            b1 = 0.99332 * b1 + white * 0.0750759
            b2 = 0.96900 * b2 + white * 0.1538520
            b3 = 0.86650 * b3 + white * 0.3104856
            b4 = 0.55000 * b4 + white * 0.5329522
            b5 = -0.7616 * b5 - white * 0.0168980
            let pink = (b0 + b1 + b2 + b3 + b4 + b5 + white * 0.5362) * 0.11
            lp1 += alpha * (pink - lp1)
            lp2 += alpha * (lp1 - lp2)
            let shaped = lp2 * 2.5
            let t = Double(i) / Spec.sampleRate
            let lfo = 0.65 + 0.35 * sin(2 * Double.pi * t / seconds)
            channel[i] = Float(shaped * lfo)
        }
        return buffer
    }

    /// 水花：噪声 × (attack 30ms 线性 / decay 120ms 指数)，峰值 −12dBFS；大鱼加低频体腔
    private static func synthSplash(seconds: Double, thump: Bool) -> AVAudioPCMBuffer {
        let frames = Int(seconds * Spec.sampleRate)
        let buffer = makeBuffer(frames: frames)
        guard let channel = buffer.floatChannelData?[0] else { return buffer }
        for i in 0..<frames {
            let t = Double(i) / Spec.sampleRate
            let env: Double
            if t < Spec.attack {
                env = t / Spec.attack
            } else {
                env = exp(-(t - Spec.attack) / Spec.decay)
            }
            var sample = Double.random(in: -1...1) * env
            if thump {
                sample += 0.7 * env * sin(2 * Double.pi * 150 * t)
            }
            channel[i] = Float(sample) * Spec.eventPeak
        }
        return buffer
    }

    /// 惊鱼轻掠：平滑噪声 × 正弦起伏包络，峰值 0.12（低于环境 +6dB）
    private static func synthScare(seconds: Double) -> AVAudioPCMBuffer {
        let frames = Int(seconds * Spec.sampleRate)
        let buffer = makeBuffer(frames: frames)
        guard let channel = buffer.floatChannelData?[0] else { return buffer }
        var smooth = 0.0
        for i in 0..<frames {
            let t = Double(i) / Spec.sampleRate
            let white = Double.random(in: -1...1)
            smooth = (smooth + white) / 2
            let env = sin(Double.pi * t / seconds)
            channel[i] = Float(smooth * env * 0.12)
        }
        return buffer
    }
}
