import AppKit

let pid = Int32(CommandLine.arguments[1])!
if CommandLine.arguments.count == 3 {
  guard let app = NSRunningApplication(processIdentifier: pid),
    app.bundleIdentifier == "app.agentpet.AgentPet", app.terminate()
  else { exit(1) }
} else {
  let windows =
    CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as! [[String: Any]]
  let pets = windows.filter { window in
    guard window["kCGWindowOwnerPID"] as? Int32 == pid,
      let bounds = window["kCGWindowBounds"] as? [String: Any]
    else { return false }
    return bounds["Height"] as? Int == 162 && bounds["Width"] as? Int == 128
  }
  print(pets.count)
}
