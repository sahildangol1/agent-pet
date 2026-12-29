// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "AgentPet", platforms: [.macOS(.v15)],
  targets: [
    .target(name: "PetCore"),
    .executableTarget(name: "AgentPet", dependencies: ["PetCore"]),
    .testTarget(
      name: "PetCoreTests", dependencies: ["PetCore", "AgentPet"], resources: [.copy("Fixtures")]),
  ])
