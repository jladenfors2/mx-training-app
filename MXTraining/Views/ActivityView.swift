import SwiftUI
import UIKit

/// iOS delningsmeny (Meddelanden, WhatsApp, Messenger, Mail, Spara i Filer …).
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
