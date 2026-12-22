// swift-tools-version: 6.0
import PackageDescription

let laufwege = Context.packageDirectory + "/Laufwege"

let package = Package(
    name: "Kernflughafen",
    platforms: [.macOS(.v15)],
    targets: [
        .systemLibrary(name: "Laufwege", path: "Laufwege"),
        .target(name: "Flughafen", dependencies: ["Laufwege"], linkerSettings: [
            .unsafeFlags(["-L", laufwege, "-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks", "-Xlinker", "-rpath", "-Xlinker", laufwege]),
        ]),
        .executableTarget(name: "Kernflughafen", dependencies: ["Flughafen"], exclude: ["Bilder", "Logos"]),
        .testTarget(name: "FlughafenTests", dependencies: ["Flughafen", "Kernflughafen"]),
    ]
)
