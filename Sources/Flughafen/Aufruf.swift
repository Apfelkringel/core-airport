/// Bei Python oder Node.js sagt erst die Befehlszeile, was läuft. Dort können auch Schlüssel stehen,
/// deshalb wird daraus nur der Name eines Skripts, Moduls oder Pakets gelesen, nie ein anderes Argument.
struct Aufruf: Sendable {
    let name: String
    private let angaben: ArraySlice<Substring>
    /// Selbst gesetzte Prozesstitel dürfen alles enthalten. Sie zählen nur, wenn die Tabelle sie kennt.
    let istProzesstitel: Bool

    init?(_ befehl: String) {
        // Mehr als die ersten Worte braucht niemand, und manche Befehlszeile ist ein halbes Buch.
        let worte = befehl.split(separator: " ", maxSplits: 60)
        guard let stelle = worte.prefix(while: { !$0.hasPrefix("-") }).firstIndex(where: { Self.interpreter($0) != nil }), let art = Self.interpreter(worte[stelle]) else {
            guard let titel = worte.first?.split(separator: "/").last?.prefix(while: { $0 != ":" }) else { return nil }
            name = String(titel)
            angaben = worte.dropFirst()
            istProzesstitel = true
            return
        }
        var rest = worte[(stelle + 1)...]
        istProzesstitel = false
        while let wort = rest.popFirst() {
            if wort == "--test" || (wort == "test" && art.hatUnterbefehle) {
                name = "test"
                angaben = rest
                return
            }
            if wort == "-m", art == .python {
                guard let modul = rest.popFirst().map(Self.kern(modul:)), Self.istName(modul) else { return nil }
                name = modul
                angaben = rest
                return
            }
            if art.codeschalter.contains(wort) { return nil }
            if art.schalterMitWert.contains(wort) { _ = rest.popFirst() }
            if wort.hasPrefix("-") || (art.hatUnterbefehle && ["run", "x", "task"].contains(wort)) { continue }
            guard let skript = Self.skript(wort, rest), Self.istName(skript) else { return nil }
            name = skript
            angaben = rest
            return
        }
        return nil
    }

    private enum Art {
        case python, node, bun, deno, ruby, andere

        var hatUnterbefehle: Bool { self == .bun || self == .deno }
        var codeschalter: Set<Substring> {
            switch self {
            case .python: ["-c"]
            case .node, .bun: ["-e", "-p", "--eval", "--print"]
            case .deno, .ruby: ["-e"]
            case .andere: ["-e", "-r"]
            }
        }
        var schalterMitWert: Set<Substring> {
            switch self {
            case .python: ["-W", "-X"]
            case .node, .bun: ["-r", "--require", "--import", "--loader", "--experimental-loader", "-C", "--conditions"]
            case .deno: ["-c", "--config"]
            case .ruby: ["-r", "-I"]
            case .andere: ["-cp", "-classpath", "--class-path", "-p", "--module-path", "-I"]
            }
        }
    }

    private static func interpreter(_ wort: Substring) -> Art? {
        let datei = wort.split(separator: "/").last ?? wort, name = datei.prefix { $0.isLetter }
        guard datei.dropFirst(name.count).allSatisfy({ $0.isNumber || $0 == "." }) else { return nil }
        return switch name {
        case "python", "Python": .python
        case "node": .node
        case "bun": .bun
        case "deno": .deno
        case "ruby": .ruby
        case "php", "java": .andere
        default: nil
        }
    }

    private static let endungen = [".py", ".pyw", ".js", ".mjs", ".cjs", ".ts", ".mts", ".tsx", ".rb", ".php", ".jar"]
    private static let befehlsordner: Set<Substring> = ["bin", ".bin"]

    private static func skript(_ wort: Substring, _ rest: ArraySlice<Substring>) -> String? {
        var pfad = String(wort)
        if pfad.hasPrefix("/"), endung(pfad) == nil {
            // Der Pfad kann Leerzeichen enthalten, etwa in „Application Support“.
            var ganzer = pfad
            for stueck in rest.prefix(while: { !$0.hasPrefix("-") && !$0.hasPrefix("/") }) {
                ganzer += " " + stueck
                if endung(ganzer) != nil {
                    pfad = ganzer
                    break
                }
            }
        }
        let teile = pfad.split(separator: "/")
        guard let datei = teile.last else { return nil }
        if let ordner = teile.lastIndex(of: "node_modules") {
            let paket = teile[(ordner + 1)...].drop { $0 == ".bin" }
            if paket.contains(where: { $0.contains("mcp") }) { return "mcp" }
            return (paket.first?.hasPrefix("@") == true ? paket.dropFirst() : paket).first.map { String(kern(datei: $0)) }
        }
        if teile.contains("playwright") { return "playwright" }
        guard endung(datei) != nil || teile.dropLast().contains(where: befehlsordner.contains) else { return nil }
        let name = String(kern(datei: datei))
        return name.contains("mcp") ? "mcp" : name
    }

    private static func endung(_ datei: some StringProtocol) -> String? { endungen.first { datei.hasSuffix($0) } }
    private static func kern(datei: Substring) -> Substring { datei.dropLast(endung(datei)?.count ?? 0) }

    /// „paket.cli“ sagt nur vorn etwas, „werkzeuge.aufraeumen“ hinten.
    private static func kern(modul: Substring) -> String {
        guard aufgaben[String(modul)] == nil, let letztes = modul.split(separator: ".").last else { return String(modul) }
        return String(nichtssagend.contains(String(letztes)) ? modul.split(separator: ".")[0] : letztes)
    }

    /// Zufällige Kennungen in Dateinamen ergäben bei jedem Lauf eine neue Zeile.
    private static func istName(_ name: String) -> Bool {
        name.count <= 40 && name.count(where: \.isLetter) >= 2 && !nichtssagend.contains(name)
            && name.allSatisfy { $0.isLetter || $0.isNumber || "._-".contains($0) }
            && !name.split(whereSeparator: { "._-".contains($0) }).contains { $0.count >= 8 && $0.contains(where: \.isNumber) }
    }

    private static let nichtssagend: Set<String> = ["main", "__main__", "index", "app", "cli", "run", "start", "script", "wrapper"]

    /// Was das Programm tut, wenn der Name es verrät.
    var aufgabe: String? {
        if istProzesstitel, Self.aufgaben[name] == nil { return nil }
        if istTest { return Self.tests }
        if name == "vite" || name == "astro" || name == "next", angaben.contains("build") { return Self.webBau }
        if name == "playwright", angaben.contains("test") { return Self.tests }
        return Self.aufgaben[name]
    }

    private var istTest: Bool {
        ["test_", "test-"].contains { name.hasPrefix($0) } || ["_test", "_tests", "-test", "-tests", ".test", ".spec", ".e2e"].contains { name.hasSuffix($0) }
    }

    static let tests = "Tests"
    private static let webBau = wort(de: "Webseiten-Bau", en: "Web bundler")

    private static let aufgaben: [String: String] = {
        let nachAufgabe = [
            tests: ["test", "tests", "pytest", "unittest", "tox", "nox", "vitest", "jest", "jest-worker", "mocha", "ava", "cypress", "rspec", "phpunit"],
            webBau: ["webpack", "rollup", "esbuild", "parcel", "turbo"],
            wort(de: "Webserver", en: "Web server"): ["http.server", "uvicorn", "gunicorn", "hypercorn", "flask", "vite", "next", "next-server", "astro", "wrangler", "http-server", "serve", "webpack-dev-server"],
            wort(de: "Paketinstallation", en: "Package install"): ["pip", "uv", "poetry"],
            wort(de: "Code-Prüfung", en: "Code check"): ["mypy", "ruff", "pylint", "pyright", "eslint", "prettier", "biome", "typescript", "tsc", "typescript-language-server"],
            wort(de: "Browser-Steuerung", en: "Browser driver"): ["playwright", "playwright-core", "puppeteer", "chromedriver"],
            wort(de: "KI-Werkzeug", en: "AI tool"): ["mcp"],
            "npm": ["npm", "npx"], "pnpm": ["pnpm"], "Yarn": ["yarn"], "Jupyter": ["ipykernel_launcher", "jupyter-lab", "jupyter-notebook"],
        ]
        return nachAufgabe.reduce(into: [:]) { tabelle, eintrag in eintrag.value.forEach { tabelle[$0] = eintrag.key } }
    }()
}
