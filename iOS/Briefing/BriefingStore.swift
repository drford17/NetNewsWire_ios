//
//  BriefingStore.swift
//  NetNewsWire-iOS
//
//  Loads ranked articles (image, AI summary, priority, topic) from the RSS sidecar on dove.
//

import Foundation
import Observation

struct SidecarArticle: Decodable, Identifiable, Hashable, Sendable {
	let url: String
	let feed: String?
	let title: String?
	let published: Int?
	let image: String?
	let summary: [String]?
	let priority: Int?
	let topic: String?
	/// URL of the lead article of the same event, as grouped by the sidecar's AI.
	let story: String?
	/// German headline written by the sidecar's AI (same as the title for German articles).
	let titleDe: String?

	var id: String { url }
	var displayTitle: String { titleDe ?? title ?? url }
	/// The original headline when it differs from the German one shown.
	var originalTitle: String? {
		guard let title, let titleDe, title != titleDe else {
			return nil
		}
		return title
	}
	var bullets: [String] { summary ?? [] }
	var imageURL: URL? { image.flatMap { URL(string: $0) } }
	var articleURL: URL? { URL(string: url) }

	var metaLine: String {
		var parts: [String] = []
		if let feed, !feed.isEmpty {
			parts.append(feed)
		}
		if let published {
			let date = Date(timeIntervalSince1970: TimeInterval(published))
			var style = Date.RelativeFormatStyle(presentation: .named)
			style.locale = Locale(identifier: "de_AT")
			parts.append(style.format(date))
		}
		return parts.joined(separator: " · ")
	}

	/// A post on X, Bluesky or Telegram rather than an article.
	var isPost: Bool {
		guard let host = articleURL?.host()?.lowercased() else {
			return false
		}
		return ["x.com", "twitter.com", "bsky.app", "t.me"].contains { host == $0 || host.hasSuffix("." + $0) }
	}

	/// ORF.at and its regional sites: the main source for Austria.
	var isORF: Bool {
		guard let host = articleURL?.host()?.lowercased() else {
			return false
		}
		return host == "orf.at" || host.hasSuffix(".orf.at")
	}

	/// Austrian news, or an economy story that is about Austria.
	var isAustrian: Bool {
		if topic == BriefingTopic.oesterreich.rawValue {
			return true
		}
		guard topic == BriefingTopic.wirtschaft.rawValue else {
			return false
		}
		let words = ([displayTitle] + bullets).joined(separator: " ").lowercased().split { !$0.isLetter }
		return words.contains { $0.hasPrefix("österreich") || Self.austrianWords.contains(String($0)) }
	}

	private static let austrianWords: Set<String> = [
		"wien", "wiener", "graz", "linz", "salzburg", "innsbruck", "steiermark", "tirol", "atx", "oenb", "wifo", "ihs", "omv", "voestalpine", "övag", "asfinag", "öbb"
	]

	func withImage(_ newImage: String?) -> SidecarArticle {
		SidecarArticle(url: url, feed: feed, title: title, published: published, image: newImage, summary: summary, priority: priority, topic: topic, story: story, titleDe: titleDe)
	}

	/// Distinctive word stems of the German AI summary (plus title), used to spot the same story from several sources.
	var storyTokens: Set<String> {
		guard !isPost else {
			return [] // posts are never folded into a news story
		}
		let text = (bullets + [title ?? ""]).joined(separator: " ").lowercased()
		let words = text.split { !$0.isLetter && !$0.isNumber }
		return Set(words.filter { $0.count >= 5 }.map { String($0.prefix(6)) }).subtracting(Self.stopStems)
	}

	private static let stopStems: Set<String> = [
		"werden", "wurden", "worden", "sollen", "sollte", "können", "konnte", "nachde", "zwisch", "bereit",
		"dieser", "dieses", "diesem", "einige", "seiner", "seinen", "ihrer", "ihren", "sowie", "laut", "angabe",
		"berich", "erneut", "aktuel", "zudem", "jedoch", "allerd", "weiter", "unter", "gegen", "damit", "dabei",
		"about", "after", "which", "their", "there", "would", "could", "people"
	]

	func isSameStory(as other: Set<String>, ownTokens: Set<String>) -> Bool {
		let shared = ownTokens.intersection(other).count
		let smaller = min(ownTokens.count, other.count)
		guard smaller >= 4 else {
			return false
		}
		return shared >= 3 && Double(shared) / Double(smaller) >= 0.34
	}
}

/// A section of the app. Every FreshRSS folder is one, so new folders appear by themselves.
struct BriefingTopic: RawRepresentable, Identifiable, Hashable, Sendable {
	let rawValue: String

	static let oesterreich = BriefingTopic(rawValue: "Österreich")
	static let welt = BriefingTopic(rawValue: "Welt")
	static let wirtschaft = BriefingTopic(rawValue: "Wirtschaft")

	/// These lead the page in this order; all others follow alphabetically.
	private static let leading: [BriefingTopic] = [.oesterreich, .welt, .wirtschaft]
	private static let hidden: Set<String> = ["Sonstiges"]

	var id: String { rawValue }

	static func sorted(_ names: Set<String>) -> [BriefingTopic] {
		let others = names.subtracting(leading.map(\.rawValue)).subtracting(hidden)
			.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
		return leading + others.map { BriefingTopic(rawValue: $0) }
	}
}

@MainActor
@Observable
final class BriefingStore {

	static let urlKey = "briefingSidecarURL"
	static let tokenKey = "briefingSidecarToken"

	var serverURL: String {
		didSet {
			UserDefaults.standard.set(serverURL, forKey: Self.urlKey)
		}
	}

	var token: String {
		didSet {
			UserDefaults.standard.set(token, forKey: Self.tokenKey)
		}
	}

	/// One entry per story (duplicates from other sources folded in), highest priority first.
	private(set) var articles: [SidecarArticle] = []
	/// Other sources covering the same story, keyed by the story's lead article.
	private var coverage: [String: [SidecarArticle]] = [:]
	/// The full list of every section opened so far, so switching back and forth is instant.
	private var pages: [BriefingTopic: [SidecarArticle]] = [:]
	private var pageDates: [BriefingTopic: Date] = [:]
	private(set) var isLoading = false
	private(set) var errorMessage: String?
	private(set) var extras: BriefingExtras?
	/// Changes after every successful refresh (drives the haptic tap).
	private(set) var lastRefresh = Date.distantPast

	init() {
		serverURL = UserDefaults.standard.string(forKey: Self.urlKey) ?? "http://192.168.0.10:8099"
		token = UserDefaults.standard.string(forKey: Self.tokenKey) ?? ""
	}

	var isConfigured: Bool {
		!token.isEmpty && URL(string: serverURL) != nil
	}

	/// The one story that leads the overview.
	var topStory: SidecarArticle? {
		(austrianBriefing + globalBriefing).max { ($0.priority ?? 0) < ($1.priority ?? 0) }
	}

	/// The most important stories about Austria, preferably as told by ORF.
	var austrianBriefing: [SidecarArticle] {
		func rank(_ article: SidecarArticle) -> Int {
			(article.priority ?? 0) + (article.isORF ? 25 : 0)
		}
		return Array(articles.filter(\.isAustrian).sorted { rank($0) > rank($1) }.prefix(4))
	}

	/// The most important stories from the rest of the world.
	var globalBriefing: [SidecarArticle] {
		Array(articles.filter { !$0.isAustrian && ($0.topic == BriefingTopic.welt.rawValue || $0.topic == BriefingTopic.wirtschaft.rawValue) }.prefix(5))
	}

	/// Sections that have something to show, Austria first.
	var topics: [BriefingTopic] {
		BriefingTopic.sorted(Set(articles.compactMap(\.topic))).filter { topic in
			!articles(for: topic).isEmpty || (topic == .wirtschaft && !(extras?.markets ?? []).isEmpty)
		}
	}

	/// Each story belongs to exactly one section.
	func articles(for topic: BriefingTopic) -> [SidecarArticle] {
		if topic == .oesterreich {
			return pages[topic] ?? Self.latestFirst(articles.filter(\.isAustrian))
		}
		return articles.filter { $0.topic == topic.rawValue && !$0.isAustrian }
	}

	/// ORF from new to old, like on orf.at, then the other sources from new to old.
	private static func latestFirst(_ list: [SidecarArticle]) -> [SidecarArticle] {
		list.sorted { first, second in
			if first.isORF != second.isORF {
				return first.isORF
			}
			return (first.published ?? 0) > (second.published ?? 0)
		}
	}

	/// Everything in a section: Austria by time, the others by importance.
	func page(for topic: BriefingTopic) -> [SidecarArticle] {
		pages[topic] ?? articles(for: topic)
	}

	func loadPage(_ topic: BriefingTopic, ifOlderThan age: TimeInterval = 0) async throws {
		if let date = pageDates[topic], Date.now.timeIntervalSince(date) < age {
			return
		}
		if topic == .oesterreich {
			let raw = try await fetch(hours: 48, limit: 200, topic: topic.rawValue)
			let known = Set(raw.map(\.id))
			let economy = articles.filter { $0.isAustrian && !known.contains($0.id) }
			// ORF comes first here, so it leads every story that several sources cover.
			store(Self.curate(Self.latestFirst(raw + economy)), for: topic)
		} else {
			store(Self.curate(try await fetch(hours: 72, limit: 80, topic: topic.rawValue)), for: topic)
		}
	}

	private func store(_ curated: (stories: [SidecarArticle], coverage: [String: [SidecarArticle]]), for topic: BriefingTopic) {
		pages[topic] = curated.stories
		pageDates[topic] = .now
		coverage.merge(curated.coverage) { _, new in new }
	}

	/// Other sources on the same story first, then more from the same topic.
	func related(to article: SidecarArticle) -> [SidecarArticle] {
		let sameStory = coverage[article.id] ?? []
		let sameTopic = articles.filter { $0.topic == article.topic && $0.id != article.id }
		return Array((sameStory + sameTopic).prefix(4))
	}

	/// Drops placeholder pictures (the same image on many articles, e.g. ORF's default),
	/// folds the same story from several sources into one, and lends a picture to a lead without one.
	static func curate(_ raw: [SidecarArticle]) -> (stories: [SidecarArticle], coverage: [String: [SidecarArticle]]) {
		var imageCounts: [String: Int] = [:]
		for article in raw {
			if let image = article.image {
				imageCounts[image, default: 0] += 1
			}
		}
		let cleaned = raw.map { article in
			guard let image = article.image, imageCounts[image, default: 0] < 3 else {
				return article.withImage(nil)
			}
			return article
		}

		var stories: [SidecarArticle] = []
		var storyTokens: [Set<String>] = []
		var coverage: [String: [SidecarArticle]] = [:]
		var indexByStory: [String: Int] = [:]

		for article in cleaned {
			let key = article.story ?? article.url
			let tokens = article.storyTokens
			// The sidecar's grouping first; word overlap only for articles it has not grouped.
			let index = indexByStory[key] ?? (article.story == nil || article.story == article.url
				? storyTokens.firstIndex(where: { article.isSameStory(as: $0, ownTokens: tokens) })
				: nil)
			if let index {
				let lead = stories[index]
				coverage[lead.id, default: []].append(article)
				if lead.image == nil, let image = article.image {
					stories[index] = lead.withImage(image)
				}
				indexByStory[key] = index
			} else {
				stories.append(article)
				storyTokens.append(tokens)
				indexByStory[key] = stories.count - 1
			}
		}
		return (stories, coverage)
	}

	/// Loads again only after a few minutes, so the page does not reshuffle each time an article is closed.
	func refreshIfStale() async {
		guard !isLoading, Date.now.timeIntervalSince(lastRefresh) > 3 * 60 else {
			return
		}
		await refresh()
	}

	func refresh() async {
		guard isConfigured else {
			errorMessage = String(localized: "Sidecar not set up yet: add its address and token.")
			return
		}
		isLoading = true
		defer {
			isLoading = false
		}
		do {
			let raw = try await fetch(hours: 36, limit: 150, topic: nil, unread: true, perTopic: 20)
			// ORF goes first when stories are folded together, so it leads the Austrian ones.
			let austrianORF = raw.filter { $0.isORF && $0.isAustrian }
			let others = raw.filter { !($0.isORF && $0.isAustrian) }
			let curated = Self.curate(austrianORF + others)
			articles = curated.stories.sorted { ($0.priority ?? 0) > ($1.priority ?? 0) }
			coverage = curated.coverage
			pageDates = [:]
			try? await loadPage(.oesterreich)
			errorMessage = nil
			extras = try? await fetchExtras()
			lastRefresh = .now
		} catch {
			errorMessage = error.localizedDescription
		}
	}

	func fetch(hours: Int, limit: Int, topic: String?, unread: Bool = false, perTopic: Int = 0) async throws -> [SidecarArticle] {
		guard var components = URLComponents(string: serverURL) else {
			throw URLError(.badURL)
		}
		components.path = "/v1/top"
		var queryItems = [
			URLQueryItem(name: "hours", value: String(hours)),
			URLQueryItem(name: "limit", value: String(limit))
		]
		if let topic {
			queryItems.append(URLQueryItem(name: "topic", value: topic))
		}
		if unread {
			queryItems.append(URLQueryItem(name: "unread", value: "true"))
		}
		if perTopic > 0 {
			queryItems.append(URLQueryItem(name: "per_topic", value: String(perTopic)))
		}
		components.queryItems = queryItems
		guard let url = components.url else {
			throw URLError(.badURL)
		}
		var request = URLRequest(url: url)
		request.timeoutInterval = 20
		request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
		let (data, response) = try await URLSession.shared.data(for: request)
		if let http = response as? HTTPURLResponse, http.statusCode != 200 {
			throw URLError(http.statusCode == 401 ? .userAuthenticationRequired : .badServerResponse)
		}
		return try JSONDecoder().decode([SidecarArticle].self, from: data)
	}

	func request(path: String, query: [URLQueryItem] = []) throws -> URLRequest {
		guard var components = URLComponents(string: serverURL) else {
			throw URLError(.badURL)
		}
		components.path = path
		if !query.isEmpty {
			components.queryItems = query
		}
		guard let url = components.url else {
			throw URLError(.badURL)
		}
		var request = URLRequest(url: url)
		request.timeoutInterval = 30
		request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
		return request
	}

	func fetchExtras() async throws -> BriefingExtras {
		let (data, _) = try await URLSession.shared.data(for: try request(path: "/v1/extras"))
		return try JSONDecoder().decode(BriefingExtras.self, from: data)
	}

	/// Marks the article and the other sources on the same story as read in FreshRSS (and so in NetNewsWire).
	func markRead(_ article: SidecarArticle) async {
		let urls = [article.url] + (coverage[article.id] ?? []).map(\.url)
		guard var urlRequest = try? request(path: "/v1/read"), let body = try? JSONEncoder().encode(["urls": urls]) else {
			return
		}
		urlRequest.httpMethod = "POST"
		urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
		urlRequest.httpBody = body
		_ = try? await URLSession.shared.data(for: urlRequest)
	}
}

// MARK: - Weather and markets

/// Each part is decoded on its own, so one malformed part never hides the others.
struct BriefingExtras: Decodable, Sendable {
	let weather: BriefingWeather?
	let markets: [MarketQuote]?
	let marketSummary: String?
	let marketBrief: MarketBrief?

	private enum CodingKeys: String, CodingKey {
		case weather
		case markets
		case marketSummary
		case marketBrief
	}

	init(from decoder: Decoder) throws {
		let container = try decoder.container(keyedBy: CodingKeys.self)
		weather = try? container.decodeIfPresent(BriefingWeather.self, forKey: .weather)
		markets = try? container.decodeIfPresent([MarketQuote].self, forKey: .markets)
		marketSummary = try? container.decodeIfPresent(String.self, forKey: .marketSummary)
		marketBrief = try? container.decodeIfPresent(MarketBrief.self, forKey: .marketBrief)
	}
}

/// AI explanation of the market day: one headline plus a few short points.
struct MarketBrief: Decodable, Sendable {
	let headline: String
	let points: [String]
}

struct BriefingWeather: Decodable, Sendable {
	let temperature: Double
	let feelsLike: Double?
	let code: Int
	let wind: Double?
	let days: [WeatherDay]
}

struct WeatherDay: Decodable, Sendable, Identifiable {
	let date: String
	let code: Int
	let high: Double
	let low: Double
	let rain: Int?

	var id: String { date }
}

struct MarketQuote: Decodable, Sendable, Identifiable {
	let name: String
	let symbol: String
	let price: Double
	let changePct: Double
	let previousClose: Double?
	/// Intraday prices for the sparkline (today, or the last days when markets are closed).
	let points: [Double]?

	var id: String { symbol }
}
