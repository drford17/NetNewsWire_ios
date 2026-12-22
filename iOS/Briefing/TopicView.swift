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
					Text(topic.rawValue)
						.font(BriefingFont.screenTitle)
						.foregroundStyle(.white)
					Text("Sortiert nach Wichtigkeit")
						.font(BriefingFont.detail)
						.foregroundStyle(BriefingStyle.secondaryText)
				}
				.padding(.horizontal, 4)
				.padding(.bottom, 6)

				if let errorMessage {
					Text(errorMessage)
						.foregroundStyle(BriefingStyle.secondaryText)
				}

				if topic == .wirtschaft, let extras = store.extras, !(extras.markets ?? []).isEmpty {
					MarketsList(extras: extras)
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
							TileCard(article: article)
						}
						.buttonStyle(PressableCardStyle())
						.zoomSource(article.id)
					}
				}

				if !rows.isEmpty {
					Text("Weitere Meldungen")
						.font(BriefingFont.cardTitle)
						.foregroundStyle(.white)
						.padding(.top, 14)
						.padding(.horizontal, 4)
					VStack(spacing: 0) {
						ForEach(rows) { article in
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
			ArticleImage(url: article.imageURL)
			LinearGradient(colors: [.clear, .black.opacity(0.92)], startPoint: .center, endPoint: .bottom)
			VStack(alignment: .leading, spacing: 6) {
				Text(article.metaLine)
					.font(BriefingFont.meta)
					.foregroundStyle(Color(white: 0.8))
				Text(article.displayTitle)
					.font(BriefingFont.sectionTitle)
					.foregroundStyle(.white)
					.multilineTextAlignment(.leading)
				if let first = article.bullets.first {
					Text(first)
						.font(BriefingFont.detail)
						.foregroundStyle(BriefingStyle.bodyText)
						.lineLimit(2)
				}
			}
			.padding(18)
		}
		.frame(height: 440)
		.clipShape(RoundedRectangle(cornerRadius: BriefingStyle.cornerRadius, style: .continuous))
	}
}
