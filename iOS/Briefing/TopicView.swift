//
//  TopicView.swift
//  NetNewsWire-iOS
//
//  One topic as a magazine page: cover story, photo grid, then the rest as rows.
//

import SwiftUI

struct TopicView: View {
	let topic: BriefingTopic
	let store: BriefingStore

	@State private var articles: [SidecarArticle] = []
	@State private var errorMessage: String?
	@State private var isLoading = true

	private var grid: [SidecarArticle] {
		Array(articles.dropFirst().filter { $0.imageURL != nil }.prefix(4))
	}

	private var rows: [SidecarArticle] {
		let shown = Set(grid.map(\.id) + [articles.first?.id].compactMap { $0 })
		return articles.filter { !shown.contains($0.id) }
	}

	var body: some View {
		ScrollView {
			VStack(alignment: .leading, spacing: 12) {
				VStack(alignment: .leading, spacing: 6) {
					Capsule()
						.fill(topic.tint)
						.frame(width: 44, height: 4)
					Label(topic.rawValue, systemImage: topic.symbol)
						.font(.largeTitle.weight(.heavy))
						.foregroundStyle(.white)
						.labelStyle(.titleOnly)
					Text("Sortiert nach Wichtigkeit")
						.font(.subheadline)
						.foregroundStyle(BriefingStyle.secondaryText)
				}
				.padding(.horizontal, 4)
				.padding(.bottom, 6)

				if let errorMessage {
					Text(errorMessage)
						.foregroundStyle(BriefingStyle.secondaryText)
				}

				if topic == .wirtschaft, let quotes = store.extras?.markets, !quotes.isEmpty {
					MarketsCard(quotes: quotes, brief: store.extras?.marketBrief, summary: store.extras?.marketSummary)
				}

				if let cover = articles.first {
					NavigationLink(value: cover) {
						CoverCard(article: cover)
					}
					.buttonStyle(PressableCardStyle())
					.zoomSource(cover.id)
				}

				if !grid.isEmpty {
					TwoColumnGrid(grid) { article in
						NavigationLink(value: article) {
							TileCard(article: article, tint: topic.tint)
						}
						.buttonStyle(PressableCardStyle())
						.zoomSource(article.id)
					}
				}

				if !rows.isEmpty {
					Text("Weitere Meldungen")
						.font(.footnote.weight(.semibold))
						.textCase(.uppercase)
						.foregroundStyle(BriefingStyle.secondaryText)
						.padding(.top, 14)
						.padding(.horizontal, 4)
					VStack(spacing: 0) {
						ForEach(rows) { article in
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

				if isLoading && articles.isEmpty {
					ProgressView()
						.frame(maxWidth: .infinity)
						.padding(.top, 40)
				}
			}
			.padding(16)
		}
		.background(Color.black.ignoresSafeArea())
		.softScrollEdge()
		.animation(.smooth(duration: 0.35), value: articles.map(\.id))
		.navigationBarTitleDisplayMode(.inline)
		.refreshable {
			await load()
		}
		.task {
			await load()
		}
	}

	private func load() async {
		isLoading = true
		defer {
			isLoading = false
		}
		do {
			articles = BriefingStore.curate(try await store.fetch(hours: 72, limit: 80, topic: topic.rawValue)).stories
			errorMessage = nil
		} catch {
			errorMessage = error.localizedDescription
		}
	}
}

/// Tall photo with headline and AI line laid over the picture.
private struct CoverCard: View {
	let article: SidecarArticle

	var body: some View {
		ZStack(alignment: .bottomLeading) {
			ArticleImage(url: article.imageURL, tint: BriefingTopic.tint(for: article.topic))
			LinearGradient(colors: [.clear, .black.opacity(0.92)], startPoint: .center, endPoint: .bottom)
			VStack(alignment: .leading, spacing: 6) {
				Text(article.metaLine)
					.font(.footnote.weight(.semibold))
					.foregroundStyle(Color(white: 0.8))
				Text(article.displayTitle)
					.font(.title2.weight(.heavy))
					.foregroundStyle(.white)
					.multilineTextAlignment(.leading)
				if let first = article.bullets.first {
					Text(first)
						.font(.subheadline)
						.foregroundStyle(Color(white: 0.88))
						.lineLimit(2)
				}
			}
			.padding(18)
		}
		.frame(height: 440)
		.clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
	}
}
