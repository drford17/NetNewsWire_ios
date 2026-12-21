//
//  BriefingComponents.swift
//  NetNewsWire-iOS
//
//  Shared building blocks for the Apple News–style screens.
//

import SwiftUI
import SafariServices

enum BriefingStyle {
	static let accent = Color(red: 1.0, green: 0.216, blue: 0.373) // #FF375F
	static let card = Color(white: 0.11)                             // #1C1C1E
	static let cardRaised = Color(white: 0.17)                       // #2C2C2E
	static let secondaryText = Color(white: 0.6)
	static let cornerRadius: CGFloat = 20
}

extension BriefingTopic {

	var tint: Color {
		switch self {
		case .welt:
			.orange
		case .oesterreich:
			Color(red: 1.0, green: 0.27, blue: 0.23)
		case .wirtschaft:
			.mint
		case .ios:
			.blue
		case .android:
			.green
		case .kodi:
			.teal
		}
	}

	var symbol: String {
		switch self {
		case .welt:
			"globe.europe.africa.fill"
		case .oesterreich:
			"building.columns.fill"
		case .wirtschaft:
			"chart.line.uptrend.xyaxis"
		case .ios:
			"iphone"
		case .android:
			"smartphone"
		case .kodi:
			"tv.fill"
		}
	}

	static func tint(for topic: String?) -> Color {
		guard let topic, let match = BriefingTopic(rawValue: topic) else {
			return BriefingStyle.accent
		}
		return match.tint
	}
}

// MARK: - iOS polish

extension EnvironmentValues {
	/// Namespace for the zoom transition from a card into its article.
	@Entry var zoomNamespace: Namespace.ID? = nil
}

private struct ZoomSource: ViewModifier {
	let id: String
	@Environment(\.zoomNamespace) private var namespace

	@ViewBuilder
	func body(content: Content) -> some View {
		if let namespace {
			content.matchedTransitionSource(id: id, in: namespace)
		} else {
			content
		}
	}
}

/// Cards shrink slightly while pressed, like in Apple News.
struct PressableCardStyle: ButtonStyle {
	func makeBody(configuration: Configuration) -> some View {
		configuration.label
			.scaleEffect(configuration.isPressed ? 0.97 : 1)
			.animation(.spring(response: 0.28, dampingFraction: 0.75), value: configuration.isPressed)
	}
}

extension View {

	func zoomSource(_ id: String) -> some View {
		modifier(ZoomSource(id: id))
	}

	/// Soft fade under the toolbar while scrolling (iOS 26 and later).
	@ViewBuilder
	func softScrollEdge() -> some View {
		if #available(iOS 26.0, *) {
			self.scrollEdgeEffectStyle(.soft, for: .top)
		} else {
			self
		}
	}

	/// Liquid Glass capsule on iOS 26 and later, tinted capsule before.
	@ViewBuilder
	func glassCapsule(tint: Color) -> some View {
		if #available(iOS 26.0, *) {
			self.glassEffect(.regular.tint(tint.opacity(0.35)), in: Capsule())
		} else {
			self.background(tint.opacity(0.18), in: Capsule())
		}
	}
}

extension SidecarArticle {
	/// Sample content for skeleton cards while loading.
	static func placeholder(_ index: Int) -> SidecarArticle {
		SidecarArticle(url: "placeholder-\(index)", feed: "Quelle", title: "Eine Schlagzeile, die zwei Zeilen lang ist",
					   published: nil, image: nil, summary: ["Ein Satz Zusammenfassung, der etwa so lang ist."],
					   priority: nil, topic: nil, story: nil, titleDe: nil)
	}
}

/// Remote article picture with a tinted placeholder; fills its frame.
struct ArticleImage: View {
	let url: URL?
	let tint: Color

	var body: some View {
		Rectangle()
			.fill(tint.opacity(0.18))
			.overlay {
				if let url {
					AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.25))) { phase in
						if let image = phase.image {
							image
								.resizable()
								.scaledToFill()
						} else {
							placeholder
						}
					}
				} else {
					placeholder
				}
			}
			.clipped()
	}

	private var placeholder: some View {
		Image(systemName: "newspaper")
			.font(.title2)
			.foregroundStyle(tint.opacity(0.6))
	}
}

struct PriorityBadge: View {
	let priority: Int?

	var body: some View {
		if let priority, priority >= 80 {
			Text("Wichtig")
				.font(.caption.weight(.semibold))
				.padding(.horizontal, 9)
				.padding(.vertical, 4)
				.glassCapsule(tint: BriefingStyle.accent)
				.foregroundStyle(.white)
		}
	}
}

/// Section title in the topic colour, Apple News style.
struct SectionTitle: View {
	let title: String
	let tint: Color

	var body: some View {
		Text(title)
			.font(.title2.weight(.heavy))
			.foregroundStyle(tint)
	}
}

/// Large photo card for the top story.
struct HeroCard: View {
	let article: SidecarArticle

	var body: some View {
		VStack(alignment: .leading, spacing: 0) {
			ArticleImage(url: article.imageURL, tint: BriefingTopic.tint(for: article.topic))
				.aspectRatio(4 / 3, contentMode: .fit)
			VStack(alignment: .leading, spacing: 8) {
				HStack {
					Text(article.metaLine)
						.font(.footnote.weight(.semibold))
						.foregroundStyle(BriefingStyle.secondaryText)
						.lineLimit(1)
					Spacer(minLength: 8)
					PriorityBadge(priority: article.priority)
				}
				Text(article.displayTitle)
					.font(.title2.weight(.bold))
					.foregroundStyle(.white)
					.multilineTextAlignment(.leading)
				if let first = article.bullets.first {
					Text(first)
						.font(.subheadline)
						.foregroundStyle(Color(white: 0.78))
						.lineLimit(3)
				}
			}
			.padding(16)
		}
		.background(BriefingStyle.card)
		.clipShape(RoundedRectangle(cornerRadius: BriefingStyle.cornerRadius, style: .continuous))
	}
}

/// Square photo card used two per row.
struct TileCard: View {
	let article: SidecarArticle
	let tint: Color

	var body: some View {
		VStack(alignment: .leading, spacing: 0) {
			ArticleImage(url: article.imageURL, tint: tint)
				.aspectRatio(1, contentMode: .fit)
			VStack(alignment: .leading, spacing: 4) {
				Text(article.feed ?? "")
					.font(.caption.weight(.bold))
					.foregroundStyle(BriefingStyle.secondaryText)
					.lineLimit(1)
				Text(article.displayTitle)
					.font(.subheadline.weight(.bold))
					.foregroundStyle(.white)
					.lineLimit(4)
					.multilineTextAlignment(.leading)
			}
			.padding(12)
			.frame(maxWidth: .infinity, alignment: .leading)
		}
		.frame(maxHeight: .infinity, alignment: .top)
		.background(BriefingStyle.card)
		.clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
	}
}

/// Text row with a thumbnail on the right.
struct RowCard: View {
	let article: SidecarArticle
	let tint: Color

	var body: some View {
		HStack(alignment: .center, spacing: 12) {
			VStack(alignment: .leading, spacing: 4) {
				Text(article.metaLine)
					.font(.caption.weight(.semibold))
					.foregroundStyle(BriefingStyle.secondaryText)
					.lineLimit(1)
				Text(article.displayTitle)
					.font(.body.weight(.semibold))
					.foregroundStyle(.white)
					.lineLimit(3)
					.multilineTextAlignment(.leading)
			}
			.frame(maxWidth: .infinity, alignment: .leading)
			if article.imageURL != nil {
				ArticleImage(url: article.imageURL, tint: tint)
					.frame(width: 84, height: 84)
					.clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
			}
		}
		.padding(12)
		.contentShape(Rectangle())
	}
}

/// Two equal columns without lazy loading, so full-page screenshots contain every cell.
struct TwoColumnGrid<Item, Cell: View>: View {
	let items: [Item]
	let spacing: CGFloat
	let cell: (Item) -> Cell

	init(_ items: [Item], spacing: CGFloat = 12, @ViewBuilder cell: @escaping (Item) -> Cell) {
		self.items = items
		self.spacing = spacing
		self.cell = cell
	}

	var body: some View {
		VStack(spacing: spacing) {
			ForEach(Array(stride(from: 0, to: items.count, by: 2)), id: \.self) { index in
				HStack(alignment: .top, spacing: spacing) {
					cell(items[index])
					if index + 1 < items.count {
						cell(items[index + 1])
					} else {
						Color.clear
							.frame(maxWidth: .infinity)
					}
				}
			}
		}
	}
}

/// SFSafariViewController in Reader mode, closes itself with Done.
struct ReaderView: UIViewControllerRepresentable {
	let url: URL
	let onDone: @MainActor () -> Void

	func makeCoordinator() -> Coordinator {
		Coordinator(onDone: onDone)
	}

	func makeUIViewController(context: Context) -> SFSafariViewController {
		let configuration = SFSafariViewController.Configuration()
		configuration.entersReaderIfAvailable = true
		let controller = SFSafariViewController(url: url, configuration: configuration)
		controller.preferredControlTintColor = UIColor(BriefingStyle.accent)
		controller.dismissButtonStyle = .close
		controller.delegate = context.coordinator
		return controller
	}

	func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {
	}

	@MainActor
	final class Coordinator: NSObject, @preconcurrency SFSafariViewControllerDelegate {
		let onDone: @MainActor () -> Void

		init(onDone: @escaping @MainActor () -> Void) {
			self.onDone = onDone
		}

		func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
			onDone()
		}
	}
}
