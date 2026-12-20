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

	var id: String { url }
	var displayTitle: String { title ?? url }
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
			parts.append(date.formatted(.relative(presentation: .named)))
		}
		return parts.joined(separator: " · ")
	}
}

enum BriefingTopic: String, CaseIterable, Identifiable, Hashable, Sendable {
	case welt = "Welt"
	case oesterreich = "Österreich"
	case ios = "iOS"
	case android = "Android"
	case kodi = "Kodi"

	var id: String { rawValue }
}

@MainActor
@Observable
final class BriefingStore {

	private static let urlKey = "briefingSidecarURL"
	private static let tokenKey = "briefingSidecarToken"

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

	private(set) var articles: [SidecarArticle] = []
	private(set) var isLoading = false
	private(set) var errorMessage: String?

	init() {
		serverURL = UserDefaults.standard.string(forKey: Self.urlKey) ?? "http://192.168.0.10:8099"
		token = UserDefaults.standard.string(forKey: Self.tokenKey) ?? ""
	}

	var isConfigured: Bool {
		!token.isEmpty && URL(string: serverURL) != nil
	}

	var topStory: SidecarArticle? {
		articles.first
	}

	/// The five most important stories, one line each, for the briefing card.
	var briefing: [SidecarArticle] {
		Array(articles.prefix(5))
	}

	func articles(for topic: BriefingTopic) -> [SidecarArticle] {
		articles.filter { $0.topic == topic.rawValue && $0.id != topStory?.id }
	}

	func related(to article: SidecarArticle) -> [SidecarArticle] {
		Array(articles.filter { $0.topic == article.topic && $0.id != article.id }.prefix(3))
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
			articles = try await fetch(hours: 36, limit: 150, topic: nil)
			errorMessage = nil
		} catch {
			errorMessage = error.localizedDescription
		}
	}

	func fetch(hours: Int, limit: Int, topic: String?) async throws -> [SidecarArticle] {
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
}
