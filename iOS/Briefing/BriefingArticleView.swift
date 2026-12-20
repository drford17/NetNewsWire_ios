//
//  BriefingArticleView.swift
//  NetNewsWire-iOS
//
//  Article page: full-width photo, AI summary, then the full article text (from the sidecar)
//  in a calm serif, always dark. Falls back to Safari Reader when no full text is available.
//

import SwiftUI

struct FullTextBlock: Decodable, Hashable, Sendable {
	let type: String
	let value: String
}

private struct FullTextResponse: Decodable, Sendable {
	let blocks: [FullTextBlock]
}

extension BriefingStore {

	func fullText(for article: SidecarArticle) async throws -> [FullTextBlock] {
		guard var components = URLComponents(string: serverURL) else {
			throw URLError(.badURL)
		}
		components.path = "/v1/fulltext"
		components.queryItems = [URLQueryItem(name: "url", value: article.url)]
		guard let url = components.url else {
			throw URLError(.badURL)
		}
		var request = URLRequest(url: url)
		request.timeoutInterval = 30
		request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
		let (data, response) = try await URLSession.shared.data(for: request)
		if let http = response as? HTTPURLResponse, http.statusCode != 200 {
			throw URLError(.badServerResponse)
		}
		return try JSONDecoder().decode(FullTextResponse.self, from: data).blocks
	}
}

struct BriefingArticleView: View {
	let article: SidecarArticle
	let related: [SidecarArticle]
	let store: BriefingStore

	@AppStorage("briefingTextSize") private var textSize: Double = 18
	@State private var blocks: [FullTextBlock] = []
	@State private var isLoadingText = true
	@State private var showReader = false
	@State private var showTextSize = false

	private var tint: Color {
		BriefingTopic.tint(for: article.topic)
	}

	var body: some View {
		ScrollView {
			VStack(alignment: .leading, spacing: 0) {
				ArticleImage(url: article.imageURL, tint: tint)
					.aspectRatio(4 / 3, contentMode: .fit)
					.overlay(alignment: .bottom) {
						LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
							.frame(height: 90)
					}

				VStack(alignment: .leading, spacing: 10) {
					HStack(spacing: 6) {
						if let topic = article.topic {
							Text(topic)
								.textCase(.uppercase)
								.foregroundStyle(tint)
								.fontWeight(.heavy)
						}
						Text(article.metaLine)
							.foregroundStyle(BriefingStyle.secondaryText)
							.lineLimit(1)
					}
					.font(.footnote.weight(.semibold))

					Text(article.displayTitle)
						.font(.system(size: 28, weight: .heavy))
						.foregroundStyle(.white)
						.fixedSize(horizontal: false, vertical: true)
				}
				.padding(.horizontal, 20)
				.padding(.top, 4)

				if !article.bullets.isEmpty {
					SummaryBox(bullets: article.bullets)
						.padding(.horizontal, 16)
						.padding(.top, 18)
				}

				articleBody
					.padding(.horizontal, 20)
					.padding(.top, 24)

				if !related.isEmpty {
					VStack(alignment: .leading, spacing: 10) {
						Text("Mehr dazu")
							.font(.title3.weight(.heavy))
							.foregroundStyle(.white)
						VStack(spacing: 0) {
							ForEach(related) { item in
								NavigationLink(value: item) {
									RowCard(article: item, tint: BriefingTopic.tint(for: item.topic))
								}
								.buttonStyle(.plain)
							}
						}
						.background(BriefingStyle.card)
						.clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
					}
					.padding(.horizontal, 16)
					.padding(.top, 32)
				}
			}
			.padding(.bottom, 48)
		}
		.background(Color.black.ignoresSafeArea())
		.ignoresSafeArea(edges: .top)
		.navigationBarTitleDisplayMode(.inline)
		.toolbar {
			ToolbarItemGroup(placement: .topBarTrailing) {
				Button {
					showTextSize = true
				} label: {
					Image(systemName: "textformat.size")
				}
				.accessibilityLabel(Text("Text Size"))
				.popover(isPresented: $showTextSize) {
					TextSizePicker(textSize: $textSize)
						.presentationCompactAdaptation(.popover)
				}
				if let url = article.articleURL {
					ShareLink(item: url)
				}
			}
		}
		.fullScreenCover(isPresented: $showReader) {
			if let url = article.articleURL {
				ReaderView(url: url) {
					showReader = false
				}
				.ignoresSafeArea()
			}
		}
		.task(id: article.id) {
			await loadFullText()
		}
	}

	@ViewBuilder
	private var articleBody: some View {
		if isLoadingText {
			HStack(spacing: 10) {
				ProgressView()
				Text("Artikel wird geladen")
					.foregroundStyle(BriefingStyle.secondaryText)
			}
			.frame(maxWidth: .infinity, alignment: .leading)
		} else if blocks.isEmpty {
			readerButton(title: String(localized: "Ganzen Artikel lesen"))
		} else {
			VStack(alignment: .leading, spacing: textSize * 0.9) {
				ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
					blockView(block)
				}
				readerButton(title: String(localized: "Original öffnen"))
					.padding(.top, 8)
			}
		}
	}

	@ViewBuilder
	private func blockView(_ block: FullTextBlock) -> some View {
		switch block.type {
		case "heading":
			Text(block.value)
				.font(.system(size: textSize + 3, weight: .semibold))
				.foregroundStyle(.white)
				.fixedSize(horizontal: false, vertical: true)
		case "image":
			ArticleImage(url: URL(string: block.value), tint: tint)
				.aspectRatio(3 / 2, contentMode: .fit)
				.clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
		default:
			Text(block.value)
				.font(.system(size: textSize, weight: .regular))
				.lineSpacing(textSize * 0.38)
				.tracking(0.1)
				.foregroundStyle(Color(white: 0.88))
				.fixedSize(horizontal: false, vertical: true)
				.textSelection(.enabled)
		}
	}

	private func readerButton(title: String) -> some View {
		Button {
			showReader = true
		} label: {
			Label(title, systemImage: "doc.richtext")
				.font(.body.weight(.semibold))
				.frame(maxWidth: .infinity, minHeight: 48)
		}
		.buttonStyle(.borderedProminent)
		.tint(BriefingStyle.cardRaised)
		.foregroundStyle(.white)
		.disabled(article.articleURL == nil)
	}

	/// Drops what the page repeats from above: the headline (often with a kicker) and the hero photo.
	private func cleaned(_ loaded: [FullTextBlock]) -> [FullTextBlock] {
		let title = article.displayTitle.lowercased()
		let heroName = article.imageURL.map { Self.imageName($0) }
		var seenParagraph = false
		return loaded.filter { block in
			switch block.type {
			case "heading":
				let text = block.value.lowercased()
				return seenParagraph || !(text.contains(title) || title.contains(text))
			case "image":
				guard let url = URL(string: block.value) else {
					return false
				}
				if !seenParagraph {
					return false // a picture before the first paragraph is the hero again
				}
				return Self.imageName(url) != heroName
			default:
				seenParagraph = true
				return true
			}
		}
	}

	private static func imageName(_ url: URL) -> String {
		url.deletingPathExtension().lastPathComponent.lowercased()
	}

	private func loadFullText() async {
		isLoadingText = true
		defer {
			isLoadingText = false
		}
		do {
			let loaded = cleaned(try await store.fullText(for: article))
			// A short extract is usually a teaser or a paywall stub: use Reader instead.
			let characters = loaded.filter { $0.type == "paragraph" }.reduce(0) { $0 + $1.value.count }
			blocks = characters >= 600 ? loaded : []
		} catch {
			blocks = []
		}
	}
}

private struct SummaryBox: View {
	let bullets: [String]

	var body: some View {
		VStack(alignment: .leading, spacing: 12) {
			HStack(spacing: 8) {
				Image(systemName: "sparkles")
				Text("Zusammenfassung")
			}
			.font(.subheadline.weight(.bold))
			.foregroundStyle(BriefingStyle.accent)

			VStack(alignment: .leading, spacing: 8) {
				ForEach(bullets, id: \.self) { bullet in
					HStack(alignment: .firstTextBaseline, spacing: 10) {
						Text("•")
							.foregroundStyle(BriefingStyle.accent)
						Text(bullet)
							.font(.body)
							.foregroundStyle(.white)
							.fixedSize(horizontal: false, vertical: true)
					}
				}
			}
		}
		.padding(16)
		.frame(maxWidth: .infinity, alignment: .leading)
		.background(BriefingStyle.card)
		.overlay {
			RoundedRectangle(cornerRadius: 20, style: .continuous)
				.strokeBorder(BriefingStyle.accent.opacity(0.25), lineWidth: 1)
		}
		.clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
	}
}

private struct TextSizePicker: View {
	@Binding var textSize: Double

	var body: some View {
		HStack(spacing: 16) {
			Image(systemName: "textformat.size.smaller")
			Slider(value: $textSize, in: 15...26, step: 1)
				.frame(width: 180)
			Image(systemName: "textformat.size.larger")
		}
		.padding()
		.preferredColorScheme(.dark)
	}
}
