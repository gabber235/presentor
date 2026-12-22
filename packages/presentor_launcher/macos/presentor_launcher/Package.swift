// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "presentor_launcher",
  platforms: [.macOS("12.0")],
  products: [
    .library(name: "presentor-launcher", targets: ["presentor_launcher"])
  ],
  dependencies: [
    .package(name: "FlutterFramework", path: "../FlutterFramework")
  ],
  targets: [
    .target(
      name: "presentor_launcher",
      dependencies: [
        .product(name: "FlutterFramework", package: "FlutterFramework")
      ])
  ]
)
