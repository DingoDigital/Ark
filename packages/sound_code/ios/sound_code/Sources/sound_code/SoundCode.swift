import AudioToolbox
import Flutter
import Foundation

/// Samples (16 bits, one channel) to AAC and back, on a thread of its own.
public class SoundCode: NSObject, FlutterPlugin {
  private let work = DispatchQueue(label: "sound")
  private var files: [Int: ExtAudioFileRef] = [:]
  private var sounds: [Int: FromMemory] = [:]
  private var next = 1

  public static func register(with registrar: FlutterPluginRegistrar) {
    let line = FlutterMethodChannel(name: "sound_code", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(SoundCode(), channel: line)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    work.async {
      let got: Any?
      do { got = try self.answer(call) } catch {
        got = FlutterError(code: "sound", message: "\(error)", details: nil)
      }
      DispatchQueue.main.async { result(got) }
    }
  }

  private func answer(_ c: FlutterMethodCall) throws -> Any? {
    let a = c.arguments as? [String: Any] ?? [:]
    let id = a["id"] as? Int ?? 0
    switch c.method {
    case "begin":
      files[next] = try begin(a["path"] as! String, Double(a["rate"] as! Int), UInt32(a["bits"] as! Int))
      next += 1
      return next - 1
    case "add":
      guard let f = files[id] else { throw Wrong.said("no such file") }
      var pcm = (a["pcm"] as! FlutterStandardTypedData).data
      let n = pcm.count
      try pcm.withUnsafeMutableBytes { p in
        var list = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(n), mData: p.baseAddress))
        try sure(ExtAudioFileWrite(f, UInt32(n / 2), &list))
      }
      return nil
    case "end":
      if let f = files.removeValue(forKey: id) { try sure(ExtAudioFileDispose(f)) }
      return nil
    case "open":
      let s = try FromMemory((a["bytes"] as! FlutterStandardTypedData).data)
      sounds[next] = s
      next += 1
      return [next - 1, Int(s.rate), Int(Double(s.frames) * 1000 / s.rate)]
    case "read":
      guard let s = sounds[id] else { throw Wrong.said("no such sound") }
      return FlutterStandardTypedData(bytes: try s.read(a["from"] as! Int, a["to"] as! Int))
    case "close":
      sounds.removeValue(forKey: id)
      return nil
    default:
      throw Wrong.said(c.method)
    }
  }

  private func begin(_ path: String, _ rate: Double, _ bits: UInt32) throws -> ExtAudioFileRef {
    var to = AudioStreamBasicDescription(mSampleRate: rate, mFormatID: kAudioFormatMPEG4AAC, mFormatFlags: 0, mBytesPerPacket: 0, mFramesPerPacket: 1024, mBytesPerFrame: 0, mChannelsPerFrame: 1, mBitsPerChannel: 0, mReserved: 0)
    var made: ExtAudioFileRef?
    try sure(ExtAudioFileCreateWithURL(URL(fileURLWithPath: path) as CFURL, kAudioFileAAC_ADTSType, &to, nil, AudioFileFlags.eraseFile.rawValue, &made))
    guard let f = made else { throw Wrong.said("no file") }
    var from = plain(rate)
    try sure(ExtAudioFileSetProperty(f, kExtAudioFileProperty_ClientDataFormat, UInt32(MemoryLayout.size(ofValue: from)), &from))
    // As small as it was asked for; if it isn't let, the usual size does.
    var converter: AudioConverterRef?
    var size = UInt32(MemoryLayout<AudioConverterRef?>.size)
    if ExtAudioFileGetProperty(f, kExtAudioFileProperty_AudioConverter, &size, &converter) == noErr, let c = converter {
      var b = bits
      AudioConverterSetProperty(c, kAudioConverterEncodeBitRate, 4, &b)
      var none: CFArray?
      ExtAudioFileSetProperty(f, kExtAudioFileProperty_ConverterConfig, UInt32(MemoryLayout<CFArray?>.size), &none)
    }
    return f
  }
}

private enum Wrong: Error { case said(String) }

private func sure(_ s: OSStatus) throws {
  if s != noErr { throw Wrong.said("iOS said \(s)") }
}

private func plain(_ rate: Double) -> AudioStreamBasicDescription {
  AudioStreamBasicDescription(mSampleRate: rate, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked, mBytesPerPacket: 2, mFramesPerPacket: 1, mBytesPerFrame: 2, mChannelsPerFrame: 1, mBitsPerChannel: 16, mReserved: 0)
}

private class FromMemory {
  let bytes: NSData
  var rate = 0.0
  var frames: Int64 = 0
  private var file: AudioFileID?
  private var sound: ExtAudioFileRef?

  init(_ data: Data) throws {
    bytes = data as NSData
    let me = Unmanaged.passUnretained(self).toOpaque()
    try sure(AudioFileOpenWithCallbacks(me, { who, at, n, to, got in
      let b = Unmanaged<FromMemory>.fromOpaque(who).takeUnretainedValue().bytes
      let have = max(0, min(Int64(n), Int64(b.length) - at))
      if have > 0 { memcpy(to, b.bytes + Int(at), Int(have)) }
      got.pointee = UInt32(have)
      return noErr
    }, nil, { Int64(Unmanaged<FromMemory>.fromOpaque($0).takeUnretainedValue().bytes.length) }, nil, 0, &file))
    try sure(ExtAudioFileWrapAudioFileID(file!, false, &sound))
    var is_ = AudioStreamBasicDescription()
    var size = UInt32(MemoryLayout.size(ofValue: is_))
    try sure(ExtAudioFileGetProperty(sound!, kExtAudioFileProperty_FileDataFormat, &size, &is_))
    rate = is_.mSampleRate
    size = 8
    try sure(ExtAudioFileGetProperty(sound!, kExtAudioFileProperty_FileLengthFrames, &size, &frames))
    var to = plain(rate)
    try sure(ExtAudioFileSetProperty(sound!, kExtAudioFileProperty_ClientDataFormat, UInt32(MemoryLayout.size(ofValue: to)), &to))
  }

  func read(_ from: Int, _ to: Int) throws -> Data {
    let a = Int64(Double(from) * rate / 1000), z = min(frames, Int64(Double(to) * rate / 1000))
    if z <= a { return Data() }
    try sure(ExtAudioFileSeek(sound!, a))
    var out = Data(count: Int(z - a) * 2)
    var had = 0
    let want = Int(z - a)
    try out.withUnsafeMutableBytes { p in
      while had < want {
        var n = UInt32(want - had)
        var list = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(mNumberChannels: 1, mDataByteSize: n * 2, mData: p.baseAddress! + had * 2))
        try sure(ExtAudioFileRead(sound!, &n, &list))
        if n == 0 { break }
        had += Int(n)
      }
    }
    return out.prefix(had * 2)
  }

  deinit {
    if let s = sound { ExtAudioFileDispose(s) }
    if let f = file { AudioFileClose(f) }
  }
}
