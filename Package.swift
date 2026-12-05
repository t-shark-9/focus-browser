// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "FocusPolicy",
    products: [.library(name: "FocusPolicy", targets: ["FocusPolicy"])],
    targets: [.target(name: "FocusPolicy"), .testTarget(name: "FocusPolicyTests", dependencies: ["FocusPolicy"], path: "PolicyTests")]
)
