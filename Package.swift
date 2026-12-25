// swift-tools-version: 6.0
import PackageDescription

#if os(Linux)
// Rattle baut für Linux noch keine Bibliothek. `Laufwege/Linux` enthält die Werte aus der bewiesenen.
let laufwege = [Target.target(name: "Laufwege", path: "Laufwege/Linux")]
let suchwege: [LinkerSetting] = []
let oberflaeche = [Target.systemLibrary(name: "Gtk", path: "Sources/Gtk", pkgConfig: "libadwaita-1", providers: [.yum(["gtk4-devel", "libadwaita-devel"])])]
let fremdes = "Mac"
#else
let ordner = Context.packageDirectory + "/Laufwege"
let laufwege = [Target.systemLibrary(name: "Laufwege", path: "Laufwege")]
let suchwege: [LinkerSetting] = [
    .unsafeFlags(["-L", ordner, "-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks", "-Xlinker", "-rpath", "-Xlinker", ordner]),
]
let oberflaeche: [Target] = []
let fremdes = "Linux"
#endif

let package = Package(
    name: "Kernflughafen",
    platforms: [.macOS(.v15)],
    targets: laufwege + oberflaeche + [
        .target(name: "Flughafen", dependencies: ["Laufwege"], linkerSettings: suchwege),
        .executableTarget(name: "Kernflughafen", dependencies: ["Flughafen"] + oberflaeche.map { .byName(name: $0.name) }, exclude: ["Bilder", "Logos", fremdes]),
        .testTarget(name: "FlughafenTests", dependencies: ["Flughafen", "Kernflughafen"], exclude: [fremdes]),
    ]
)
