// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "NextendoKit",
    platforms: [.macOS(.v13), .iOS(.v17)],
    products: [.library(name: "NextendoKit", targets: ["NextendoKit"])],
    dependencies: [.package(path: "../burrow/apple"), .package(path: "../roomserver/RoomServerKit")],
    targets: [
        .target(name: "NextendoKit", dependencies: [.product(name: "BurrowKit", package: "apple"), .product(name: "RoomServerKit", package: "RoomServerKit")]),
        .testTarget(name: "NextendoKitTests", dependencies: ["NextendoKit"])
    ]
)
