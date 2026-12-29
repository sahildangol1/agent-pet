// Compile together with PetCore. No screen capture or access to existing sessions.
import Foundation
import QuartzCore

func cpu(_ who: Int32) -> (Double, Int) {
  var info = rusage()
  precondition(getrusage(who, &info) == 0)
  let duration =
    Double(info.ru_utime.tv_sec + info.ru_stime.tv_sec) + Double(
      info.ru_utime.tv_usec + info.ru_stime.tv_usec) / 1e6
  return (duration, info.ru_maxrss)
}

@main enum Bench {
  static func main() throws {
    let atlases = try ["Maple", "Orbit"].map { name in
      Atlas(data: try Data(contentsOf: URL(fileURLWithPath: "Art/" + name + ".png")))!
    }
    let context = CGContext(
      data: nil, width: 128, height: 128, bitsPerComponent: 8, bytesPerRow: 512,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.interpolationQuality = .none
    let rect = CGRect(x: 0, y: 0, width: 128, height: 128)
    print("scenario,seconds,frames,selfCPU%,childrenCPU%,peakSelfBytes,peakChildBytes")
    for (name, count, duration) in [
      ("idle", 1, 12), ("one", 1, 12), ("five", 5, 12), ("ten", 10, 12),
      ("hidden", 0, 12), ("reconnect", 0, 16), ("soak", 10, 180),
    ] {
      let state: Activity = name == "idle" ? .idle : .working
      let interval = Motion.interval(
        for: Array(repeating: state, count: count), suspended: count == 0)
      let layers = (0..<count).map { _ in CALayer() }
      let start = ProcessInfo.processInfo.systemUptime
      let a = cpu(RUSAGE_SELF)
      let b = cpu(RUSAGE_CHILDREN)
      var n = 0
      var retry = Backoff()
      while true {
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        if elapsed >= Double(duration) { break }
        var wait = interval ?? Double(duration)
        if name == "reconnect", CommandLine.arguments.count == 2 {
          let task = Process()
          task.executableURL = URL(fileURLWithPath: CommandLine.arguments[1])
          task.arguments = [
            "--autostart=false", "-S", "unix:///private/tmp/agentpet-absent-" + UUID().uuidString,
            "events", "--all", "--json",
          ]
          task.standardOutput = FileHandle.nullDevice
          task.standardError = FileHandle.nullDevice
          try task.run()
          task.waitUntilExit()
          precondition(task.terminationStatus != 0)
          wait = Double(retry.next())
        }
        if count > 0 {
          autoreleasepool {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for (i, layer) in layers.enumerated() {
              let frame = atlases[i % 2].frame(state, Motion.frame(state, seconds: elapsed))
              layer.contents = frame
              context.clear(rect)
              context.draw(frame, in: rect)
            }
            CATransaction.commit()
            CATransaction.flush()
          }
          n += 1
        }
        Thread.sleep(forTimeInterval: min(wait, Double(duration) - elapsed))
      }
      let t = ProcessInfo.processInfo.systemUptime - start
      let end = cpu(RUSAGE_SELF)
      let child = cpu(RUSAGE_CHILDREN)
      print(
        String(
          format: "%@,%.2f,%d,%.4f,%.4f,%ld,%ld", name, t, n, 100 * (end.0 - a.0) / t,
          100 * (child.0 - b.0) / t, end.1, child.1))
    }
  }
}
