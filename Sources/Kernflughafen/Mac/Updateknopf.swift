import Flughafen
import SwiftUI

/// Erscheint nur, wenn es eine neuere Fassung gibt.
struct Updateknopf: View {
    @Bindable var aktualisierung: Aktualisierung

    var body: some View {
        if let neue = aktualisierung.neue {
            Button { aktualisierung.istOffen = true } label: {
                Label("Update \(neue.version.description)", systemImage: "arrow.down.circle.fill")
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Color.accentColor, in: .capsule)
                    .fixedSize()
            }
            .buttonStyle(.plain)
            .popover(isPresented: $aktualisierung.istOffen, arrowEdge: .bottom) { Neuigkeiten(neue: neue, aktualisierung: aktualisierung) }
        }
    }
}

private struct Neuigkeiten: View {
    let neue: Veroeffentlichung
    let aktualisierung: Aktualisierung

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(wort(de: "Version \(neue.version.description) ist da", en: "Version \(neue.version.description) is here")).font(.headline)
                if let hier = aktualisierung.hier { Text(wort(de: "Du hast \(hier.description).", en: "You have \(hier.description).")).foregroundStyle(.secondary) }
            }
            ForEach(neue.neuigkeiten, id: \.self) { punkt in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(verbatim: "•")
                    Text(verbatim: punkt).fixedSize(horizontal: false, vertical: true)
                }
            }
            if let fehler = aktualisierung.fehler {
                Text(fehler).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                Link(wort(de: "Von GitHub laden", en: "Download from GitHub"), destination: neue.seite)
            }
            if let fortschritt = aktualisierung.fortschritt {
                TimelineView(.periodic(from: .now, by: 0.2)) { _ in ProgressView(value: fortschritt.fractionCompleted) }
            } else {
                Button(wort(de: "Installieren und neu starten", en: "Install and Restart")) { Task { await aktualisierung.installiere() } }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 340, alignment: .leading)
    }
}
