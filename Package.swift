// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "JDPinacola",
    platforms: [.iOS(.v17)],
    products: [.executable(name: "JDPinacola", targets: ["JDPinacola"])],
    targets: [.executableTarget(name: "JDPinacola", path: ".", exclude: ["Package.swift"])]
)
