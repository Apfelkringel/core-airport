import Flughafen
import SwiftUI

@main
enum Start {
    @MainActor static func main() async {
        // Prüfhilfe: eine Messung als Text ausgeben, um sie mit anderen Werkzeugen zu vergleichen.
        if CommandLine.arguments.contains("--stand") {
            let messung = Messung()
            _ = await messung.messen()
            try? await Task.sleep(for: .seconds(2))
            for posten in await messung.messen()?.posten.sorted(by: { $0.kerne > $1.kerne }) ?? [] {
                print([posten.kerne.alsKerne, posten.speicherGB.alsGB, posten.id.gruppe.titel, posten.id.programm.titel, posten.id.ort.map(Titel.von) ?? ""].joined(separator: "\t"))
            }
        } else if let stelle = CommandLine.arguments.firstIndex(of: "--film"), stelle + 1 < CommandLine.arguments.count {
            await Film().drehe(nach: URL(filePath: CommandLine.arguments[stelle + 1]))
        } else {
            KernflughafenApp.main()
        }
    }
}

struct KernflughafenApp: App {
    @NSApplicationDelegateAdaptor private var betrieb: Betrieb
    @AppStorage("inMenueleiste") private var inMenueleiste = true

    private static let herkunft = NSAttributedString(
        string: wort(de: "Gemessen: wer rechnen will, wie viele Kerne er bekommt und wie ausgelastet jeder Kern ist.\n\nNachgestellt: wer wann an welchem Schalter steht. In Wirklichkeit wechseln Prozesse viele tausend Mal pro Sekunde.",
                     en: "Measured: who wants to run, how many cores they get, and how busy each core is.\n\nRe-enacted: who stands at which desk when. Real processes switch thousands of times per second."),
        attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.labelColor])

    var body: some Scene {
        Window(wort(de: "Kernflughafen", en: "Core Airport"), id: "halle") { Fenster(leitstand: betrieb.leitstand, aktualisierung: betrieb.aktualisierung).modifier(MerktOeffner(betrieb: betrieb)) }
            .defaultSize(width: 1480, height: 890)
            // Sonst startet die App ohne Fenster, wenn es beim Beenden zu war.
            .defaultLaunchBehavior(.presented)
            .restorationBehavior(.disabled)
            .commands {
                CommandGroup(replacing: .appInfo) {
                    Button(wort(de: "Über Kernflughafen", en: "About Core Airport")) { NSApplication.shared.orderFrontStandardAboutPanel(options: [.credits: Self.herkunft]) }
                    Updatesuche(betrieb: betrieb)
                }
                CommandGroup(before: .toolbar) {
                    Toggle(wort(de: "In der Menüleiste zeigen", en: "Show in Menu Bar"), isOn: $inMenueleiste)
                    Stauschalter(leitstand: betrieb.leitstand, meldungen: betrieb.meldungen)
                }
            }
        MenuBarExtra(isInserted: $inMenueleiste) { Menueleiste(leitstand: betrieb.leitstand, meldungen: betrieb.meldungen, aktualisierung: betrieb.aktualisierung) } label: { Menueschild(leitstand: betrieb.leitstand) }
    }
}

private struct Updatesuche: View {
    let betrieb: Betrieb

    var body: some View {
        @Bindable var aktualisierung = betrieb.aktualisierung
        Button(wort(de: "Nach Updates suchen …", en: "Check for Updates…")) {
            Task { if await aktualisierung.sucheAufWunsch() { betrieb.zeigeUpdate() } }
        }
        Toggle(wort(de: "Automatisch nach Updates suchen", en: "Check for Updates Automatically"), isOn: $aktualisierung.suchtSelbst)
    }
}

/// Fenster öffnen kann nur SwiftUI selbst, und den Weg dahin gibt es nur in einer Ansicht.
private struct MerktOeffner: ViewModifier {
    let betrieb: Betrieb
    @Environment(\.openWindow) private var oeffne

    func body(content: Content) -> some View { content.onAppear { betrieb.oeffne = oeffne } }
}

@MainActor
final class Betrieb: NSObject, NSApplicationDelegate {
    let leitstand = Leitstand()
    let meldungen = Meldungen()
    let aktualisierung = Aktualisierung()
    fileprivate var oeffne: OpenWindowAction?

    func applicationDidFinishLaunching(_: Notification) {
        meldungen.richteEin()
        leitstand.beiStau = { [leitstand, meldungen] wartende, kerne in
            // Dann ist schon alles getan, was die Meldung anbietet.
            if !leitstand.appsZuerst { meldungen.meldeStau(wartende, auf: kerne, vorn: leitstand.vielrechner.first) }
        }
        leitstand.beiFertig = { [meldungen] in meldungen.melde($0) }
        leitstand.holeErlaubnis = { [meldungen] in await meldungen.holeErlaubnis() }
        meldungen.beiAntwort = { [weak self] gruppe in
            guard let self else { return }
            leitstand.zeige(gruppe)
            zeige()
        }
        meldungen.beiPlatzwunsch = { [leitstand] in leitstand.appsZuerst = true }
        meldungen.beiUpdate = { [weak self] in self?.zeigeUpdate() }
        aktualisierung.beiNeuer = { [meldungen] in meldungen.melde($0) }
        // Bei verdecktem Fenster wäre das Menü sonst so alt wie der letzte Blick darauf.
        NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [leitstand] _ in
            MainActor.assumeIsolated { leitstand.zeigeNeues() }
        }
        Task { await leitstand.betreibe() }
        Task { await aktualisierung.betreibe() }
    }

    private func zeige() {
        oeffne?(id: "halle")
        NSApplication.shared.activate()
    }

    func zeigeUpdate() {
        zeige()
        aktualisierung.istOffen = true
    }

    /// In der Menüleiste geht es weiter.
    func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool { false }

    /// Neben einem Eintrag in der Menüleiste öffnet SwiftUI ein geschlossenes Fenster beim Klick aufs Dock nicht wieder.
    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { oeffne?(id: "halle") }
        return true
    }

    func applicationShouldTerminate(_ app: NSApplication) -> NSApplication.TerminateReply {
        Task {
            await leitstand.verabschiede()
            app.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
