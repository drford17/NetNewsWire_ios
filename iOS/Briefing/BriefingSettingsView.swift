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
				ToolbarItem(placement: .confirmationAction) {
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

/// Shows "Heute" full screen above NetNewsWire's feed list.
@MainActor
enum TodayPresenter {

	private static var didPresentOnLaunch = false

	static func present(from presenter: UIViewController) {
		let root = presenter.view.window?.rootViewController ?? presenter
		guard root.presentedViewController == nil else {
			return
		}
		let controller = UIHostingController(rootView: TodayView(onClose: { [weak root] in
			root?.dismiss(animated: true)
		}))
		controller.modalPresentationStyle = .fullScreen
		controller.overrideUserInterfaceStyle = .dark
		root.present(controller, animated: true)
		FullPageScreenshot.shared.attach(to: root.view.window)
	}

	static func presentOnLaunchIfNeeded(from presenter: UIViewController) {
		guard !didPresentOnLaunch, presenter.view.window != nil else {
			return
		}
		didPresentOnLaunch = true
		present(from: presenter)
	}
}
