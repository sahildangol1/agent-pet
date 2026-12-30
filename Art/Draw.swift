// Original pixel animation source. Run from the repository root with swift Art/Draw.swift.
import Foundation

let ink = 0x241936
let plum = 0x503046
let gold = 0xffbe49
let light = 0xffef98
let white = 0xfffcf0
let cream = 0xffe5b9
let peach = 0xff9479
let coral = 0xe64a67
let blue = 0x464679
let lilac = 0x9779e8
let sky = 0x83dcff
let mint = 0x55f2cc
let pine = 0x19707a
let wave = [0, 1, 2, 1, 0, -1, -2, -1]
var ox = 0
var oy = 0
var pixels = [UInt32](repeating: 0, count: 4096)
func box(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: Int) {
  for j in y + oy..<y + oy + h where (0..<64).contains(j) {
    for i in x + ox..<x + ox + w where (0..<64).contains(i) {
      pixels[j * 64 + i] = (UInt32(color) << 8 | 255).bigEndian
    }
  }
}
func oval(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: Int) {
  for dy in -h...h {
    let dx = Int((Double(w) + 0.4) * sqrt(1 - pow(Double(dy) / (Double(h) + 0.35), 2)))
    box(x - dx, y + dy, dx * 2 + 1, 1, color)
  }
}
func bean(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: Int) {
  oval(x, y, w + 1, h + 1, ink)
  oval(x, y, w, h, color)
}
func spark(_ x: Int, _ y: Int, _ color: Int, _ size: Int = 3) {
  box(x - size + 1, y, size * 2 - 1, 1, color)
  box(x, y - size, 1, 2 * size + 1, color)
  if size >= 3 {
    box(x - 1, y - 1, 3, 3, color)
    box(x, y, 1, 1, white)
  }
}
func mark(_ x: Int, _ y: Int, _ glyph: [String], _ color: Int) {
  for border in [1, 0] {
    for (j, row) in glyph.enumerated() {
      for (i, c) in row.enumerated() where c == "#" {
        box(
          x + i * 2 - border, y + j * 2 - border, 2 + border * 2, 2 + border * 2,
          border == 1 ? ink : color)
      }
    }
  }
}
enum Pet: String, CaseIterable {
  case maple = "Maple"
  case orbit = "Orbit"
  case sprig = "Sprig"
  case onyx = "Onyx"
}
func frame(_ pet: Pet, _ row: Int, _ f: Int) -> [UInt32] {
  let rabbit = pet == .orbit
  let newt = pet == .sprig
  let cat = pet == .onyx
  pixels = .init(repeating: 0, count: 4096)
  ox = 0
  oy = 0
  let (fur, shade, glow, dark, bib) =
    switch pet {
    case .maple: (0xf47a35, 0xa63837, 0xffae48, plum, 0x1ab89f)
    case .orbit: (0xc3e3ff, 0x808fe0, 0xf1feff, blue, lilac)
    case .sprig: (0x78e6c4, 0x2aa6a3, 0xb6ffe2, pine, coral)
    case .onyx: (0x77738f, 0x4d4966, 0xa5a1bb, 0x3a3552, sky)
    }
  let muzzle = rabbit || cat ? white : cream
  let v = wave[f]
  let hop = [0, 1, 4, 7, 8, 5, 2, 0][f]
  let yay = row == 13
  let sad = row == 14 || row == 15
  let sleep = row == 0 && f >= 6
  let stretch = row == 0 && f == 5
  let ask = [10, 11, 12, 17].contains(row)
  let typing = [4, 6, 7, 8].contains(row)
  let lift = yay ? hop : (row == 11 || row == 1 ? hop / 2 : 0)
  oval(32, 59, 18 - lift / 2, 2, 0x211633)
  oy = -lift
  // Tail, feet and scalloped belly
  if newt {
    bean(14, 49 + v, 10, 5, shade)
    oval(12, 47 + v, 7, 2, fur)
  } else if rabbit {
    bean(16, 49 + v, 6, 6, shade)
    oval(15, 47 + v, 5, 4, glow)
  } else if cat {
    for edge in [true, false] {
      for i in 0...16 {
        let x = 20 - i * 3 / 4 + (i > 11 ? (i - 11) * 2 : 0) + v * i / 16
        let r = edge ? 3 : 2
        oval(x, 54 - i * 7 / 4, r, r, edge ? ink : i > 12 ? white : fur)
      }
    }
  } else {
    for edge in [true, false] {
      for i in 0...14 {
        let t = Double(i) / 14
        let x = Int(23 - 15 * sin(t * 2.25))
        let y = Int(51 - 21 * t * t) + v
        let r = 5 + i / 8 - (i > 12 ? i - 12 : 0)
        oval(
          x, y, r + (edge ? 1 : 0), r + (edge ? 1 : 0),
          edge ? ink : [shade, fur, plum, fur, plum, cream][i / 3])
      }
    }
    box(11, 28 + v, 3, 1, white)
  }
  bean(32, 46, 12, 11, dark)
  oval(32, 44, 10, 10, fur)
  oval(33, 47, 7, 8, muzzle)
  for side in [-1, 1] {
    bean(32 + side * 9, 55, 5, 3, dark)
    box(30 + side * 9, 54, 4, 2, shade)
  }
  let nod = sleep ? 6 : sad ? 3 : stretch ? -3 : typing ? (f % 2) : (v > 0 ? -1 : 0)
  oy += nod
  ox = ask ? v : (row == 5 ? v / 2 : 0)
  // Scarf knot and windblown tips
  bean(21, 44, 4, 3, bib)
  for i in 0...8 {
    box(18 - i, 44 + i / 2 + v, 2, 6, ink)
    box(19 - i, 45 + i / 2 + v, 1, 4, i == 6 ? gold : bib)
  }
  bean(32, 41, 13, 4, rabbit ? blue : pine)
  oval(32, 40, 13, 3, bib)
  bean(36, 44, 2, 2, gold)
  box(35, 43, 2, 1, white)
  // Ears
  for side in [-1, 1] {
    if newt {
      for ray in -1...1 {
        let x = 32 + side * (24 - 3 * abs(ray))
        let y = 27 + ray * 8 + v * side
        bean(x, y, 4, 3, coral)
        oval(x - side, y - 1, 3, 1, peach)
        box(x - 1, y - 2, 2, 1, cream)
      }
    } else if rabbit {
      for edge in [true, false] {
        for i in 0...16 {
          let x = 32 + side * (9 + i / 3 + (i * v * side) / 14)
          let fold = max(0, -oy - 1) * i / 16
          let y = 22 - i + fold + (side == 1 ? 3 : 0) + (sad || sleep ? i / 2 : 0)
          let w = 4 - (i > 14 ? i - 14 : 0)
          oval(x, y, w + (edge ? 1 : 0), edge ? 4 : 3, edge ? ink : i > 12 ? blue : fur)
          if !edge && i < 12 { box(x - 1, y, 3, 2, lilac) }
        }
      }
    } else {
      for i in 0...13 {
        let x = 32 + side * (16 - i / 3)
        let w = 1 + i * 2 / 3
        let y = 10 + i + side * v / 2
        box(x - w - 1, y - 1, w * 2 + 3, 3, ink)
        box(x - w, y, w * 2 + 1, 1, i < 5 ? dark : fur)
        if i >= 5 { box(x - w + 3, y, 2 * w - 4, 1, peach) }
      }
    }
  }
  // Cheeks and head
  bean(32, 28, 18, 14, shade)
  oval(32, 26, 17, 12, fur)
  oval(30, 20, 12, 5, glow)
  oval(32, 23, 15, 5, fur)
  for side in [-1, 1] {
    let x = 32 + side * 13
    bean(x, 33, 6, 5, shade)
    oval(x - side, 31, 7, 6, fur)
    oval(x, 34, 6, 4, muzzle)
    box(x + side * 5 - 1, 31, 3, 2, fur)
    if pet == .maple {
      oval(32 + side * 9, 30, 6, 6, plum)
      oval(32 + side * 8, 23, 4, 2, cream)
      box(31 + side * 16, 27, 3, 2, shade)
    }
  }
  oval(32, 36, 12, 5, muzzle)
  oval(32, 33, 6, 4, muzzle)
  if newt {
    let fold = max(0, -oy - 3)
    oy += fold
    box(31, 9, 3, 6, pine)
    bean(27 + v, 10, 4, 2, 0x70c64f)
    bean(36 + v, 8, 5, 3, 0xa0ed64)
    box(35 + v, 6, 3, 1, white)
    oy -= fold
    for x in [23, 28, 36, 41] { oval(x, 20 + abs(32 - x) / 5, 1, 1, shade) }
  } else if rabbit {
    for side in [-1, 1] {
      bean(32 + side * 18, 29, 3, 6, blue)
      oval(32 + side * 19, 28, 2, 4, lilac)
      box(31 + side * 19, 26, 2, 4, mint)
    }
    spark(42, 20, blue, 4)
    spark(42, 20, mint, 3)
    oval(25, 19, 3, 1, white)
  } else if cat {
    // White blaze and whiskers
    for i in 0...7 { box(32 - i / 3, 16 + i, 1 + i / 3 * 2, 1, white) }
    for side in [-1, 1] {
      for y in [33, 36] { box(32 + side * 18 - 2, y, 5, 1, ink) }
    }
  } else {
    box(29, 15, 3, 5, shade)
    box(34, 15, 2, 4, shade)
    box(21, 18, 3, 1, cream)
  }
  for side in [-1, 1] {
    let x = 32 + side * 8
    box(x + side * 4 - 2, 34, 5, 2, peach)
    if sleep || (f == 4 && row == 0) || (f == 7 && !ask && !yay) || stretch {
      box(x - 3, 31, 7, 2, ink)
      box(x - 3, 30, 1, 1, ink)
      box(x + 3, 30, 1, 1, ink)
    } else if yay {
      box(x - 3, 29, 2, 3, ink)
      box(x - 1, 28, 3, 2, ink)
      box(x + 2, 29, 2, 3, ink)
    } else {
      let dx = row == 5 || row == 2 ? v / 2 : 0
      let y = typing || row == 5 || sad ? 31 : 29
      oval(x + dx, y, 3, ask ? 5 : 4, ink)
      box(x - 1 + dx, y + 1, 3, 2, rabbit ? 0x3488ba : cat ? 0xd99a1c : 0xb65738)
      box(x - 2 + dx, y - 2, 2, 2, white)
      box(x + 1 + dx, y, 1, 1, white)
      if ask || sad {
        box(x - 2, 22, 4, 1, ink)
        box(x - side * 2, 21, 2, 1, ink)
      }
      if row == 14 { oval(x + side * 2, 35 + f % 4, 1, 2, sky) }
    }
  }
  box(30, 32, 4, 2, ink)
  box(31, 34, 2, 1, ink)
  if yay || ask {
    oval(32, 37, 2, 2, ink)
    box(31, 38, 3, 1, coral)
  } else if sad {
    box(30, 36, 5, 1, ink)
    box(29, 37, 1, 1, ink)
    box(35, 37, 1, 1, ink)
  } else {
    for i in [-2, 1] { box(32 + i, 36, 2, 1, plum) }
  }
  ox = 0
  oy = -lift
  for side in [-1, 1] {
    let high = yay || stretch || (ask && side == 1)
    let x = 32 + side * (high ? 17 : 10)
    let y = high ? 40 - v : typing ? 47 + side * (f % 2 == 0 ? 2 : -2) : 47
    bean(x, y, 4, 4, dark)
    oval(x, y - 1, 3, 2, fur)
    if high {
      oval(x, y, 2, 2, peach)
      box(x - 2, y - 3, 1, 1, cream)
    }
  }
  if typing {
    box(18, 47, 29, 12, ink)
    box(19, 48, 27, 9, blue)
    box(20, 48, 25, 1, lilac)
    box(16, 57, 33, 3, ink)
    box(17, 58, 31, 1, sky)
    box(22, 51, 6 + f, 1, mint)
    box(22, 53, 4 + f / 2, 1, sky)
    box(22, 55, 7, 1, white)
    if f % 4 < 3 { box(31, 54, 2, 2, gold) }
    spark(41, 53, [mint, gold, coral, sky, lilac][row - 4])
  }
  if row == 5 || row == 3 {
    for s in [-1, 1] {
      for i in 0...12 {
        let y = 46 - i / 4 + (s == 1 ? v / 2 : 0)
        box(32 + s * i, y, 1, 13, ink)
        if i > 0 && i < 12 {
          box(32 + s * i, y + 1, 1, 11, row == 5 ? cream : sky)
          if (2...9).contains(i) { for j in [3, 6, 9] { box(32 + s * i, y + j, 1, 1, shade) } }
        }
      }
    }
    box(36, 46, 2, 6, coral)
  }
  oy = 0
  let y = 11 + v
  switch row {
  case 0: if sleep { mark(51, y, ["####", "  #", " #", "####"], sky) }
  case 1, 13:
    spark(6, 14 + v, gold)
    spark(56, 20 - v, mint, 4)
    spark(45, 5 + v, coral, 2)
    if yay {
      for i in 0...5 { box(3 + i * 11, (7 * i + 3 * f) % 25, 2, 3, [gold, mint, coral][i % 3]) }
    }
  case 2: for i in 0..<3 { bean(44 + 6 * i, 8 - (i == f % 3 ? 3 : 0), 1, 1, white) }
  case 3: mark(49, y, [" #", "  #", " #", "###"], gold)
  case 4:
    spark(55, y + 4, mint)
    spark(10, y, gold, 2)
  case 6: mark(48, y, ["   ##", "  ##", " ##", "##", "#"], gold)
  case 7: mark(49, y, ["#", " #", "  #", " #", "  ###"], mint)
  case 8: mark(51, y, [" ##", " ##", " ##", "#  #", "####"], sky)
  case 9:
    mark(3, y, ["#  #", " ##", " ##", "#  #"], lilac)
    mark(51, y, ["# ##", " ##", "#  #"], mint)
  case 10: mark(50, y, ["###", "  #", " ##", "", " #"], gold)
  case 11, 17: mark(53, y, ["##", "##", "##", "", "##"], row == 11 ? coral : gold)
  case 12: mark(50, y, [" ##", "#  #", "####", "# ##", "####"], gold)
  case 14: mark(51, y, ["#  #", " ##", " ##", "#  #"], coral)
  case 15: mark(50, y, ["#  #", " ##", " ##", "#  #"], blue)
  case 16: spark(54, y + 4, lilac, 2)
  default: break
  }
  return pixels
}

// ImageIO cannot write a palette with transparency, which is a quarter of the size for this art.
func write(_ bitmap: [UInt32], _ width: Int, _ path: String) {
  func bytes(_ value: UInt32) -> Data { withUnsafeBytes(of: value.bigEndian) { Data($0) } }
  func crc(_ data: Data) -> UInt32 {
    ~data.reduce(~0) { sum, byte in
      (0..<8).reduce(sum ^ UInt32(byte)) { c, _ in c & 1 == 1 ? c >> 1 ^ 0xEDB8_8320 : c >> 1 }
    }
  }
  var palette = [UInt32: UInt8]()
  var colors = Data()
  var alphas = Data()
  var raw = Data()
  for (i, pixel) in bitmap.enumerated() {
    if i % width == 0 { raw.append(0) }
    if palette[pixel] == nil {
      precondition(palette.count < 256)
      palette[pixel] = UInt8(palette.count)
      withUnsafeBytes(of: pixel) {
        colors.append(contentsOf: $0.prefix(3))
        alphas.append($0[3])
      }
    }
    raw.append(palette[pixel]!)
  }
  let sum = raw.reduce((UInt32(1), UInt32(0))) { s, byte in
    let a = (s.0 + UInt32(byte)) % 65521
    return (a, (s.1 + a) % 65521)
  }
  let packed = try! (raw as NSData).compressed(using: .zlib) as Data
  var png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
  for (name, body) in [
    ("IHDR", bytes(UInt32(width)) + bytes(UInt32(bitmap.count / width)) + Data([8, 3, 0, 0, 0])),
    ("sRGB", Data([0])), ("PLTE", colors), ("tRNS", alphas),
    ("IDAT", Data([0x78, 0x9C]) + packed + bytes(sum.1 << 16 | sum.0)), ("IEND", Data()),
  ] {
    let chunk = Data(name.utf8) + body
    png += bytes(UInt32(body.count)) + chunk + bytes(crc(chunk))
  }
  try! png.write(to: URL(fileURLWithPath: path))
}
for pet in Pet.allCases {
  var sheet = [UInt32]()
  for row in 0..<18 {
    let frames = (0..<8).map { frame(pet, row, $0) }
    for i in 0..<64 { for sprite in frames { sheet += sprite[i * 64..<(i + 1) * 64] } }
  }
  write(sheet, 512, "Art/" + pet.rawValue + ".png")
}
var preview = [UInt32]()
for pet in Pet.allCases {
  let frames = [0, 4, 5, 10, 13, 14].map { frame(pet, $0, 2) }
  for i in 0..<64 {
    var line = [UInt32]()
    for sprite in frames {
      for p in sprite[i * 64..<(i + 1) * 64] { line += Array(repeating: p, count: 3) }
    }
    for _ in 0..<3 { preview += line }
  }
}
write(preview, 1152, "docs/poses.png")
let face = frame(.maple, 4, 1)
var icon = [UInt32]()
for j in 0..<1024 {
  for i in 0..<1024 {
    let x = i / 16
    let y = j / 16
    let p = face[y * 64 + x]
    let r = max(0, abs(x - 32) - 18)
    let s = max(0, abs(y - 32) - 18)
    let bg = r * r + s * s > 169 ? 0 : UInt32(y < 30 ? 0x2530_55ff : 0x3224_51ff).bigEndian
    icon.append(p == 0 ? bg : p)
  }
}
write(icon, 1024, "Art/Icon.png")
