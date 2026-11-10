// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Identity",
    platforms: [
        .iOS(.v16)
    ],
    products: [
        .library(name: "identity", targets: ["identity"])
    ],
    dependencies: [
        .package(url: "https://github.com/iproov/ios", from: "13.1.0"),
        .package(url: "https://github.com/airsidemobile/JOSESwift.git", from: "3.0.0"),
    ],
    targets: [
        .binaryTarget(
            name: "iProovIdentityBinary",
            url: "https://github.com/iProov/identity/releases/download/0.6.1/iProovIdentity.xcframework.zip",
            checksum: "f76fa327b8916ae127736b23325d9cf46f122e1764241bc848c3014579798b80"
        ),
        .target(
            name: "identity",
            dependencies: [
                "iProovIdentityBinary",
                .product(name: "iProov", package: "ios"),
                .product(name: "JOSESwift", package: "JOSESwift"),
            ],
            path: "Sources/identity"
        ),
    ]
)
