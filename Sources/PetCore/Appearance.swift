import CoreGraphics
import Foundation
import ImageIO

package enum Character: String, Codable, CaseIterable, Sendable {
  case maple = "Maple"
  case orbit = "Orbit"
  case sprig = "Sprig"
  case onyx = "Onyx"
  case custom = "Custom"
}

package struct Appearance: Codable, Equatable, Sendable {
  package var claude = Character.maple
  package var codex = Character.orbit
  // Optional so that settings saved before these agents existed still load.
  private var antigravity, opencode: Character?
  package subscript(species: Species) -> Character {
    get {
      switch species {
      case .claude: claude
      case .codex: codex
      case .antigravity: antigravity ?? .sprig
      case .opencode: opencode ?? .onyx
      }
    }
    set {
      switch species {
      case .claude: claude = newValue
      case .codex: codex = newValue
      case .antigravity: antigravity = newValue
      case .opencode: opencode = newValue
      }
    }
  }
  package var size = 128
  package var compact = false
  package var captions = true
  package var snap = true
  package var dim = false
  package var pack: Data?
  package init() {}

  package static func load(_ data: Data) -> Self? {
    guard data.count <= 6_000_000, let result = try? JSONDecoder().decode(Self.self, from: data),
      sizes.contains(result.size)
    else { return nil }
    if let pack = result.pack {
      guard Atlas(data: pack) != nil else { return nil }
    } else if Species.allCases.contains(where: { result[$0] == .custom }) {
      return nil
    }
    return result
  }
  package static let sizes = [64, 96, 128, 160, 192, 256]
}

package struct Placement: Codable, Sendable {
  package var origin: CGPoint?
  package var size: Int?
  package init() {}
  package static func clamp(_ point: CGPoint, size: CGSize, screen: CGRect, snap: Bool) -> CGPoint {
    func axis(_ point: CGFloat, _ minValue: CGFloat, _ maxValue: CGFloat) -> CGFloat {
      let margin: CGFloat = snap ? 14 : 0
      if point <= minValue + margin { return minValue }
      return max(minValue, min(point >= maxValue - margin ? maxValue : point, maxValue))
    }
    return CGPoint(
      x: axis(point.x, screen.minX, screen.maxX - size.width),
      y: axis(point.y, screen.minY, screen.maxY - size.height))
  }
}

package final class Atlas {
  private let image: CGImage
  private let rows: Int
  private var frames: [Int: [CGImage]] = [:]
  package init?(data: Data) {
    guard data.count <= 4_000_000, let source = CGImageSourceCreateWithData(data as CFData, nil),
      CGImageSourceGetCount(source) == 1,
      let type = CGImageSourceGetType(source) as String?,
      ["public.png", "org.webmproject.webp"].contains(type),
      let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let w = props[kCGImagePropertyPixelWidth] as? Int,
      let h = props[kCGImagePropertyPixelHeight] as? Int, (64...2048).contains(w),
      h > 0, h <= 2304, w % 8 == 0
    else { return nil }
    if h == w / 8 * Activity.allCases.count {
      rows = Activity.allCases.count
    } else if w == 1536 && (h == 1872 || h == 2288) {
      rows = h / 208
    } else {
      return nil
    }
    guard
      let decoded = CGImageSourceCreateImageAtIndex(
        source, 0, [kCGImageSourceShouldCache: false] as CFDictionary),
      CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete,
      [.first, .last, .premultipliedFirst, .premultipliedLast].contains(decoded.alphaInfo)
    else { return nil }
    image = decoded
  }

  package func frame(_ activity: Activity, _ index: Int) -> CGImage {
    let row: Int
    let count: Int
    if rows == 9 || rows == 11 {
      // Codex pet sheets have trailing empty cells on several rows.
      switch activity {
      case .completed: (row, count) = (4, 5)
      case .question, .permission, .auth, .blocked: (row, count) = (6, 6)
      case .failed, .disconnected: (row, count) = (5, 8)
      case .starting: (row, count) = (3, 4)
      case .idle, .unknown: (row, count) = (0, 6)
      case .thinking, .reading, .planning, .compacting: (row, count) = (8, 6)
      default: (row, count) = (7, 6)
      }
    } else {
      row = Activity.allCases.firstIndex(of: activity)!
      count = 8
    }
    if let cached = frames[row] { return cached[index % count] }
    // A decoded sheet takes megabytes, so keep it compressed and copy out one row per state.
    let w = image.width / 8
    let h = image.height / rows
    let strip = CGContext(
      data: nil, width: image.width, height: h, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    strip.draw(
      image.cropping(to: CGRect(x: 0, y: row * h, width: image.width, height: h))!,
      in: CGRect(x: 0, y: 0, width: image.width, height: h))
    let whole = strip.makeImage()!
    let cells = (0..<8).map {
      whole.cropping(to: CGRect(x: $0 * w, y: 0, width: w, height: h))!
    }
    frames[row] = cells
    return cells[index % count]
  }
}

package enum Motion {
  // Finished pets can stay for hours, so they move at the resting rate.
  package static func interval(for states: [Activity], suspended: Bool) -> TimeInterval? {
    if suspended || states.isEmpty { return nil }
    return states.contains { $0.priority > 2 } ? 0.1 : 0.8
  }
  package static func frame(_ state: Activity, seconds: Double) -> Int {
    let t = max(0, seconds)
    if state == .idle {
      let i = Int(t / 0.8) % 32
      if i > 23 { return 6 + i % 2 }
      if i == 13 { return 5 }
      if i % 9 == 6 { return 4 }
      return i % 4
    }
    return Int(t * (state.priority > 2 ? 10 : 1.25)) % 8
  }
}
