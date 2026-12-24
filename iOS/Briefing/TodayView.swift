//
//  TodayView.swift
//  NetNewsWire-iOS
//
//  "Heute": a glass row of topics on top, as in Apple Health, with the overview or one topic below.
//

import SwiftUI

struct TodayView: View {
	let store: BriefingStore
	/// Counts taps on the open tab: back to the overview.
	let homeTaps: Int
	let onSettings: () -> Void

	@Environment(\.scenePhase) private var scenePhase
	@Namespace private var zoom
	/// Nothing selected means the overview.
	@State private var selection: BriefingTopic?
	@State private var position = ScrollPosition(edge: .top)

	private static let overviewGlow = Color(red: 0.37, green: 0.48, blue: 1)

	var body: some View {
		NavigationStack {
			ScrollView {
				VStack(alignment: .leading, spacing: 0) {
					if let message = store.errorMessage {
						StatusCard(message: message, onSettings: onSettings)
							.padding(.horizontal, 16)
							.padding(.bottom, 16)
					}
					if let selection {
						TopicPage(topic: selection, store: store)
					} else {
						overview
					}
				}
				.id(selection)
				.padding(.top, 14)
				.padding(.bottom, 40)
				.animation(.smooth(duration: 0.35), value: store.lastRefresh)
			}
			.scrollIndicators(.hidden)
			.scrollPosition($position)
			.onChange(of: selection) {
				position.scrollTo(edge: .top)
			}
			.onChange(of: homeTaps) {
				if selection == nil {
					withAnimation {
						position.scrollTo(edge: .top)
					}
				} else {
					select(nil)
				}
			}
			// Attached before the topic row, otherwise the row could be pulled down too.
			.refreshable {
				await store.refresh()
			}
			.topBar {
				TopicRow(topics: store.topics, store: store, selection: selection) { topic in
					select(topic)
				}
			}
			.background {
				glow
			}
			.sensoryFeedback(.impact(weight: .light), trigger: store.lastRefresh)
			.sensoryFeedback(.selection, trigger: selection)
			.toolbar(.hidden, for: .navigationBar)
			.task {
				await store.refreshIfStale()
			}
			.onChange(of: scenePhase) { _, phase in
				if phase == .active {
					Task {
						await store.refreshIfStale()
					}
				}
			}
			.navigationDestination(for: SidecarArticle.self) { article in
				BriefingArticleView(article: article, related: store.related(to: article), store: store)
					.navigationTransition(.zoom(sourceID: article.id, in: zoom))
			}
			.navigationDestination(for: BriefingLine.self) { line in
				BriefingArticleView(article: line.article, related: store.related(to: line.article), store: store)
			}
		}
		.environment(\.zoomNamespace, zoom)
	}

	private func select(_ topic: BriefingTopic?) {
		withAnimation(.snappy) {
			selection = topic
		}
	}

	/// The topic's colour shines softly behind the top of the page.
	private var glow: some View {
		ZStack(alignment: .top) {
			Color.black
			RadialGradient(colors: [(selection?.color ?? Self.overviewGlow).opacity(0.32), .clear],
						   center: UnitPoint(x: 0.5, y: 0.22), startRadius: 10, endRadius: 420)
				.frame(height: 620)
		}
		.ignoresSafeArea()
		.animation(.easeInOut(duration: 0.35), value: selection)
	}

	private var overview: some View {
		VStack(alignment: .leading, spacing: 0) {
			header

			VStack(spacing: 12) {
				BriefingCard(title: "Österreich", topic: .oesterreich, articles: store.austrianBriefing.filter { $0.id != store.topStory?.id })
				BriefingCard(title: "Welt", topic: .welt, articles: store.globalBriefing.filter { $0.id != store.topStory?.id })
			}
			.padding(.horizontal, 16)
			.padding(.top, 22)

			ForEach(store.topics) { topic in
				TopicSection(topic: topic, articles: store.articles(for: topic), extras: topic == .wirtschaft ? store.extras : nil) {
					select(topic)
				}
				.padding(.top, 32)
			}

			if store.isLoading && store.articles.isEmpty {
				SkeletonFeed()
					.padding(.top, 20)
			}
		}
	}

	/// Date and weather share one line; below, the story of the day as one large headline with its summary.
	private var header: some View {
		VStack(alignment: .leading, spacing: 0) {
			HStack(alignment: .center) {
				Text(Date.now.formatted(Date.FormatStyle(locale: Locale(identifier: "de_AT")).weekday(.wide).day().month(.wide)))
					.font(BriefingFont.tileTitle)
					.foregroundStyle(BriefingStyle.secondaryText)
					.lineLimit(1)
					.minimumScaleFactor(0.8)
				Spacer(minLength: 8)
				if let weather = store.extras?.weather {
					InlineWeather(weather: weather)
				}
			}
			.frame(minHeight: 36)
			if let story = store.topStory {
				NavigationLink(value: BriefingLine(article: story)) {
					VStack(alignment: .leading, spacing: 6) {
						Text(story.displayTitle)
							.font(BriefingFont.articleTitle)
							.foregroundStyle(.white)
						if let summary = story.bullets.first {
							Text(summary)
								.font(BriefingFont.lead)
								.foregroundStyle(BriefingStyle.secondaryText)
						}
					}
					.multilineTextAlignment(.leading)
					.frame(maxWidth: .infinity, alignment: .leading)
					.contentShape(Rectangle())
				}
				.buttonStyle(PressableCardStyle())
				.padding(.top, 8)
			} else {
				Text("Heute")
					.font(BriefingFont.screenTitle)
					.foregroundStyle(.white)
			}
		}
		.padding(.horizontal, 20)
		.padding(.top, 4)
	}
}

/// The row of topics on top. It stays in place while the page below changes.
private struct TopicRow: View {
	let topics: [BriefingTopic]
	let store: BriefingStore
	let selection: BriefingTopic?
	let onSelect: (BriefingTopic?) -> Void

	private static let overviewID = "overview"

	var body: some View {
		ScrollViewReader { proxy in
			ScrollView(.horizontal) {
				GlassGroup {
					HStack(spacing: 8) {
						TopicChip(title: nil, value: nil, isSelected: selection == nil) {
							onSelect(nil)
						} icon: {
							Image(systemName: "sparkles")
								.foregroundStyle(LinearGradient(colors: [.pink, .purple, .blue], startPoint: .topLeading, endPoint: .bottomTrailing))
						}
						.id(Self.overviewID)
						ForEach(topics) { topic in
							TopicChip(title: topic.rawValue, value: value(for: topic), isSelected: selection == topic) {
								onSelect(topic)
							} icon: {
								Image(systemName: topic.symbol)
									.foregroundStyle(topic.color)
							}
							.id(topic.id)
						}
					}
					.padding(.horizontal, 16)
					.padding(.vertical, 6)
				}
			}
			.scrollIndicators(.hidden)
			.scrollClipDisabled()
			.scrollBounceBehavior(.basedOnSize, axes: .vertical)
			.frame(minHeight: 68)
			.fixedSize(horizontal: false, vertical: true)
			.onChange(of: selection) { _, topic in
				withAnimation {
					proxy.scrollTo(topic?.id ?? Self.overviewID, anchor: .center)
				}
			}
		}
	}

	/// The ATX for the economy, otherwise how fresh the newest story is.
	private func value(for topic: BriefingTopic) -> String? {
		if topic == .wirtschaft, let quotes = store.extras?.markets,
		   let quote = quotes.first(where: { $0.name.localizedCaseInsensitiveContains("ATX") }) ?? quotes.first {
			let change = (quote.changePct / 100).formatted(.percent.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false)).locale(Locale(identifier: "de_AT")))
			return "\(quote.name) \(change)"
		}
		guard let newest = store.articles(for: topic).compactMap(\.published).max() else {
			return nil
		}
		var style = Date.RelativeFormatStyle(presentation: .numeric, unitsStyle: .abbreviated)
		style.locale = Locale(identifier: "de_AT")
		return style.format(min(Date(timeIntervalSince1970: TimeInterval(newest)), .now))
	}
}

private struct TopicChip<Icon: View>: View {
	let title: String?
	let value: String?
	let isSelected: Bool
	let action: () -> Void
	@ViewBuilder let icon: Icon

	var body: some View {
		Button(action: action) {
			HStack(spacing: 9) {
				icon
					.font(.title3)
					.frame(width: 30, height: 30)
				if let title {
					VStack(alignment: .leading, spacing: 1) {
						Text(title)
							.font(.caption)
							.foregroundStyle(.white.opacity(0.75))
						if let value {
							Text(value)
								.font(BriefingFont.metaStrong)
								.foregroundStyle(.white)
						}
					}
					.lineLimit(1)
				}
			}
			.padding(.horizontal, 12)
			.frame(minHeight: 54)
			.contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
			.glassTile(isSelected: isSelected)
		}
		.buttonStyle(.plain)
		.accessibilityLabel(Text(title ?? "Übersicht"))
		.accessibilityValue(Text(value ?? ""))
		.accessibilityAddTraits(isSelected ? .isSelected : [])
	}
}

/// A briefing line opens the same article as its card further down, but without the card's zoom.
private struct BriefingLine: Hashable {
	let article: SidecarArticle
}

/// The most important stories of one region, one headline each.
private struct BriefingCard: View {
	let title: String
	let topic: BriefingTopic
	let articles: [SidecarArticle]

	var body: some View {
		if !articles.isEmpty {
			card
		}
	}

	private var card: some View {
		VStack(alignment: .leading, spacing: 12) {
			HStack(spacing: 8) {
				Image(systemName: topic.symbol)
				Text(title)
			}
			.font(BriefingFont.headline)
			.foregroundStyle(topic.color)

			VStack(alignment: .leading, spacing: 10) {
				ForEach(articles) { article in
					NavigationLink(value: BriefingLine(article: article)) {
						HStack(alignment: .firstTextBaseline, spacing: 10) {
							Circle()
								.fill(BriefingStyle.secondaryText)
								.frame(width: 6, height: 6)
								.alignmentGuide(.firstTextBaseline) { dimensions in
									dimensions[.bottom] + 3
								}
							Text(article.titleDe ?? article.bullets.first ?? article.displayTitle)
								.font(BriefingFont.body)
								.foregroundStyle(.white)
								.multilineTextAlignment(.leading)
								.frame(maxWidth: .infinity, alignment: .leading)
						}
						.contentShape(Rectangle())
					}
					.buttonStyle(PressableCardStyle())
				}
			}
		}
		.padding(16)
		.frame(maxWidth: .infinity, alignment: .leading)
		.background(BriefingStyle.card)
		.clipShape(RoundedRectangle(cornerRadius: BriefingStyle.cornerRadius, style: .continuous))
	}
}

/// One topic on the overview: title, large lead story (Österreich and Welt), two photo tiles, then rows with thumbnails.
/// Österreich keeps its order by time, so the newest report always leads.
private struct TopicSection: View {
	let topic: BriefingTopic
	let articles: [SidecarArticle]
	let extras: BriefingExtras?
	let onOpen: () -> Void

	/// The newest report for Austria; for the world the most important story with a photo among the first three.
	private var lead: SidecarArticle? {
		if topic == .oesterreich {
			return articles.first
		}
		guard topic == .welt else {
			return nil
		}
		return articles.prefix(3).first { $0.imageURL != nil }
	}

	/// Photo tiles come in pairs and only for articles that have a photo.
	private var tiles: [SidecarArticle] {
		guard topic != .oesterreich else {
			return []
		}
		let withPhoto = articles.filter { $0.imageURL != nil && $0.id != lead?.id }
		return withPhoto.count >= 2 ? Array(withPhoto.prefix(2)) : []
	}

	private var rows: [SidecarArticle] {
		let shown = Set(tiles.map(\.id) + [lead?.id].compactMap { $0 })
		return Array(articles.filter { !shown.contains($0.id) }.prefix(topic == .oesterreich ? 5 : 3))
	}

	var body: some View {
		VStack(alignment: .leading, spacing: 12) {
			Button(action: onOpen) {
				HStack(spacing: 6) {
					SectionTitle(title: topic.rawValue)
					Image(systemName: "chevron.right")
						.font(BriefingFont.headline)
						.foregroundStyle(BriefingStyle.secondaryText)
					Spacer(minLength: 0)
				}
				.contentShape(Rectangle())
			}
			.buttonStyle(.plain)
			.padding(.horizontal, 4)

			if let extras, !(extras.markets ?? []).isEmpty {
				MarketsOverview(extras: extras)
			}

			if let lead {
				NavigationLink(value: lead) {
					HeroCard(article: lead)
				}
				.buttonStyle(PressableCardStyle())
				.zoomSource(lead.id)
			}

			if !tiles.isEmpty {
				HStack(alignment: .top, spacing: 12) {
					ForEach(tiles) { article in
						NavigationLink(value: article) {
							TileCard(article: article)
						}
						.buttonStyle(PressableCardStyle())
						.zoomSource(article.id)
					}
				}
			}

			if !rows.isEmpty {
				RowList(articles: rows)
			}
		}
		.padding(.horizontal, 16)
	}
}

private struct StatusCard: View {
	let message: String
	let onSettings: () -> Void

	var body: some View {
		VStack(alignment: .leading, spacing: 10) {
			Label(message, systemImage: "exclamationmark.triangle.fill")
				.font(BriefingFont.body)
				.foregroundStyle(.white)
			Button("Einstellungen öffnen", action: onSettings)
				.font(BriefingFont.headline)
		}
		.padding(16)
		.frame(maxWidth: .infinity, alignment: .leading)
		.background(BriefingStyle.card)
		.clipShape(RoundedRectangle(cornerRadius: BriefingStyle.cornerRadius, style: .continuous))
	}
}

/// Grey placeholder cards while the first load runs.
private struct SkeletonFeed: View {
	var body: some View {
		VStack(alignment: .leading, spacing: 12) {
			HeroCard(article: .placeholder(0))
			HStack(alignment: .top, spacing: 12) {
				TileCard(article: .placeholder(1))
				TileCard(article: .placeholder(2))
			}
		}
		.padding(.horizontal, 16)
		.redacted(reason: .placeholder)
		.shimmering()
	}
}

private extension View {
	/// Gentle pulsing while content loads.
	func shimmering() -> some View {
		modifier(Shimmer())
	}
}

private struct Shimmer: ViewModifier {
	@State private var dimmed = false

	func body(content: Content) -> some View {
		content
			.opacity(dimmed ? 0.45 : 1)
			.animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: dimmed)
			.onAppear {
				dimmed = true
			}
	}
}
