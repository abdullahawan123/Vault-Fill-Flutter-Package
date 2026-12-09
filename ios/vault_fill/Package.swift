// swift-tools-version: 5.9

import PackageDescription

let package = Package(
  name: "vault_fill",
  platforms: [
    .iOS("13.0")
  ],
  products: [
    .library(name: "vault-fill", targets: ["vault_fill"])
  ],
  dependencies: [
    .package(name: "FlutterFramework", path: "../FlutterFramework")
  ],
  targets: [
    .target(
      name: "vault_fill",
      dependencies: [
        .product(name: "FlutterFramework", package: "FlutterFramework")
      ],
      resources: [
        .process("PrivacyInfo.xcprivacy")
      ]
    )
  ]
)
