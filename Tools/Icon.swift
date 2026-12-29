import Foundation

func bytes(_ number: Int) -> Data {
  withUnsafeBytes(of: UInt32(number).bigEndian) { Data($0) }
}
func block(_ type: String, _ data: Data) -> Data {
  Data(type.utf8) + bytes(data.count + 8) + data
}
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
var icon = Data()
for (size, standard, retina) in [
  (16, "icp4", "ic11"), (32, "icp5", "ic12"), (128, "ic07", "ic13"),
  (256, "ic08", "ic14"), (512, "ic09", "ic10"),
] {
  for (type, suffix) in [(standard, ""), (retina, "@2x")] {
    let path = folder.appending(path: "icon_\(size)x\(size)\(suffix).png")
    icon += block(type, try Data(contentsOf: path))
  }
}
try block("icns", icon).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
