//
//  SidecarTimelineInfo.swift
//  NetNewsWire-iOS
//
//  Brings the sidecar's picture, German headline and AI line into NetNewsWire's own article lists.
//  Visible articles are looked up in small batches; cells reload when the answers arrive.
//

import Foundation
import Articles

extension Notification.Name {
	static let sidecarTimelineInfoDidChange = Notification.Name("SidecarTimelineInfoDidChange")
}

@MainActor
final class SidecarTimelineInfo {

	static let shared = SidecarTimelineInfo()
	static let articleIDsKey = "articleIDs"

	private var infoByURL: [String: SidecarArticle] = [:]
	private var asked = Set<String>()
	private var pending: [String: String] = [:] // url → articleID
	private var flushTask: Task<Void, Never>?

	/// What the sidecar knows about the article, if it has answered already.
	func info(for article: Article) -> SidecarArticle? {
		for url in Self.urls(of: article) {
			if let info = infoByURL[url] {
				return info
			}
		}
		return nil
	}

	/// Queues a lookup for an article that is about to be shown.
	func want(_ article: Article) {
		for url in Self.urls(of: article) where !asked.contains(url) {
			asked.insert(url)
			pending[url] = article.articleID
		}
		guard !pending.isEmpty, flushTask == nil else {
			return
		}
		flushTask = Task { [weak self] in
			try? await Task.sleep(for: .milliseconds(250))
			await self?.flush()
		}
	}

	private func flush() async {
		flushTask = nil
		let batch = pending
		pending.removeAll()
		guard !batch.isEmpty, let request = Self.request(urls: Array(batch.keys)) else {
			return
		}
		guard let result = try? await URLSession.shared.data(for: request),
			  (result.1 as? HTTPURLResponse)?.statusCode == 200,
			  let answers = try? JSONDecoder().decode([String: SidecarArticle?].self, from: result.0) else {
			return
		}
		var changed = Set<String>()
		for (url, info) in answers {
			guard let info else {
				continue
			}
			infoByURL[url] = info
			if let articleID = batch[url] {
				changed.insert(articleID)
			}
		}
		if !changed.isEmpty {
			NotificationCenter.default.post(name: .sidecarTimelineInfoDidChange, object: self, userInfo: [Self.articleIDsKey: changed])
		}
	}

	private static func urls(of article: Article) -> [String] {
		var urls: [String] = []
		for link in [article.link, article.preferredLink, article.externalLink] {
			if let link, !link.isEmpty, !urls.contains(link) {
				urls.append(link)
			}
		}
		return urls
	}

	private static func request(urls: [String]) -> URLRequest? {
		let defaults = UserDefaults.standard
		guard let server = defaults.string(forKey: BriefingStore.urlKey), let token = defaults.string(forKey: BriefingStore.tokenKey),
			  !token.isEmpty, var components = URLComponents(string: server) else {
			return nil
		}
		components.path = "/v1/articles"
		guard let url = components.url, let body = try? JSONEncoder().encode(["urls": Array(urls.prefix(200))]) else {
			return nil
		}
		var request = URLRequest(url: url)
		request.httpMethod = "POST"
		request.timeoutInterval = 20
		request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
		request.setValue("application/json", forHTTPHeaderField: "Content-Type")
		request.httpBody = body
		return request
	}
}
