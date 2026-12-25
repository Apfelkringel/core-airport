/// Unter Linux führt `app` zur Startdatei einer App, `kennung` und `symbol` nennen Symbole des Systems.
public enum Logo: Hashable, Codable, Sendable {
    case app(pfad: String)
    case kennung(String)
    case zeichnung(String)
    case symbol(String)
    case kuerzel(String)
}

public struct Programm: Hashable, Codable, Sendable {
    public let name: String
    public let logos: [Logo]
    /// Bei Python, Node.js und Verwandten: was sie gerade ausführen.
    public let skript: String?

    public var istNamenlos: Bool { logos == [.kuerzel(String(name.prefix(3)))] }

    /// Apps laufen, bis jemand sie beendet. Fertig werden sie nie.
    public var istApp: Bool { if case .app = logos.first { true } else { Self.bekannteApps.contains(name) } }
    private static let bekannteApps: Set<String> = ["ChatGPT", "Docker", "Razer", "Visual Studio Code"]

    private init(name: String, logos: [Logo], skript: String? = nil) {
        self.name = name
        self.logos = logos
        self.skript = skript
    }

    #if os(Linux)
    public var istSystemdienst: Bool { logos == [.symbol(Systemdienst.symbol)] }

    /// - Parameter app: Die installierte App, zu der die Datei gehört, mit ihrer Startdatei.
    /// - Parameter istSystem: Läuft für das System, nicht für den Nutzer.
    public init(pfad: String, app: (name: String, startdatei: String)? = nil, istSystem: Bool = false) {
        let datei = pfad.split(separator: "/").last.map(String.init) ?? pfad
        if let app {
            self.init(name: app.name, logos: [.app(pfad: app.startdatei), .kuerzel(String(app.name.prefix(3)))])
        } else if let werkstatt = Self.werkstatt(pfad) {
            self.init(name: werkstatt.name, logos: [werkstatt.logo, .kuerzel(String(werkstatt.name.prefix(3)))])
        } else if pfad.isEmpty {
            // Fäden des Kerns haben weder Datei noch Befehlszeile.
            self.init(name: wort(de: "Linux-Kern", en: "Linux kernel"), logos: [.symbol(Systemdienst.symbol)])
        } else if let dienst = Systemdienst.bekannter(datei) {
            self.init(name: dienst, logos: [.symbol(Systemdienst.symbol)])
        } else if let bekannt = Self.bekannte[datei] ?? Self.bekannte[String(datei.prefix { $0.isLetter })] {
            self.init(name: bekannt.name, logos: [bekannt.logo, .kuerzel(String(bekannt.name.prefix(3)))])
        } else if Self.befehle.contains(datei) {
            self = Self.befehlszeile
        } else if istSystem {
            self.init(name: Systemdienst.name(datei), logos: [.symbol(Systemdienst.symbol)])
        } else {
            let name = datei.replacing(/-[0-9a-f]{8,}$/, with: "").replacing(/([a-z])([A-Z])/) { "\($0.1) \($0.2)" }
            self.init(name: name, logos: [.kuerzel(String(name.prefix(3)))])
        }
    }

    /// In /usr/bin liegt unter Linux alles, auch Apps und Dienste. Das hier sind die Handgriffe, die Skripte ständig aufrufen.
    private static let befehle: Set<String> = [
        "awk", "gawk", "base64", "basename", "bwrap", "bzip2", "cat", "chmod", "coreutils", "cp", "curl", "cut", "date", "dash", "dd", "df", "diff", "dirname", "du", "env", "expr", "file",
        "find", "flock", "free", "fuser", "grep", "gzip", "head", "htop", "id", "inotifywait", "journalctl", "kill", "less", "ln", "ls", "lsof", "md5sum", "mkdir", "mktemp", "more", "mv", "nice",
        "nohup", "nproc", "od", "pgrep", "pidof", "pkill", "ps", "readlink", "realpath", "rm", "rsync", "script", "sed", "seq", "setsid", "sha256sum", "sleep", "sort", "ss", "stat", "stdbuf", "strace",
        "strings", "sudo", "sync", "systemctl", "tail", "tar", "tee", "test", "time", "top", "touch", "tr", "tree", "truncate", "uname", "uniq", "unzip", "wait", "watch", "wc", "wget", "which", "xargs",
        "xxd", "xz", "yes", "zip", "zstd",
    ]
    #else
    public init(pfad: String) {
        let teile = pfad.split(separator: "/", omittingEmptySubsequences: false)
        let app = teile.firstIndex { $0.hasSuffix(".app") }
        let datei = app.map { String(teile[$0].dropLast(4)) } ?? teile.last.map(String.init) ?? pfad
        let istSystem = Self.systemOrte.contains { pfad.hasPrefix($0) } || datei.hasPrefix("com.apple.")

        if let werkstatt = Self.werkstatt(pfad) {
            self.init(name: werkstatt.name, logos: [werkstatt.logo, .kuerzel(String(werkstatt.name.prefix(3)))])
            return
        }

        let hersteller = datei.firstMatch(of: /^(?:[A-Z0-9]{10}\.)?(?:com|io|org|net|de)\.([^.]+)\./).map { String($0.1) }
        if let bekannt = Self.bekannte[hersteller ?? String(datei.prefix { $0.isLetter })] {
            self.init(name: bekannt.name, logos: [bekannt.logo, .kuerzel(String(bekannt.name.prefix(3)))])
        } else if let app, !istSystem {
            let name = datei.replacing(/\ \(.+\)$/, with: "")
            self.init(name: name, logos: [.app(pfad: teile[...app].joined(separator: "/")), .kuerzel(String(name.prefix(3)))])
        } else if let app, Self.appsVonApple.contains(datei) {
            self.init(name: datei, logos: [.app(pfad: teile[...app].joined(separator: "/")), .symbol(Systemdienst.symbol)])
        } else if Self.befehlsorte.contains(where: { pfad.hasPrefix($0) }) {
            self = Self.befehlszeile
        } else if istSystem {
            self.init(name: Systemdienst.name(datei), logos: [.symbol(Systemdienst.symbol)])
        } else {
            let name = (hersteller ?? datei).replacing(/-[0-9a-f]{8,}$/, with: "").replacing(/([a-z])([A-Z])/) { "\($0.1) \($0.2)" }
            self.init(name: name, logos: [.kuerzel(String(name.prefix(3)))])
        }
    }
    #endif

    /// Bei Browsern: derselbe Browser, aber ein Programm bedient ihn, meist unsichtbar für einen Test.
    public var ferngesteuert: Programm? {
        ["Google Chrome", "Google Chrome for Testing", "Chromium", "Microsoft Edge", "Brave Browser", "Firefox"].contains(name)
            ? Programm(name: Self.testbrowser, logos: logos) : nil
    }
    var istFerngesteuert: Bool { name == Self.testbrowser }
    private static let testbrowser = wort(de: "Testbrowser", en: "Test browser")

    public init(pfad: String, befehl: String) {
        let programm = Programm(pfad: pfad)
        self = programm.istInterpreter ? programm.ausfuehrend(befehl) ?? programm : programm
    }

    var istInterpreter: Bool { skript == nil && ["Python", "Node.js", "Bun", "Deno", "Ruby", "PHP", "Java"].contains(name) }

    /// Bei Interpretern: dasselbe Logo, aber der Name sagt, was darin läuft. `nil`, wenn die Befehlszeile nichts hergibt.
    func ausfuehrend(_ befehl: String) -> Programm? {
        guard let aufruf = Aufruf(befehl) else { return nil }
        if let aufgabe = aufruf.aufgabe { return Programm(name: aufgabe, logos: logos) }
        if aufruf.istProzesstitel { return nil }
        // Der Runner von GitHub und manche Agenten sind selbst Skripte.
        let alias = ["RunnerService": "Runner", "claude-code": "claude"][aufruf.name] ?? aufruf.name
        if let bekannt = Self.bekannte[alias] { return Programm(name: bekannt.name, logos: [bekannt.logo, .kuerzel(String(bekannt.name.prefix(3)))]) }
        return Programm(name: name, logos: logos, skript: aufruf.name)
    }

    /// Compiler legen Teile und fertige Tests unter Namen wie „compile“ ab. Woher sie kommen, sagt nur der Ordner.
    private static func werkstatt(_ pfad: String) -> (name: String, logo: Logo)? {
        if pfad.contains("/pkg/tool/") { return go }
        if pfad.contains("/go-build") { return (wort(de: "Go-Tests", en: "Go tests"), go.logo) }
        if pfad.contains("/target/"), pfad.contains("/deps/") { return (wort(de: "Rust-Tests", en: "Rust tests"), rust.logo) }
        if ["_test", "_tests", "-test", "-tests"].contains(where: pfad.hasSuffix) { return (Aufruf.tests, jeSystem(mac: .symbol("checkmark.seal.fill"), linux: .symbol("object-select"))) }
        return nil
    }

    private static let go = (name: "Go", logo: Logo.kuerzel("Go"))
    private static let rust = (name: "Rust", logo: Logo.kuerzel("Rs"))
    public static let befehlszeile = Programm(name: befehl.name, logos: [befehl.logo, .kuerzel(String(befehl.name.prefix(3)))])
    #if !os(Linux)
    private static let systemOrte = ["/System/", "/usr/bin/", "/usr/sbin/", "/usr/libexec/", "/bin/", "/sbin/", "/Library/Apple/"]
    private static let befehlsorte = ["/usr/bin/", "/bin/"]
    private static let appsVonApple: Set<String> = ["Finder", "Dock", "Spotlight", "Siri", "Safari", "Mail", "Terminal"]
    #endif
    private static let befehl = (name: wort(de: "Terminal-Befehle", en: "Terminal commands"), logo: jeSystem(mac: .kennung("com.apple.Terminal"), linux: .symbol("utilities-terminal")))

    private static func jeSystem(mac: Logo, linux: Logo) -> Logo {
        #if os(Linux)
        linux
        #else
        mac
        #endif
    }

    /// Groß und klein zählt: „claude“ ist der Agent, „Claude“ die App.
    private static let bekannte: [String: (name: String, logo: Logo)] = {
        let python = ("Python", Logo.zeichnung("python"))
        let cCompiler = (wort(de: "C-Compiler", en: "C compiler"), jeSystem(mac: .symbol("hammer.fill"), linux: .symbol("applications-engineering")))
        let webBau = (wort(de: "Webseiten-Bau", en: "Web bundler"), jeSystem(mac: .symbol("shippingbox.fill"), linux: .symbol("package-x-generic")))
        let linux = (wort(de: "Linux-Maschine", en: "Linux machine"), Logo.kuerzel("LX"))
        let razer = ("Razer", Logo.kuerzel("Raz"))
        let fernzugriff = (wort(de: "Fernzugriff", en: "Remote access"), jeSystem(mac: .symbol("network"), linux: .symbol("network-server")))
        let chrome = ("Google Chrome", jeSystem(mac: .kennung("com.google.Chrome"), linux: .kennung("google-chrome")))
        let cloudflare = jeSystem(mac: .kennung("com.cloudflare.1dot1dot1dot1.macos"), linux: .kuerzel("Clo"))
        let swift = ("Swift", jeSystem(mac: .symbol("swift"), linux: .kuerzel("Sw")))
        let gpg = (wort(de: "Verschlüsselung", en: "Encryption"), jeSystem(mac: .symbol("lock.fill"), linux: .symbol("system-lock-screen")))
        let node = ("Node.js", Logo.zeichnung("node"))
        let postgres = ("Postgres", Logo.kuerzel("PG"))
        let docker = ("Docker", jeSystem(mac: .kennung("com.docker.docker"), linux: .kennung("docker-desktop")))
        let sicherung = (wort(de: "Datensicherung", en: "Backup"), jeSystem(mac: .symbol("externaldrive.fill.badge.timemachine"), linux: .symbol("drive-harddisk")))
        return [
            "bash": befehl, "sh": befehl, "zsh": befehl, "fish": befehl, "rg": befehl, "ugrep": befehl, "fd": befehl, "jq": befehl, "tmux": befehl,
            "gsed": befehl, "ggrep": befehl, "timeout": befehl, "gtimeout": befehl,
            "Python": python, "python": python,
            "uv": python, "ruff": python, "pytest": python, "mypy": python,
            "clang": cCompiler, "ld": cCompiler, "cc": cCompiler, "gcc": cCompiler,
            "esbuild": webBau, "vite": webBau, "rollup": webBau, "tsgo": webBau,
            "limactl": linux, "qemu": linux, "colima": linux,
            "gpg": gpg, "keyboxd": gpg, "scdaemon": gpg,
            "npm": node, "pnpm": node, "bun": ("Bun", .kuerzel("Bun")), "deno": ("Deno", .kuerzel("De")),
            "cargo": rust, "rustc": rust,
            "go": go, "gofmt": go, "gopls": go,
            "ruby": ("Ruby", .kuerzel("Rb")), "java": ("Java", .kuerzel("Ja")), "php": ("PHP", .kuerzel("PHP")),
            "docker": docker, "Docker": docker,
            "workerd": ("Cloudflare Workers", cloudflare),
            "restic": sicherung, "borg": sicherung,
            "rclone": (wort(de: "Cloud-Abgleich", en: "Cloud sync"), jeSystem(mac: .symbol("arrow.triangle.2.circlepath"), linux: .symbol("network-workgroup"))),
            "kilo": ("Kilo Code", .kuerzel("Ki")),
            "ffmpeg": (wort(de: "Videowandler", en: "Video converter"), jeSystem(mac: .symbol("film"), linux: .symbol("video-x-generic"))),
            "ssh": fernzugriff, "sshd": fernzugriff,
            "adb": (wort(de: "Android-Verbindung", en: "Android link"), jeSystem(mac: .symbol("cable.connector"), linux: .symbol("phone"))),
            "agy": ("Antigravity", jeSystem(mac: .kennung("com.google.antigravity"), linux: .kennung("antigravity"))),
            "cliproxyapi": (wort(de: "KI-Vermittler", en: "AI gateway"), jeSystem(mac: .symbol("arrow.left.arrow.right"), linux: .symbol("network-transmit-receive"))),
            "razer": razer, "Razer": razer, "RazerGameManagerService": razer,
            "ChatGPT": ("ChatGPT", jeSystem(mac: .kennung("com.openai.chat"), linux: .kennung("chatgpt"))),
            "AdGuardHome": ("AdGuard", .kuerzel("AdG")),
            "Code": ("Visual Studio Code", jeSystem(mac: .kennung("com.microsoft.VSCode"), linux: .kennung("vscode"))),
            "postgres": postgres, "psql": postgres,
            "claude": ("Claude Code", jeSystem(mac: .kennung("com.anthropic.claudefordesktop"), linux: .kennung("claude-desktop"))),
            "codex": ("Codex", jeSystem(mac: .kennung("com.openai.codex"), linux: .kennung("codex"))),
            "cloudflared": (wort(de: "Cloudflare-Tunnel", en: "Cloudflare Tunnel"), cloudflare),
            "chrome": chrome, "headless": chrome,
            "swift": swift, "swiftpm": swift,
            "pwsh": ("PowerShell", .kuerzel("PS")),
            "node": node,
            "git": ("Git", .zeichnung("git")),
            "gh": ("GitHub", .zeichnung("github")),
            "Runner": (wort(de: "GitHub-Runner", en: "GitHub Runner"), .zeichnung("github")),
        ]
    }()
}
