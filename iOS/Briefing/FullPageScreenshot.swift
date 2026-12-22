//
//  FullPageScreenshot.swift
//  NetNewsWire-iOS
//
//  Offers "Full Page" in the screenshot editor (like Safari): renders the whole content
//  of the visible scroll view into a PDF.
//

import UIKit

@MainActor
final class FullPageScreenshot: NSObject, UIScreenshotServiceDelegate {

	static let shared = FullPageScreenshot()

	func attach(to window: UIWindow?) {
		window?.windowScene?.screenshotService?.delegate = self
	}

	func screenshotService(_ screenshotService: UIScreenshotService, generatePDFRepresentationWithCompletion completionHandler: @escaping (Data?, Int, CGRect) -> Void) {
		guard let window = screenshotService.windowScene?.keyWindow, let scrollView = Self.mainScrollView(in: window) else {
			completionHandler(nil, 0, .zero)
			return
		}

		let contentSize = CGSize(width: scrollView.bounds.width, height: max(scrollView.contentSize.height, scrollView.bounds.height))
		let savedOffset = scrollView.contentOffset
		let savedFrame = scrollView.frame
		let visibleRect = CGRect(x: 0, y: savedOffset.y + scrollView.adjustedContentInset.top, width: scrollView.bounds.width, height: scrollView.bounds.height)

		scrollView.contentOffset = .zero
		scrollView.frame = CGRect(origin: savedFrame.origin, size: contentSize)
		scrollView.layoutIfNeeded()

		let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: contentSize))
		let data = renderer.pdfData { context in
			context.beginPage()
			UIColor.black.setFill()
			context.fill(CGRect(origin: .zero, size: contentSize))
			scrollView.layer.render(in: context.cgContext)
		}

		scrollView.frame = savedFrame
		scrollView.contentOffset = savedOffset
		scrollView.layoutIfNeeded()

		// PDF coordinates start at the bottom left.
		let pdfVisibleRect = CGRect(x: 0, y: contentSize.height - visibleRect.maxY, width: visibleRect.width, height: visibleRect.height)
		completionHandler(data, 0, pdfVisibleRect)
	}

	/// The scroll view that fills most of the screen on the frontmost screen.
	private static func mainScrollView(in window: UIWindow) -> UIScrollView? {
		var best: (view: UIScrollView, area: CGFloat)?
		// The home screen lies over other screens in the same window; only the frontmost one counts.
		var front = window.rootViewController
		while let presented = front?.presentedViewController {
			front = presented
		}
		var stack: [UIView] = [front?.viewIfLoaded ?? window]
		while let view = stack.popLast() {
			if let scrollView = view as? UIScrollView, scrollView.window != nil, !scrollView.isHidden, scrollView.alpha > 0.01,
			   scrollView.contentSize.height > scrollView.bounds.height * 0.9 {
				let frame = scrollView.convert(scrollView.bounds, to: window).intersection(window.bounds)
				let area = frame.isNull ? 0 : frame.width * frame.height
				if area > (best?.area ?? 0) {
					best = (scrollView, area)
				}
			}
			stack.append(contentsOf: view.subviews.filter { !$0.isHidden && $0.alpha > 0.01 })
		}
		return best?.view
	}
}
