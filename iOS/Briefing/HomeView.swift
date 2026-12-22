//
//  HomeView.swift
//  NetNewsWire-iOS
//
//  The app's front door, structured like Apple News: "Heute" for the curated page,
//  "Feeds" for everything you follow. Folders open in NetNewsWire's own article list.
//

import SwiftUI
import UIKit
import Combine
import Account

struct HomeView: View {
	/// Opens a folder, feed or smart feed in the article list.
	let onOpen: @MainActor (any SidebarItem) -> Void
	/// Leaves for NetNewsWire's own feed list (add, move, settings).
	let onManage: @MainActor () -> Void
	let onSearch: @MainActor () -> Void

	@State private var store = BriefingStore()
	@State private var showSettings = false

	var body: some View {
		TabView {
			Tab("Heute", systemImage: "newspaper") {
				TodayView(store: store) {
					showSettings = true
				}
			}
			Tab("Feeds", systemImage: "square.stack") {
				LibraryView(onOpen: onOpen, onManage: onManage, onSearch: onSearch) {
					showSettings = true
				}
			}
		}
		.minimizingTabBar()
		.tint(BriefingStyle.accent)
		.preferredColorScheme(.dark)
		.sheet(isPresented: $showSettings) {
			BriefingSettingsView(store: store) {
				Task {
					await store.refresh()
				}
			}
		}
	}
}

/// Everything you follow, with unread counts: smart feeds, then folders and loose feeds per account.
private struct LibraryView: View {
	let onOpen: @MainActor (any SidebarItem) -> Void
	let onManage: @MainActor () -> Void
	let onSearch: @MainActor () -> Void
	let onSettings: @MainActor () -> Void

	@State private var sections: [LibrarySection] = []

	/// Counts arrive in bursts while syncing, so they are bundled.
	private static let countChanges = NotificationCenter.default
		.publisher(for: .UnreadCountDidChange)
		.debounce(for: .seconds(0.5), scheduler: DispatchQueue.main)
		.map { _ in () }
		.eraseToAnyPublisher()

	var body: some View {
		NavigationStack {
			List {
				ForEach(sections) { section in
					Section {
						ForEach(section.items) { item in
							Button {
								onOpen(item.sidebarItem)
							} label: {
								LibraryRow(item: item)
							}
						}
					} header: {
						if let title = section.title {
							Text(title)
						}
					}
				}

				Section {
					Button {
						onManage()
					} label: {
						Label("Feeds verwalten", systemImage: "slider.horizontal.3")
							.font(BriefingFont.body)
							.foregroundStyle(.white)
					}
				} footer: {
					Text("Feeds hinzufügen, verschieben und App-Einstellungen")
				}
			}
			.listStyle(.insetGrouped)
			.scrollContentBackground(.hidden)
			.background(Color.black.ignoresSafeArea())
			.navigationTitle(Text("Feeds"))
			.toolbar {
				ToolbarItemGroup(placement: .topBarTrailing) {
					Button {
						onSearch()
					} label: {
						Image(systemName: "magnifyingglass")
					}
					.accessibilityLabel(Text("Suchen"))
					Button {
						onSettings()
					} label: {
						Image(systemName: "gearshape")
					}
					.accessibilityLabel(Text("Briefing-Einstellungen"))
				}
			}
			.onAppear {
				sections = LibrarySection.current()
			}
			.onReceive(Self.countChanges) { _ in
				sections = LibrarySection.current()
			}
		}
	}
}

private struct LibraryRow: View {
	let item: LibraryItem

	var body: some View {
		HStack(spacing: 14) {
			Image(systemName: item.symbol)
				.font(BriefingFont.body)
				.foregroundStyle(.white)
				.frame(width: 26)
			Text(item.title)
				.font(BriefingFont.body)
				.foregroundStyle(.white)
				.lineLimit(1)
			Spacer(minLength: 8)
			if item.unreadCount > 0 {
				Text(item.unreadCount, format: .number)
					.font(BriefingFont.detail.monospacedDigit())
					.foregroundStyle(BriefingStyle.secondaryText)
			}
			Image(systemName: "chevron.right")
				.font(BriefingFont.metaStrong)
				.foregroundStyle(Color(white: 0.35))
		}
		.contentShape(Rectangle())
		.accessibilityElement(children: .combine)
	}
}

@MainActor
private struct LibraryItem: Identifiable {
	let id: String
	let title: String
	let symbol: String
	let unreadCount: Int
	let sidebarItem: any SidebarItem
}

@MainActor
private struct LibrarySection: Identifiable {
	let id: String
	let title: String?
	let items: [LibraryItem]

	static func current() -> [LibrarySection] {
		var sections = [smartFeeds()]
		let accounts = AccountManager.shared.sortedActiveAccounts
		for account in accounts {
			let folders = (account.sortedFolders ?? []).map { folder in
				LibraryItem(id: "\(account.accountID)/folder/\(folder.nameForDisplay)", title: folder.nameForDisplay,
							symbol: BriefingTopic(rawValue: folder.nameForDisplay)?.symbol ?? "folder",
							unreadCount: folder.unreadCount, sidebarItem: folder)
			}
			let feeds = account.topLevelFeeds
				.sorted { $0.nameForDisplay.localizedStandardCompare($1.nameForDisplay) == .orderedAscending }
				.map { feed in
					LibraryItem(id: "\(account.accountID)/feed/\(feed.feedID)", title: feed.nameForDisplay,
								symbol: "dot.radiowaves.up.forward", unreadCount: feed.unreadCount, sidebarItem: feed)
				}
			if !folders.isEmpty || !feeds.isEmpty {
				sections.append(LibrarySection(id: account.accountID, title: accounts.count > 1 ? account.nameForDisplay : "Themen", items: austriaFirst(folders) + feeds))
			}
		}
		return sections
	}

	private static func austriaFirst(_ folders: [LibraryItem]) -> [LibraryItem] {
		let austria = BriefingTopic.oesterreich.rawValue
		return folders.filter { $0.title == austria } + folders.filter { $0.title != austria }
	}

	private static func smartFeeds() -> LibrarySection {
		let controller = SmartFeedsController.shared
		var items: [LibraryItem] = []
		if controller.isShown(controller.unreadFeed) {
			items.append(LibraryItem(id: "unread", title: "Ungelesen", symbol: "circle.inset.filled",
									 unreadCount: controller.unreadFeed.unreadCount, sidebarItem: controller.unreadFeed))
		}
		if controller.isShown(controller.starredFeed) {
			items.append(LibraryItem(id: "starred", title: "Gemerkt", symbol: "star",
									 unreadCount: controller.starredFeed.unreadCount, sidebarItem: controller.starredFeed))
		}
		return LibrarySection(id: "smart", title: nil, items: items)
	}
}

/// Puts the home screen above NetNewsWire's feed list and brings it back when an article list is closed.
@MainActor
enum HomePresenter {

	private static var didPresentOnLaunch = false
	private static var returnsHome = false
	/// Kept, so the scroll position and the selected tab survive a trip into an article list.
	private static var home: UIHostingController<HomeView>?

	static func present(from feedList: MainFeedCollectionViewController, animated: Bool = true) {
		let root = feedList.view.window?.rootViewController ?? feedList
		guard root.presentedViewController == nil else {
			return
		}
		let controller = home ?? makeHome(for: feedList)
		home = controller
		root.present(controller, animated: animated)
		FullPageScreenshot.shared.attach(to: root.view.window)
	}

	/// Called whenever the feed list appears: on launch, and after going back from a list opened on the home screen.
	static func feedListDidAppear(_ feedList: MainFeedCollectionViewController) {
		guard feedList.view.window != nil else {
			return
		}
		if !didPresentOnLaunch {
			didPresentOnLaunch = true
			present(from: feedList, animated: false)
		} else if returnsHome {
			returnsHome = false
			present(from: feedList)
		}
	}

	private static func makeHome(for feedList: MainFeedCollectionViewController) -> UIHostingController<HomeView> {
		let view = HomeView(onOpen: { [weak feedList] item in
			leave {
				returnsHome = true
				feedList?.coordinator?.openFromHome(item)
			}
		}, onManage: {
			leave {}
		}, onSearch: { [weak feedList] in
			leave {
				returnsHome = true
				feedList?.coordinator?.showSearch()
			}
		})
		let controller = UIHostingController(rootView: view)
		controller.modalPresentationStyle = .fullScreen
		controller.modalTransitionStyle = .crossDissolve
		controller.overrideUserInterfaceStyle = .dark
		return controller
	}

	private static func leave(then action: @escaping @MainActor () -> Void) {
		guard let home else {
			return
		}
		home.dismiss(animated: true) {
			action()
		}
	}
}
