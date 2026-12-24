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
	@State private var tab = HomeTab.today
	/// Counts taps on "Heute" while it is open: back to its start.
	@State private var todayTaps = 0

	private enum HomeTab {
		case today
		case feeds
	}

	private var tabSelection: Binding<HomeTab> {
		Binding {
			tab
		} set: { newTab in
			if newTab == .today, tab == .today {
				todayTaps += 1
			}
			tab = newTab
		}
	}

	var body: some View {
		TabView(selection: tabSelection) {
			Tab("Heute", systemImage: "newspaper", value: HomeTab.today) {
				TodayView(store: store, homeTaps: todayTaps) {
					showSettings = true
				}
			}
			Tab("Feeds", systemImage: "square.stack", value: HomeTab.feeds) {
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
							symbol: BriefingTopic(rawValue: folder.nameForDisplay).symbol,
							unreadCount: folder.unreadCount, sidebarItem: folder)
			}
			let feeds = account.topLevelFeeds
				.sorted { $0.nameForDisplay.localizedStandardCompare($1.nameForDisplay) == .orderedAscending }
				.map { feed in
					LibraryItem(id: "\(account.accountID)/feed/\(feed.feedID)", title: feed.nameForDisplay,
								symbol: "dot.radiowaves.up.forward", unreadCount: feed.unreadCount, sidebarItem: feed)
				}
			if !folders.isEmpty || !feeds.isEmpty {
				sections.append(LibrarySection(id: account.accountID, title: accounts.count > 1 ? account.nameForDisplay : "Themen", items: inPageOrder(folders) + feeds))
			}
		}
		return sections
	}

	/// Same order as on "Heute".
	private static func inPageOrder(_ folders: [LibraryItem]) -> [LibraryItem] {
		let order = BriefingTopic.sorted(Set(folders.map(\.title))).map(\.rawValue)
		return folders.sorted { (order.firstIndex(of: $0.title) ?? .max) < (order.firstIndex(of: $1.title) ?? .max) }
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

/// Shows the home screen above NetNewsWire's own screens.
///
/// On iPhone, article lists are pushed from NetNewsWire's feed list. While one opens or closes, the feed list wears a
/// picture of the home screen, so the system's own push, pop and swipe back run between home and the article list.
@MainActor
enum HomePresenter {

	private static var didPresentOnLaunch = false
	/// The article list on screen was opened from the home screen.
	private static var returnsHome = false
	/// Kept, so the scroll position and the selected tab survive a trip into an article list.
	private static var home: UIHostingController<HomeView>?
	private static weak var root: UIViewController?

	/// The picture of the home screen on the feed list. The bars are hidden with it.
	private static var backdrop: UIImageView?
	private static var hidesBars = false

	/// While a list is opening, the feed list must not clear its selection.
	private(set) static var isOpening = false

	static func present(from feedList: MainFeedCollectionViewController, animated: Bool = true) {
		guard let root = feedList.view.window?.rootViewController ?? root, root.presentedViewController == nil else {
			removeBackdrop(from: feedList)
			return
		}
		Self.root = root
		let controller = home ?? makeHome(for: feedList)
		home = controller
		root.present(controller, animated: animated) {
			removeBackdrop(from: feedList)
		}
		FullPageScreenshot.shared.attach(to: root.view.window)
	}

	// MARK: Hooks

	static func feedListWillAppear(_ feedList: MainFeedCollectionViewController, animated: Bool) {
		if returnsHome, backdrop != nil, feedList.coordinator?.isRootSplitCollapsed == true {
			setBarsHidden(true, for: feedList, animated: animated)
		} else if !isOpening {
			removeBackdrop(from: feedList)
		}
	}

	static func feedListDidAppear(_ feedList: MainFeedCollectionViewController) {
		if !didPresentOnLaunch, feedList.view.window != nil {
			didPresentOnLaunch = true
			present(from: feedList, animated: false)
		} else if returnsHome {
			returnsHome = false
			// The picture is already in place, so the real screen takes over unseen.
			present(from: feedList, animated: false)
		}
	}

	/// The article list slides in, or a swipe back was cancelled: its bars come along.
	static func articleListWillAppear(_ articleList: UIViewController, animated: Bool) {
		guard hidesBars else {
			return
		}
		setBarsHidden(false, for: articleList, animated: animated)
	}

	// MARK: Leaving home

	private static func makeHome(for feedList: MainFeedCollectionViewController) -> UIHostingController<HomeView> {
		let view = HomeView(onOpen: { [weak feedList] item in
			guard let feedList, !isOpening, let coordinator = feedList.coordinator else {
				return
			}
			isOpening = true
			coordinator.prepareToOpenFromHome(item) { isAvailable in
				guard isAvailable else {
					isOpening = false
					return // Stay home rather than show a wrong list.
				}
				uncover(feedList) {
					coordinator.selectFeed(item, animations: [.navigation]) {
						isOpening = false
					}
				}
			}
		}, onManage: { [weak feedList] in
			returnsHome = false
			if let feedList {
				removeBackdrop(from: feedList)
			}
			home?.dismiss(animated: true)
		}, onSearch: { [weak feedList] in
			guard let feedList, !isOpening, let coordinator = feedList.coordinator else {
				return
			}
			isOpening = true
			uncover(feedList) {
				coordinator.openSearchFromHome {
					isOpening = false
				}
			}
		})
		let controller = UIHostingController(rootView: view)
		// "Over" keeps the screens underneath in place, so they don't appear and disappear along with home.
		controller.modalPresentationStyle = .overFullScreen
		controller.modalPresentationCapturesStatusBarAppearance = true
		controller.modalTransitionStyle = .crossDissolve
		controller.overrideUserInterfaceStyle = .dark
		controller.view.backgroundColor = .black
		return controller
	}

	/// Swaps the home screen for its picture on the feed list, then lets the article list be pushed over it.
	private static func uncover(_ feedList: MainFeedCollectionViewController, then push: @escaping @MainActor () -> Void) {
		guard let home, feedList.coordinator?.isRootSplitCollapsed == true else {
			// iPad: the columns are side by side, there is nothing to push over.
			returnsHome = false
			Self.home?.dismiss(animated: true)
			push()
			return
		}
		returnsHome = true
		showBackdrop(of: home.view, on: feedList)
		home.dismiss(animated: false) {
			push()
		}
	}

	// MARK: Backdrop

	private static func showBackdrop(of homeView: UIView, on feedList: MainFeedCollectionViewController) {
		backdrop?.removeFromSuperview()
		let picture = UIGraphicsImageRenderer(bounds: homeView.bounds).image { _ in
			homeView.drawHierarchy(in: homeView.bounds, afterScreenUpdates: false)
		}
		let imageView = UIImageView(image: picture)
		imageView.backgroundColor = .black
		imageView.contentMode = .top
		imageView.clipsToBounds = true
		imageView.isUserInteractionEnabled = true // Nothing below may be tapped.
		imageView.isAccessibilityElement = false
		imageView.frame = feedList.view.bounds
		imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
		feedList.view.addSubview(imageView)
		backdrop = imageView
		setBarsHidden(true, for: feedList, animated: false)
		feedList.navigationController?.view.layoutIfNeeded()
	}

	private static func removeBackdrop(from feedList: MainFeedCollectionViewController) {
		backdrop?.removeFromSuperview()
		backdrop = nil
		if hidesBars {
			setBarsHidden(false, for: feedList, animated: false)
		}
	}

	private static func setBarsHidden(_ hidden: Bool, for controller: UIViewController, animated: Bool) {
		hidesBars = hidden
		controller.navigationController?.setNavigationBarHidden(hidden, animated: animated)
		controller.navigationController?.setToolbarHidden(hidden, animated: animated)
	}
}
