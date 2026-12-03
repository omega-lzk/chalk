import SkipKit
import SwiftUI

// Ponti dal codice condiviso con iOS e Mac (DesignSystem, Impostazioni) a SkipKit, che esiste solo nel modulo Android.

/// Apre il file scaricato nell'app che l'utente sceglie (su iPhone lo fa QuickLook).
@MainActor func androidDocumentPreview<Content: View>(_ content: Content, _ url: Binding<URL?>) -> some View {
    content.withDocumentPreview(
        isPresented: Binding(get: { url.wrappedValue != nil }, set: { shown in if !shown { url.wrappedValue = nil } }),
        documentURL: url.wrappedValue,
        filename: url.wrappedValue?.lastPathComponent,
        type: nil)
}

/// Produttore e modello del telefono, per la diagnostica ("Google Pixel 6").
@MainActor func androidDeviceModel() -> String {
    let info = DeviceInfo.current
    return "\(info.manufacturer) \(info.modelName)"
}
