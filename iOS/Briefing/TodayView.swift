//
//  TodayView.swift
//  NetNewsWire-iOS
//
//  "Heute": AI briefing, top story and topic sections with photos (Apple News layout, always dark).
//

import SwiftUI

struct TodayView: View {
	let onClose: @MainActor () -> Void

	@State private var store = BriefingStore()
	@State private var showSettings = false
	@Namespace private var zoom

	var body: some View {
		NavigationStack {
			ScrollView {
				VStack(alignment: .leading, spacing: 0) {
					header

					if let weather = store.extras?.weather {
						WeatherCard(weather: weather)
							.padding(.horizontal, 16)
							.padding(.top, 14)
					}

					if let message = store.errorMessage {
						StatusCard(message: message) {
							showSettings = true
						}
						.padding(.horizontal, 16)
						.padding(.top, 12)
					}

					if !store.briefing.isEmpty {
						BriefingCard(articles: store.briefing)
							.padding(.horizontal, 16)
							.padding(.top, 12)
					}

					if let top = store.topStory {
						SectionTitle(title: String(localized: "Top-Story"), tint: BriefingStyle.accent)
							.padding(.horizontal, 20)
							.padding(.top, 28)
							.padding(.bottom, 10)
						NavigationLink(value: top) {
							HeroCard(article: top)
						}
						.buttonStyle(PressableCardStyle())
						.zoomSource(top.id)
						.padding(.horizontal, 16)
					}

					ForEach(BriefingTopic.allCases) { topic in
						let items = store.articles(for: topic)
						let markets = topic == .wirtschaft ? store.extras : nil
						if !items.isEmpty || !(markets?.markets ?? []).isEmpty {
							TopicSection(topic: topic, articles: items, extras: markets)
								.padding(.top, 28)
						}
					}

					if store.isLoading && store.articles.isEmpty {
						SkeletonFeed()
							.padding(.top, 20)
					}
				}
				.padding(.bottom, 40)
				.animation(.smooth(duration: 0.35), value: store.articles.map(\.id))
			}
			.softScrollEdge()
			.sensoryFeedback(.impact(weight: .light), trigger: store.lastRefresh)
			.background(Color.black.ignoresSafeArea())
			.scrollContentBackground(.hidden)
			.refreshable {
				await store.refresh()
			}
			.task {
				await store.refresh()
			}
			.toolbar {
				ToolbarItem(placement: .topBarLeading) {
					Button {
						onClose()
					} label: {
						Image(systemName: "list.bullet")
					}
					.accessibilityLabel(Text("Feeds"))
				}
				ToolbarItem(placement: .topBarTrailing) {
					Button {
						showSettings = true
					} label: {
						Image(systemName: "gearshape")
					}
					.accessibilityLabel(Text("Briefing Settings"))
				}
			}
			.navigationDestination(for: SidecarArticle.self) { article in
				BriefingArticleView(article: article, related: store.related(to: article), store: store)
					.navigationTransition(.zoom(sourceID: article.id, in: zoom))
			}
			.navigationDestination(for: BriefingTopic.self) { topic in
				TopicView(topic: topic, store: store)
			}
			.sheet(isPresented: $showSettings) {
				BriefingSettingsView(store: store) {
					Task {
						await store.refresh()
					}
				}
			}
		}
		.environment(\.zoomNamespace, zoom)
		.tint(BriefingStyle.accent)
		.preferredColorScheme(.dark)
	}

	private var header: some View {
		VStack(alignment: .leading, spacing: 2) {
			Text(Date.now.formatted(Date.FormatStyle(locale: Locale(identifier: "de_AT")).weekday(.wide).day().month(.wide)))
				.font(.subheadline.weight(.semibold))
				.foregroundStyle(BriefingStyle.secondaryText)
				.textCase(.uppercase)
			Text("Heute")
				.font(.largeTitle.weight(.heavy))
				.foregroundStyle(.white)
		}
		.padding(.horizontal, 20)
		.padding(.top, 4)
	}
}

/// The AI briefing: the day's most important stories, one sentence each.
private struct BriefingCard: View {
	let articles: [SidecarArticle]

	var body: some View {
		VStack(alignment: .leading, spacing: 12) {
			HStack(spacing: 8) {
				Image(systemName: "sparkles")
				Text("Dein Briefing")
					.textCase(.uppercase)
			}
			.font(.footnote.weight(.bold))
			.foregroundStyle(BriefingStyle.accent)

			VStack(alignment: .leading, spacing: 10) {
				ForEach(articles) { article in
					NavigationLink(value: article) {
						HStack(alignment: .firstTextBaseline, spacing: 10) {
							Circle()
								.fill(BriefingTopic.tint(for: article.topic))
								.frame(width: 7, height: 7)
								.alignmentGuide(.firstTextBaseline) { dimensions in
									dimensions[.bottom] - 1
								}
							Text(article.titleDe ?? article.bullets.first ?? article.displayTitle)
								.font(.callout)
								.foregroundStyle(.white)
								.multilineTextAlignment(.leading)
								.frame(maxWidth: .infinity, alignment: .leading)
						}
					}
					.buttonStyle(PressableCardStyle())
					.zoomSource(article.id)
				}
			}
		}
		.padding(18)
		.frame(maxWidth: .infinity, alignment: .leading)
		.background(BriefingStyle.card)
		.clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
	}
}

/// One topic: coloured title, two photo tiles, then rows with thumbnails.
private struct TopicSection: View {
	let topic: BriefingTopic
	let articles: [SidecarArticle]
	let extras: BriefingExtras?

	/// Big photo tiles only for articles that have a photo.
	private var tiles: [SidecarArticle] {
		Array(articles.filter { $0.imageURL != nil }.prefix(2))
	}

	private var rows: [SidecarArticle] {
		let tileIDs = Set(tiles.map(\.id))
		return Array(articles.filter { !tileIDs.contains($0.id) }.prefix(tiles.isEmpty ? 4 : 3))
	}

	var body: some View {
		VStack(alignment: .leading, spacing: 12) {
			HStack(alignment: .firstTextBaseline) {
				SectionTitle(title: topic.rawValue, tint: topic.tint)
				Spacer()
				NavigationLink(value: topic) {
					Text("Alle")
						.font(.subheadline)
						.foregroundStyle(BriefingStyle.secondaryText)
				}
			}
			.padding(.horizontal, 4)

			if let quotes = extras?.markets, !quotes.isEmpty {
				MarketsCard(quotes: quotes, brief: extras?.marketBrief, summary: extras?.marketSummary)
			}

			if tiles.count == 2 {
				HStack(alignment: .top, spacing: 12) {
					ForEach(tiles) { article in
						NavigationLink(value: article) {
							TileCard(article: article, tint: topic.tint)
						}
						.buttonStyle(PressableCardStyle())
						.zoomSource(topic.id)
					}
				}
			} else if let only = tiles.first {
				NavigationLink(value: only) {
					HeroCard(article: only)
				}
				.buttonStyle(PressableCardStyle())
				.zoomSource(only.id)
			}

			if !rows.isEmpty {
				VStack(spacing: 0) {
					ForEach(Array(rows.enumerated()), id: \.element.id) { index, article in
						if index > 0 {
							Divider()
								.overlay(Color(white: 0.22))
								.padding(.leading, 12)
						}
						NavigationLink(value: article) {
							RowCard(article: article, tint: topic.tint)
						}
						.buttonStyle(PressableCardStyle())
						.zoomSource(article.id)
					}
				}
				.background(BriefingStyle.card)
				.clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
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
				.font(.callout)
				.foregroundStyle(.white)
			Button("Einstellungen öffnen", action: onSettings)
				.font(.callout.weight(.semibold))
		}
		.padding(16)
		.frame(maxWidth: .infinity, alignment: .leading)
		.background(BriefingStyle.card)
		.clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
	}
}

/// Grey placeholder cards while the first load runs.
private struct SkeletonFeed: View {
	var body: some View {
		VStack(alignment: .leading, spacing: 12) {
			HeroCard(article: .placeholder(0))
			HStack(alignment: .top, spacing: 12) {
				TileCard(article: .placeholder(1), tint: .gray)
				TileCard(article: .placeholder(2), tint: .gray)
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
