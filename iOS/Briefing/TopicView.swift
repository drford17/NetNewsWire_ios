//
//  TopicView.swift
//  NetNewsWire-iOS
//
//  One topic as a full page below the topic row.
//

import SwiftUI

struct TopicPage: View {
	let topic: BriefingTopic
	let store: BriefingStore

	@State private var errorMessage: String?

	private var articles: [SidecarArticle] {
		store.page(for: topic)
	}

	var body: some View {
		VStack(alignment: .leading, spacing: 12) {
			VStack(alignment: .leading, spacing: 4) {
				Text(topic.rawValue)
					.font(BriefingFont.screenTitle)
					.foregroundStyle(.white)
				Text(topic == .oesterreich ? "Neueste zuerst" : "Sortiert nach Wichtigkeit")
					.font(BriefingFont.detail)
					.foregroundStyle(BriefingStyle.secondaryText)
			}
			.padding(.horizontal, 4)
			.padding(.bottom, 6)

			if let errorMessage {
				Text(errorMessage)
					.font(BriefingFont.detail)
					.foregroundStyle(BriefingStyle.secondaryText)
			}

			if topic == .wirtschaft, let extras = store.extras, !(extras.markets ?? []).isEmpty {
				MarketsList(extras: extras)
			}

			if topic == .oesterreich {
				NewsTicker(articles: articles)
			} else {
				Magazine(articles: articles)
			}

			if articles.isEmpty && errorMessage == nil {
				ProgressView()
					.frame(maxWidth: .infinity)
					.padding(.top, 40)
			}
		}
		.padding(.horizontal, 16)
		.task(id: store.lastRefresh) {
			do {
				try await store.loadPage(topic, ifOlderThan: 60)
				errorMessage = nil
			} catch is CancellationError {
				return
			} catch {
				if (error as? URLError)?.code != .cancelled {
					errorMessage = error.localizedDescription
				}
			}
		}
	}
}

/// Like orf.at: the newest ORF report on top, then all others by time. Other sources follow below.
private struct NewsTicker: View {
	let articles: [SidecarArticle]

	var body: some View {
		let orf = articles.filter(\.isORF)
		let others = articles.filter { !$0.isORF }

		if let newest = orf.first {
			NavigationLink(value: newest) {
				HeroCard(article: newest)
			}
			.buttonStyle(PressableCardStyle())
			.zoomSource(newest.id)
		}
		if orf.count > 1 {
			RowList(articles: Array(orf.dropFirst()))
		}
		if !others.isEmpty {
			if !orf.isEmpty {
				SectionTitle(title: "Weitere Quellen")
					.padding(.top, 20)
					.padding(.horizontal, 4)
			}
			RowList(articles: others)
		}
	}
}

/// Cover story, photo grid, then the rest as rows.
private struct Magazine: View {
	let articles: [SidecarArticle]

	private var grid: [SidecarArticle] {
		Array(articles.dropFirst().filter { $0.imageURL != nil }.prefix(4))
	}

	private var rows: [SidecarArticle] {
		let shown = Set(grid.map(\.id) + [articles.first?.id].compactMap { $0 })
		return articles.filter { !shown.contains($0.id) }
	}

	var body: some View {
		if let cover = articles.first {
			NavigationLink(value: cover) {
				if cover.imageURL == nil {
					HeroCard(article: cover)
				} else {
					CoverCard(article: cover)
				}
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
			SectionTitle(title: "Weitere Meldungen")
				.padding(.top, 20)
				.padding(.horizontal, 4)
			RowList(articles: rows)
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
