//
//  BriefingComponents.swift
//  NetNewsWire-iOS
//
//  Shared building blocks for the Apple News–style screens.
//

import SwiftUI
import SafariServices

enum BriefingStyle {
	/// White, like the labels in Apple's own dark apps. Colour is kept for meaning only (prices, weather).
	static let accent = Color.white
	static let card = Color(white: 0.11)                             // #1C1C1E
	static let cardRaised = Color(white: 0.17)                       // #2C2C2E
	static let secondaryText = Color(white: 0.6)
	static let bodyText = Color(white: 0.85)
	static let separator = Color(white: 0.22)
	static let cornerRadius: CGFloat = 26
	static let thumbnailRadius: CGFloat = 14
}

/// The only text styles used on the briefing screens: SF Pro in Apple's own sizes, bold or semibold for titles.
enum BriefingFont {
	static let screenTitle = Font.largeTitle.bold()
	static let articleTitle = Font.title.bold()
	/// Grey explanation below a page's large headline.
	static let lead = Font.title3
	static let sectionTitle = Font.title2.bold()
	static let cardTitle = Font.title3.weight(.semibold)
	static let headline = Font.headline
	static let tileTitle = Font.subheadline.weight(.semibold)
	static let body = Font.body
	static let detail = Font.subheadline
	static let meta = Font.footnote
	static let metaStrong = Font.footnote.weight(.semibold)
}

extension BriefingTopic {

	var symbol: String { look?.symbol ?? "folder" }
	/// Colours the symbol in the topic row and the glow behind the page.
	var color: Color { look?.color ?? Color(white: 0.7) }

	/// Picked by words in the folder name, so new folders get a fitting look too.
	private var look: Look? {
		let nameWords = rawValue.lowercased().split { !$0.isLetter }.map(String.init)
		// Short words must match exactly: "ki" is AI, but "Kino" is not.
		return Self.looks.first { look in
			look.words.contains { word in
				nameWords.contains { $0 == word || (word.count > 3 && $0.hasPrefix(word)) }
			}
		}
	}

	private struct Look {
		let words: [String]
		let symbol: String
		let color: Color
	}

	private static let looks: [Look] = [
		Look(words: ["österreich", "wien"], symbol: "building.columns.fill", color: Color(red: 1.00, green: 0.54, blue: 0.60)),
		Look(words: ["welt", "world", "international"], symbol: "globe.europe.africa.fill", color: Color(red: 0.49, green: 0.75, blue: 1.00)),
		Look(words: ["wirtschaft", "börse", "finanz"], symbol: "chart.line.uptrend.xyaxis", color: Color(red: 0.37, green: 0.86, blue: 0.54)),
		Look(words: ["stimmen", "x", "twitter", "bluesky", "social"], symbol: "quote.bubble.fill", color: Color(red: 0.36, green: 0.78, blue: 0.97)),
		Look(words: ["ios", "apple", "iphone"], symbol: "iphone", color: Color(red: 0.72, green: 0.76, blue: 0.86)),
		Look(words: ["android", "pixel"], symbol: "smartphone", color: Color(red: 0.44, green: 0.86, blue: 0.78)),
		Look(words: ["kodi", "film", "serie", "tv"], symbol: "tv.fill", color: Color(red: 0.74, green: 0.65, blue: 1.00)),
		Look(words: ["selfhost", "server", "netz"], symbol: "server.rack", color: Color(red: 1.00, green: 0.67, blue: 0.36)),
		Look(words: ["sport", "fußball"], symbol: "soccerball", color: Color(red: 0.89, green: 0.81, blue: 0.42)),
		Look(words: ["wissen", "science"], symbol: "atom", color: Color(red: 0.74, green: 0.65, blue: 1.00)),
		Look(words: ["spiel", "gaming"], symbol: "gamecontroller.fill", color: Color(red: 1.00, green: 0.54, blue: 0.60)),
		Look(words: ["ki", "ai"], symbol: "sparkles", color: Color(red: 0.74, green: 0.65, blue: 1.00))
	]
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

	/// Liquid Glass, as on Apple's own bars and buttons; a plain blur before iOS 26.
	@ViewBuilder
	func glassTile(isSelected: Bool = false, cornerRadius: CGFloat = 20) -> some View {
		let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
		if #available(iOS 26.0, *) {
			self.glassEffect(isSelected ? .regular.tint(.white.opacity(0.22)).interactive() : .regular.interactive(), in: shape)
		} else {
			self
				.background(.white.opacity(isSelected ? 0.2 : 0), in: shape)
				.background(.ultraThinMaterial, in: shape)
		}
	}

	/// A bar that stays on top while the page scrolls away beneath it.
	@ViewBuilder
	func topBar(@ViewBuilder _ bar: () -> some View) -> some View {
		if #available(iOS 26.0, *) {
			self
				.scrollEdgeEffectStyle(.hard, for: .top)
				.safeAreaBar(edge: .top, spacing: 0, content: bar)
		} else {
			self.safeAreaInset(edge: .top, spacing: 0) {
				bar().background(.black)
			}
		}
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

	/// Tab bar shrinks while reading down, like in Apple's apps (iOS 26 and later).
	@ViewBuilder
	func minimizingTabBar() -> some View {
		if #available(iOS 26.0, *) {
			self.tabBarMinimizeBehavior(.onScrollDown)
		} else {
			self
		}
	}
}

/// Glass shapes that sit close together share one surface (iOS 26 and later).
struct GlassGroup<Content: View>: View {
	@ViewBuilder let content: Content

	var body: some View {
		if #available(iOS 26.0, *) {
			GlassEffectContainer(spacing: 4) {
				content
			}
		} else {
			content
		}
	}
}

extension SidecarArticle {
	var isPlaceholder: Bool { url.hasPrefix("placeholder-") }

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

	var body: some View {
		Rectangle()
			.fill(BriefingStyle.cardRaised)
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
			.foregroundStyle(BriefingStyle.secondaryText)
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
				.background(.white, in: Capsule())
				.foregroundStyle(.black)
		}
	}
}

/// Section title, Apple News style.
struct SectionTitle: View {
	let title: String

	var body: some View {
		Text(title)
			.font(BriefingFont.sectionTitle)
			.foregroundStyle(.white)
	}
}

/// Large photo card for the top story.
struct HeroCard: View {
	let article: SidecarArticle

	var body: some View {
		VStack(alignment: .leading, spacing: 0) {
			if article.imageURL != nil || article.isPlaceholder {
				ArticleImage(url: article.imageURL)
					.aspectRatio(4 / 3, contentMode: .fit)
			}
			VStack(alignment: .leading, spacing: 8) {
				HStack {
					Text(article.metaLine)
						.font(BriefingFont.meta)
						.foregroundStyle(BriefingStyle.secondaryText)
						.lineLimit(1)
					Spacer(minLength: 8)
					PriorityBadge(priority: article.priority)
				}
				Text(article.displayTitle)
					.font(BriefingFont.sectionTitle)
					.foregroundStyle(.white)
					.multilineTextAlignment(.leading)
				if let first = article.bullets.first {
					Text(first)
						.font(BriefingFont.detail)
						.foregroundStyle(BriefingStyle.bodyText)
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

	var body: some View {
		VStack(alignment: .leading, spacing: 0) {
			ArticleImage(url: article.imageURL)
				.aspectRatio(1, contentMode: .fit)
			VStack(alignment: .leading, spacing: 4) {
				Text(article.feed ?? "")
					.font(BriefingFont.meta)
					.foregroundStyle(BriefingStyle.secondaryText)
					.lineLimit(1)
				Text(article.displayTitle)
					.font(BriefingFont.tileTitle)
					.foregroundStyle(.white)
					.lineLimit(4)
					.multilineTextAlignment(.leading)
			}
			.padding(12)
			.frame(maxWidth: .infinity, alignment: .leading)
		}
		.frame(maxHeight: .infinity, alignment: .top)
		.background(BriefingStyle.card)
		.clipShape(RoundedRectangle(cornerRadius: BriefingStyle.cornerRadius, style: .continuous))
	}
}

/// Text row with a thumbnail on the right.
struct RowCard: View {
	let article: SidecarArticle

	var body: some View {
		HStack(alignment: .center, spacing: 12) {
			VStack(alignment: .leading, spacing: 4) {
				Text(article.metaLine)
					.font(BriefingFont.meta)
					.foregroundStyle(BriefingStyle.secondaryText)
					.lineLimit(1)
				Text(article.displayTitle)
					.font(BriefingFont.headline)
					.foregroundStyle(.white)
					.lineLimit(3)
					.multilineTextAlignment(.leading)
			}
			.frame(maxWidth: .infinity, alignment: .leading)
			if article.imageURL != nil {
				ArticleImage(url: article.imageURL)
					.frame(width: 84, height: 84)
					.clipShape(RoundedRectangle(cornerRadius: BriefingStyle.thumbnailRadius, style: .continuous))
			}
		}
		.padding(12)
		.contentShape(Rectangle())
	}
}

/// Rows in one card, divided by thin lines.
struct RowList: View {
	let articles: [SidecarArticle]

	var body: some View {
		VStack(spacing: 0) {
			ForEach(Array(articles.enumerated()), id: \.element.id) { index, article in
				if index > 0 {
					Divider()
						.overlay(BriefingStyle.separator)
						.padding(.leading, 12)
				}
				NavigationLink(value: article) {
					RowCard(article: article)
				}
				.buttonStyle(PressableCardStyle())
				.zoomSource(article.id)
			}
		}
		.background(BriefingStyle.card)
		.clipShape(RoundedRectangle(cornerRadius: BriefingStyle.cornerRadius, style: .continuous))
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
