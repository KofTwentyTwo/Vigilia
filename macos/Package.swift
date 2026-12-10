// swift-tools-version: 6.0

import PackageDescription

let package = Package(
   name: "Vigilia",
   platforms: [
      .macOS(.v14)
   ],
   products: [
      .library(
         name: "VigiliaCore",
         targets: ["VigiliaCore"]
      )
   ],
   targets: [
      .target(
         name: "VigiliaCore",
         path: "Sources/Core",
         swiftSettings: [
            .swiftLanguageMode(.v6)
         ]
      ),
      .testTarget(
         name: "VigiliaCoreTests",
         dependencies: ["VigiliaCore"],
         path: "Tests/VigiliaCoreTests",
         swiftSettings: [
            .swiftLanguageMode(.v6)
         ]
      )
   ]
)
