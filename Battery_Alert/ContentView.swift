import SwiftUI

/// Nicht genutzter Platzhalter für das ursprüngliche SwiftUI-Template.
///
/// Die produktive App wird in `App.swift` als reine Menüleisten-App gestartet.
/// Die Datei bleibt im Target, damit keine Xcode-Projektdatei geändert werden muss.
struct ContentView: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "battery.100.bolt")
                .imageScale(.large)
                .foregroundStyle(.tint)
            Text("Battery Alert läuft über die Menüleiste.")
        }
        .padding()
    }
}

#if DEBUG
#Preview {
    ContentView()
}
#endif
