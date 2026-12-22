//
//  WeatherMarketViews.swift
//  NetNewsWire-iOS
//
//  Vienna weather (Apple Weather style) and market quotes with an AI explanation (Apple Stocks style).
//

import SwiftUI

enum WeatherStyle {

	static func symbol(for code: Int) -> String {
		switch code {
		case 0:
			"sun.max.fill"
		case 1, 2:
			"cloud.sun.fill"
		case 3:
			"cloud.fill"
		case 45, 48:
			"cloud.fog.fill"
		case 51...57:
			"cloud.drizzle.fill"
		case 61...67:
			"cloud.rain.fill"
		case 71...77, 85, 86:
			"cloud.snow.fill"
		case 80...82:
			"cloud.heavyrain.fill"
		case 95...99:
			"cloud.bolt.rain.fill"
		default:
			"cloud.fill"
		}
	}

	static func text(for code: Int) -> String {
		switch code {
		case 0:
			"Klar"
		case 1:
			"Überwiegend klar"
		case 2:
			"Teils bewölkt"
		case 3:
			"Bewölkt"
		case 45, 48:
			"Nebel"
		case 51...57:
			"Nieselregen"
		case 61...67:
			"Regen"
		case 71...77:
			"Schnee"
		case 80...82:
			"Regenschauer"
		case 85, 86:
			"Schneeschauer"
		case 95...99:
			"Gewitter"
		default:
			"Bewölkt"
		}
	}

	static func weekday(_ isoDate: String, index: Int) -> String {
		if index == 0 {
			return "Heute"
		}
		let parser = DateFormatter()
		parser.locale = Locale(identifier: "en_US_POSIX")
		parser.dateFormat = "yyyy-MM-dd"
		guard let date = parser.date(from: isoDate) else {
			return isoDate
		}
		return date.formatted(Date.FormatStyle(locale: Locale(identifier: "de_AT")).weekday(.abbreviated))
	}

	static func degrees(_ value: Double) -> String {
		"\(Int(value.rounded()))°"
	}
}

/// Icon and temperature for the date line; a tap opens the forecast.
struct InlineWeather: View {
	let weather: BriefingWeather
	@State private var showForecast = false

	var body: some View {
		Button {
			showForecast = true
		} label: {
			HStack(spacing: 6) {
				Image(systemName: WeatherStyle.symbol(for: weather.code))
					.symbolRenderingMode(.multicolor)
				Text(WeatherStyle.degrees(weather.temperature))
					.foregroundStyle(.white)
			}
			.font(BriefingFont.tileTitle)
			.padding(.vertical, 8)
			.padding(.leading, 16)
			.contentShape(Rectangle())
		}
		.buttonStyle(.plain)
		.accessibilityLabel(Text("Wien, \(WeatherStyle.text(for: weather.code)), \(WeatherStyle.degrees(weather.temperature))"))
		.sheet(isPresented: $showForecast) {
			WeatherCard(weather: weather)
				.padding(.horizontal, 16)
				.presentationDetents([.height(290)])
				.presentationDragIndicator(.visible)
				.preferredColorScheme(.dark)
		}
	}
}

/// Vienna forecast: now, then the next days.
struct WeatherCard: View {
	let weather: BriefingWeather

	var body: some View {
		VStack(alignment: .leading, spacing: 14) {
			HStack(alignment: .center, spacing: 14) {
				Image(systemName: WeatherStyle.symbol(for: weather.code))
					.symbolRenderingMode(.multicolor)
					.font(.system(size: 40))
				VStack(alignment: .leading, spacing: 2) {
					Text("Wien")
						.font(BriefingFont.tileTitle)
						.foregroundStyle(BriefingStyle.secondaryText)
					Text(WeatherStyle.degrees(weather.temperature))
						.font(BriefingFont.screenTitle)
						.foregroundStyle(.white)
				}
				Spacer(minLength: 8)
				VStack(alignment: .trailing, spacing: 3) {
					Text(WeatherStyle.text(for: weather.code))
						.font(BriefingFont.tileTitle)
						.foregroundStyle(.white)
					if let today = weather.days.first {
						Text("H: \(WeatherStyle.degrees(today.high))  T: \(WeatherStyle.degrees(today.low))")
							.font(BriefingFont.meta)
							.foregroundStyle(BriefingStyle.secondaryText)
					}
					if let feelsLike = weather.feelsLike {
						Text("Gefühlt \(WeatherStyle.degrees(feelsLike))")
							.font(BriefingFont.meta)
							.foregroundStyle(BriefingStyle.secondaryText)
					}
				}
			}

			Divider()
				.overlay(BriefingStyle.separator)

			HStack(spacing: 0) {
				ForEach(Array(weather.days.prefix(5).enumerated()), id: \.element.id) { index, day in
					VStack(spacing: 6) {
						Text(WeatherStyle.weekday(day.date, index: index))
							.font(.caption.weight(.semibold))
							.foregroundStyle(BriefingStyle.secondaryText)
						Image(systemName: WeatherStyle.symbol(for: day.code))
							.symbolRenderingMode(.multicolor)
							.font(.title3)
							.frame(height: 24)
						Text(WeatherStyle.degrees(day.high))
							.font(BriefingFont.tileTitle)
							.foregroundStyle(.white)
						Text(WeatherStyle.degrees(day.low))
							.font(.caption)
							.foregroundStyle(BriefingStyle.secondaryText)
					}
					.frame(maxWidth: .infinity)
				}
			}
		}
		.padding(16)
		.background(BriefingStyle.card)
		.clipShape(RoundedRectangle(cornerRadius: BriefingStyle.cornerRadius, style: .continuous))
	}
}

/// Markets on "Heute": one swipeable row of small price tiles and a short explanation.
struct MarketsOverview: View {
	let extras: BriefingExtras

	var body: some View {
		VStack(alignment: .leading, spacing: 12) {
			ScrollView(.horizontal) {
				HStack(spacing: 10) {
					ForEach(extras.markets ?? []) { quote in
						QuoteTile(quote: quote)
					}
				}
			}
			.scrollIndicators(.hidden)
			.contentMargins(.horizontal, 16, for: .scrollContent)
			.padding(.horizontal, -16) // tiles run to the screen edges

			MarketBriefCard(extras: extras)
		}
	}
}

/// All prices as a list in the style of Apple Stocks, for the Wirtschaft page.
struct MarketsList: View {
	let extras: BriefingExtras

	var body: some View {
		VStack(alignment: .leading, spacing: 12) {
			VStack(spacing: 0) {
				ForEach(Array((extras.markets ?? []).enumerated()), id: \.element.id) { index, quote in
					if index > 0 {
						Divider()
							.overlay(BriefingStyle.separator)
					}
					QuoteRow(quote: quote)
				}
			}
			.padding(.horizontal, 16)
			.padding(.vertical, 4)
			.background(BriefingStyle.card)
			.clipShape(RoundedRectangle(cornerRadius: BriefingStyle.cornerRadius, style: .continuous))

			MarketBriefCard(extras: extras)

			Text("Kurse verzögert · keine Anlageberatung")
				.font(BriefingFont.meta)
				.foregroundStyle(BriefingStyle.secondaryText)
				.padding(.horizontal, 4)
		}
	}
}

private extension MarketQuote {

	private static let locale = Locale(identifier: "de_AT")

	/// Green and red as in Apple Stocks.
	var trendColor: Color {
		changePct >= 0 ? .green : .red
	}

	var priceText: String {
		let digits = price < 10 ? 4 : (price < 10_000 ? 2 : 0)
		return price.formatted(.number.precision(.fractionLength(digits)).locale(Self.locale))
	}

	var changeText: String {
		(changePct / 100).formatted(.percent.precision(.fractionLength(2)).sign(strategy: .always()).locale(Self.locale))
	}
}

private struct QuoteTile: View {
	let quote: MarketQuote

	var body: some View {
		VStack(alignment: .leading, spacing: 2) {
			Text(quote.name)
				.font(BriefingFont.metaStrong)
				.foregroundStyle(BriefingStyle.secondaryText)
				.lineLimit(1)
			if let points = quote.points, points.count > 1 {
				Sparkline(points: points, baseline: quote.previousClose, color: quote.trendColor)
					.frame(height: 26)
					.padding(.vertical, 6)
			}
			Text(quote.priceText)
				.font(BriefingFont.headline.monospacedDigit())
				.foregroundStyle(.white)
				.lineLimit(1)
				.minimumScaleFactor(0.8)
			Text(quote.changeText)
				.font(BriefingFont.metaStrong.monospacedDigit())
				.foregroundStyle(quote.trendColor)
				.lineLimit(1)
		}
		.frame(width: 104, alignment: .leading)
		.padding(12)
		.background(BriefingStyle.card)
		.clipShape(RoundedRectangle(cornerRadius: BriefingStyle.cornerRadius, style: .continuous))
		.accessibilityElement(children: .combine)
	}
}

private struct QuoteRow: View {
	let quote: MarketQuote

	var body: some View {
		HStack(spacing: 12) {
			Text(quote.name)
				.font(BriefingFont.headline)
				.foregroundStyle(.white)
				.lineLimit(1)
				.minimumScaleFactor(0.8)
				.frame(maxWidth: .infinity, alignment: .leading)

			if let points = quote.points, points.count > 1 {
				Sparkline(points: points, baseline: quote.previousClose, color: quote.trendColor)
					.frame(width: 72, height: 26)
			}

			VStack(alignment: .trailing, spacing: 2) {
				Text(quote.priceText)
					.font(BriefingFont.headline.monospacedDigit())
					.foregroundStyle(.white)
				Text(quote.changeText)
					.font(BriefingFont.metaStrong.monospacedDigit())
					.foregroundStyle(quote.trendColor)
			}
			.lineLimit(1)
			.frame(minWidth: 84, alignment: .trailing)
		}
		.padding(.vertical, 10)
		.accessibilityElement(children: .combine)
	}
}

/// Day curve with a dotted line at yesterday's close, like Apple Stocks.
struct Sparkline: View {
	let points: [Double]
	let baseline: Double?
	let color: Color

	var body: some View {
		GeometryReader { geometry in
			if points.count > 1 {
				ZStack {
					if let baseline {
						baselinePath(baseline, in: geometry.size)
							.stroke(Color(white: 0.45), style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
					}
					linePath(in: geometry.size)
						.stroke(color, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
				}
			}
		}
	}

	private var range: (min: Double, max: Double) {
		var low = points.min() ?? 0
		var high = points.max() ?? 1
		if let baseline {
			low = min(low, baseline)
			high = max(high, baseline)
		}
		return high - low < .ulpOfOne ? (low - 1, high + 1) : (low, high)
	}

	private func point(_ index: Int, _ value: Double, in size: CGSize) -> CGPoint {
		let bounds = range
		let x = size.width * CGFloat(index) / CGFloat(max(points.count - 1, 1))
		let y = size.height * (1 - CGFloat((value - bounds.min) / (bounds.max - bounds.min)))
		return CGPoint(x: x, y: y)
	}

	private func linePath(in size: CGSize) -> Path {
		var path = Path()
		for (index, value) in points.enumerated() {
			let location = point(index, value, in: size)
			if index == 0 {
				path.move(to: location)
			} else {
				path.addLine(to: location)
			}
		}
		return path
	}

	private func baselinePath(_ value: Double, in size: CGSize) -> Path {
		let y = point(0, value, in: size).y
		var path = Path()
		path.move(to: CGPoint(x: 0, y: y))
		path.addLine(to: CGPoint(x: size.width, y: y))
		return path
	}
}

/// What moved the markets: one sentence and a few short points, or a long text folded to four lines.
private struct MarketBriefCard: View {
	let extras: BriefingExtras
	@State private var isExpanded = false

	private var brief: MarketBrief? {
		guard let brief = extras.marketBrief, !brief.headline.isEmpty || !brief.points.isEmpty else {
			return nil
		}
		return brief
	}

	var body: some View {
		if brief != nil || !(extras.marketSummary ?? "").isEmpty {
			VStack(alignment: .leading, spacing: 10) {
				HStack(spacing: 8) {
					Image(systemName: "sparkles")
					Text("Märkte heute")
				}
				.font(BriefingFont.headline)
				.foregroundStyle(.white)

				if let brief {
					structured(brief)
				} else if let summary = extras.marketSummary {
					folded(summary)
				}
			}
			.padding(16)
			.frame(maxWidth: .infinity, alignment: .leading)
			.background(BriefingStyle.card)
			.clipShape(RoundedRectangle(cornerRadius: BriefingStyle.cornerRadius, style: .continuous))
		}
	}

	@ViewBuilder
	private func structured(_ brief: MarketBrief) -> some View {
		if !brief.headline.isEmpty {
			Text(brief.headline)
				.font(BriefingFont.body)
				.foregroundStyle(.white)
				.fixedSize(horizontal: false, vertical: true)
		}
		ForEach(brief.points, id: \.self) { point in
			HStack(alignment: .firstTextBaseline, spacing: 10) {
				Text("•")
					.foregroundStyle(BriefingStyle.secondaryText)
				Text(point)
					.foregroundStyle(BriefingStyle.bodyText)
					.fixedSize(horizontal: false, vertical: true)
			}
			.font(BriefingFont.detail)
		}
	}

	@ViewBuilder
	private func folded(_ summary: String) -> some View {
		Text(summary)
			.font(BriefingFont.detail)
			.foregroundStyle(BriefingStyle.bodyText)
			.lineLimit(isExpanded ? nil : 4)
		Button(isExpanded ? "Weniger" : "Mehr") {
			withAnimation(.smooth(duration: 0.3)) {
				isExpanded.toggle()
			}
		}
		.font(BriefingFont.tileTitle)
		.foregroundStyle(.white)
		.buttonStyle(.plain)
	}
}
