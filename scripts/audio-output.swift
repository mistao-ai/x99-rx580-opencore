// audio-output.swift - X99 黑苹果音频输出诊断/切换工具
// 编译: swiftc -O audio-output.swift -o audio-output
// 用法:
//   audio-output list          列出所有 CoreAudio 设备与状态
//   audio-output set BT66      按名称(或设备 ID)设为默认输出 + 默认系统输出
//   audio-output test          播放系统测试音(验证当前默认输出是否真的出声)
import CoreAudio
import Foundation

let system = AudioObjectID(kAudioObjectSystemObject)

func addr(_ sel: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope,
          _ element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(mSelector: sel, mScope: scope, mElement: element)
}
func getU32(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector,
            _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> UInt32? {
    var a = addr(sel, scope); var v: UInt32 = 0; var s = UInt32(MemoryLayout<UInt32>.size)
    return AudioObjectGetPropertyData(obj, &a, 0, nil, &s, &v) == noErr ? v : nil
}
func getFloat(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector,
              _ scope: AudioObjectPropertyScope, _ element: AudioObjectPropertyElement) -> Float32? {
    var a = addr(sel, scope, element); var v: Float32 = 0; var s = UInt32(MemoryLayout<Float32>.size)
    return AudioObjectGetPropertyData(obj, &a, 0, nil, &s, &v) == noErr ? v : nil
}
func getID(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector) -> AudioObjectID? {
    var a = addr(sel, kAudioObjectPropertyScopeGlobal); var v: AudioObjectID = 0
    var s = UInt32(MemoryLayout<AudioObjectID>.size)
    return AudioObjectGetPropertyData(obj, &a, 0, nil, &s, &v) == noErr ? v : nil
}
func getStr(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector) -> String? {
    var a = addr(sel, kAudioObjectPropertyScopeGlobal); var v: Unmanaged<CFString>?
    var s = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    if AudioObjectGetPropertyData(obj, &a, 0, nil, &s, &v) == noErr, let x = v {
        return x.takeUnretainedValue() as String
    }
    return nil
}
func getIDs(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector,
            _ scope: AudioObjectPropertyScope) -> [AudioObjectID] {
    var a = addr(sel, scope); var s: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(obj, &a, 0, nil, &s) == noErr, s > 0 else { return [] }
    var ids = [AudioObjectID](repeating: 0, count: Int(s) / MemoryLayout<AudioObjectID>.size)
    return AudioObjectGetPropertyData(obj, &a, 0, nil, &s, &ids) == noErr ? ids : []
}
func setDefault(_ sel: AudioObjectPropertySelector, _ id: AudioObjectID) -> OSStatus {
    var a = addr(sel, kAudioObjectPropertyScopeGlobal); var v = id
    return AudioObjectSetPropertyData(system, &a, 0, nil,
                                      UInt32(MemoryLayout<AudioObjectID>.size), &v)
}
func fourcc(_ v: UInt32) -> String {
    let b = withUnsafeBytes(of: v.bigEndian) { Array($0) }
    return String(b.map { Character(UnicodeScalar($0)) })
}

let devices = getIDs(system, kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal)
let defOut = getID(system, kAudioHardwarePropertyDefaultOutputDevice) ?? 0
let defSys = getID(system, kAudioHardwarePropertyDefaultSystemOutputDevice) ?? 0
let defIn = getID(system, kAudioHardwarePropertyDefaultInputDevice) ?? 0
let cmd = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "list"

switch cmd {
case "list":
    print("默认输出=\(defOut)  默认系统输出=\(defSys)  默认输入=\(defIn)")
    for id in devices {
        let name = getStr(id, kAudioDevicePropertyDeviceNameCFString) ?? "?"
        let uid = getStr(id, kAudioDevicePropertyDeviceUID) ?? "?"
        let transport = fourcc(getU32(id, kAudioDevicePropertyTransportType) ?? 0)
        let alive = getU32(id, kAudioDevicePropertyDeviceIsAlive) ?? 999
        let hidden = getU32(id, AudioObjectPropertySelector(0x6869646e)) ?? 999
        let canDef = getU32(id, kAudioDevicePropertyDeviceCanBeDefaultDevice,
                            kAudioObjectPropertyScopeOutput) ?? 999
        let nOut = getIDs(id, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput).count
        let nIn = getIDs(id, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput).count
        let mute = getU32(id, kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput) ?? 999
        let vol = getFloat(id, AudioObjectPropertySelector(0x766f6c6d),
                           kAudioObjectPropertyScopeOutput, kAudioObjectPropertyElementMain)
        let flags = (id == defOut ? " [默认输出]" : "") + (id == defSys ? " [系统输出]" : "")
                  + (id == defIn ? " [默认输入]" : "")
        print("ID=\(id) \(name)\(flags)")
        print("    UID=\(uid)")
        print("    transport=\(transport) alive=\(alive) hidden=\(hidden) canDefault=\(canDef) out=\(nOut) in=\(nIn) mute=\(mute) volume=\(vol.map { String(format: "%.2f", $0) } ?? "n/a")")
    }
case "set":
    guard CommandLine.arguments.count > 2 else { print("用法: audio-output set <名称|ID>"); exit(2) }
    let key = CommandLine.arguments[2]
    var target: AudioObjectID? = AudioObjectID(key)
    if target == nil {
        target = devices.first { (getStr($0, kAudioDevicePropertyDeviceNameCFString) ?? "") == key }
    }
    if target == nil {
        target = devices.first { (getStr($0, kAudioDevicePropertyDeviceNameCFString) ?? "").lowercased().contains(key.lowercased()) }
    }
    guard let id = target else { print("未找到设备: \(key)"); exit(1) }
    let name = getStr(id, kAudioDevicePropertyDeviceNameCFString) ?? "?"
    let r1 = setDefault(kAudioHardwarePropertyDefaultOutputDevice, id)
    let r2 = setDefault(kAudioHardwarePropertyDefaultSystemOutputDevice, id)
    print("已把 \(name) (ID=\(id)) 设为默认输出: \(r1), 默认系统输出: \(r2)")
    print("现在默认输出=\(getID(system, kAudioHardwarePropertyDefaultOutputDevice) ?? 0)")
case "test":
    let p = Process()
    p.launchPath = "/usr/bin/afplay"
    p.arguments = ["/System/Library/Sounds/Ping.aiff"]
    try? p.run()
    p.waitUntilExit()
    print("测试音已播放 (退出码 \(p.terminationStatus))，当前默认输出 ID=\(defOut)")
default:
    print("用法: audio-output list | set <名称|ID> | test")
}
