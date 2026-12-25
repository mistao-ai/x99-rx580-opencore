// mic-meter.swift - 实时麦克风输入电平表（X99 黑苹果）
// 编译: swiftc -O mic-meter.swift -o mic-meter
// 用法:
//   ./mic-meter         持续显示，Ctrl+C 停止
//   ./mic-meter 10      录 10 秒后退出并给出结论
// 对着麦克风说话 / 拧硬件增益旋钮时，看 dBFS 是否明显跳升。
import AVFoundation
import Foundation

let secs = CommandLine.arguments.count > 1 ? Int(CommandLine.arguments[1]) ?? 0 : 0
let engine = AVAudioEngine()
let input = engine.inputNode
let fmt = input.inputFormat(forBus: 0)

var peak: Float = 0
var sumSq: Double = 0
var frames: Int = 0
let lock = NSLock()
func reset() { lock.lock(); peak = 0; sumSq = 0; frames = 0; lock.unlock() }

input.installTap(onBus: 0, bufferSize: 1024, format: fmt) { buf, _ in
    guard let ch = buf.floatChannelData?[0] else { return }
    let n = Int(buf.frameLength)
    var s: Double = 0
    var p: Float = 0
    for i in 0..<n { let v = ch[i]; s += Double(v * v); if abs(v) > p { p = abs(v) } }
    lock.lock(); sumSq += s; frames += n; if p > peak { peak = p }; lock.unlock()
}

print("输入设备格式: \(fmt.sampleRate) Hz / \(fmt.channelCount) ch")
print("默认输入: USB Condenser Microphone (AppleUSBAudioEngine)")
print("电平参考: 正常说话约 -40 ~ -10 dBFS；只有本底噪声约 -90 dBFS")
print("对着麦克风说话，或转动麦克风上的增益/静音旋钮，观察数值变化")
print("------------------------------------------------------------")
do { try engine.start() } catch { print("启动失败: \(error)"); exit(1) }

var sec = 0
var best: Double = -120
while true {
    Thread.sleep(forTimeInterval: 1.0)
    lock.lock()
    let p = peak, sq = sumSq, n = frames
    lock.unlock()
    reset()
    sec += 1
    let rms = sqrt(sq / Double(max(n, 1)))
    let db = 20 * log10(max(rms, 1e-9))
    if db > best { best = db }
    let bars = max(0, min(40, Int((db + 90) / 90 * 40)))
    let bar = String(repeating: "#", count: bars) + String(repeating: ".", count: 40 - bars)
    print(String(format: "t=%2ds  peak=%.5f  rms=%.5f  %6.1f dBFS  |%@|", sec, p, rms, db, bar))
    fflush(stdout)
    if secs > 0 && sec >= secs { break }
}
engine.stop()
input.removeTap(onBus: 0)
print("------------------------------------------------------------")
print(String(format: "期间最高电平: %.1f dBFS", best))
if best < -80 { print("结论: 全程只有本底噪声 → 麦克风没有采集到声音（硬件侧：静音键/增益旋钮/麦克风头/连接）") }
else if best < -55 { print("结论: 有微弱信号，但增益偏低 → 调高麦克风硬件增益或靠近说话") }
else { print("结论: 麦克风正常拾音") }
