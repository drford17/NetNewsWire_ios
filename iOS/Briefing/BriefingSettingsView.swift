//
//  BriefingSettingsView.swift
//  NetNewsWire-iOS
//

import SwiftUI
import UIKit

struct BriefingSettingsView: View {
	@Bindable var store: BriefingStore
	let onDone: () -> Void

	@Environment(\.dismiss) private var dismiss

	var body: some View {
		NavigationStack {
			Form {
				Section {
					TextField(text: $store.serverURL, prompt: Text(verbatim: "http://192.168.0.10:8099")) {
						Text("Adresse")
					}
					.keyboardType(.URL)
					.textInputAutocapitalization(.never)
					.autocorrectionDisabled()
					SecureField(text: $store.token, prompt: Text("Token")) {
						Text("Token")
					}
				} header: {
					Text("RSS-Sidecar")
				} footer: {
					Text("Liefert Bilder, KI-Zusammenfassungen, Priorität und den Volltext der Artikel. Unterwegs die NetBird-Adresse verwenden.")
				}
			}
			.navigationTitle(Text("Briefing"))
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
				ToolbarItem(placement: .topBarTrailing) {
					Button("Fertig") {
						onDone()
						dismiss()
					}
				}
			}
		}
		.preferredColorScheme(.dark)
	}
}
