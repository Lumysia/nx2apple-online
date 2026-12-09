// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "OnlineKit",
    platforms: [.macOS(.v13), .iOS(.v17)],
    products: [.library(name: "OnlineKit", targets: ["OnlineKit"])],
    dependencies: [.package(path: "../burrow/apple"), .package(path: "../nxroomserver/RoomServerKit")],
    targets: [
        .target(name: "OnlineKit", dependencies: [.product(name: "BurrowKit", package: "apple"), .product(name: "BurrowModel", package: "apple"),
                                            .product(name: "RoomServerKit", package: "RoomServerKit")],
                swiftSettings: [.enableUpcomingFeature("IsolatedDefaultValues")]),
        .testTarget(name: "OnlineKitTests", dependencies: ["OnlineKit", .product(name: "BurrowKit", package: "apple"), .product(name: "BurrowModel", package: "apple")])
    ]
)
