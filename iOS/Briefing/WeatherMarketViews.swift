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

/// Compact Vienna weather card: now, then the next days.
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
						.font(.subheadline.weight(.semibold))
						.foregroundStyle(BriefingStyle.secondaryText)
					Text(WeatherStyle.degrees(weather.temperature))
						.font(.system(size: 38, weight: .semibold))
						.foregroundStyle(.white)
				}
				Spacer(minLength: 8)
				VStack(alignment: .trailing, spacing: 3) {
					Text(WeatherStyle.text(for: weather.code))
						.font(.subheadline.weight(.semibold))
						.foregroundStyle(.white)
					if let today = weather.days.first {
						Text("H: \(WeatherStyle.degrees(today.high))  T: \(WeatherStyle.degrees(today.low))")
							.font(.footnote)
							.foregroundStyle(BriefingStyle.secondaryText)
					}
					if let feelsLike = weather.feelsLike {
						Text("Gefühlt \(WeatherStyle.degrees(feelsLike))")
							.font(.footnote)
							.foregroundStyle(BriefingStyle.secondaryText)
					}
				}
			}

			Divider()
				.overlay(Color(white: 0.22))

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
							.font(.subheadline.weight(.semibold))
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
		.background(
			LinearGradient(colors: [Color(red: 0.11, green: 0.16, blue: 0.27), BriefingStyle.card],
						   startPoint: .topLeading, endPoint: .bottomTrailing)
		)
		.clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
	}
}

/// Market list in the style of Apple Stocks (name, day curve, price and change) plus the AI explanation.
struct MarketsCard: View {
	let quotes: [MarketQuote]
	let brief: MarketBrief?
	let summary: String?

	var body: some View {
		VStack(alignment: .leading, spacing: 0) {
			ForEach(Array(quotes.enumerated()), id: \.element.id) { index, quote in
				if index > 0 {
					Divider()
						.overlay(Color(white: 0.2))
				}
				QuoteRow(quote: quote)
			}

			if let brief, !brief.headline.isEmpty || !brief.points.isEmpty {
				MarketBriefView(brief: brief)
					.padding(.top, 18)
			} else if let summary, !summary.isEmpty {
				MarketBriefView(brief: MarketBrief(headline: "", points: [summary]))
					.padding(.top, 18)
			}

			Text("Kurse verzögert · keine Anlageberatung")
				.font(.caption2)
				.foregroundStyle(BriefingStyle.secondaryText)
				.padding(.top, 14)
		}
		.padding(16)
		.background(BriefingStyle.card)
		.clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
	}
}

private struct QuoteRow: View {
	let quote: MarketQuote

	private static let locale = Locale(identifier: "de_AT")

	private var tint: Color {
		quote.changePct >= 0 ? Color(red: 0.2, green: 0.78, blue: 0.35) : Color(red: 1.0, green: 0.27, blue: 0.23)
	}

	var body: some View {
		HStack(spacing: 12) {
			Text(quote.name)
				.font(.body.weight(.semibold))
				.foregroundStyle(.white)
				.lineLimit(1)
				.minimumScaleFactor(0.8)
				.frame(maxWidth: .infinity, alignment: .leading)

			Sparkline(points: quote.points ?? [], baseline: quote.previousClose, color: tint)
				.frame(width: 76, height: 30)

			VStack(alignment: .trailing, spacing: 4) {
				Text(quote.price.formatted(.number.precision(.fractionLength(quote.price < 10 ? 4 : 2)).locale(Self.locale)))
					.font(.subheadline.weight(.semibold).monospacedDigit())
					.foregroundStyle(.white)
					.lineLimit(1)
				Text((quote.changePct / 100).formatted(.percent.precision(.fractionLength(2)).sign(strategy: .always()).locale(Self.locale)))
					.font(.caption.weight(.bold).monospacedDigit())
					.foregroundStyle(.white)
					.frame(minWidth: 64, alignment: .trailing)
					.padding(.horizontal, 6)
					.padding(.vertical, 3)
					.background(tint, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
			}
			.frame(width: 104, alignment: .trailing)
		}
		.padding(.vertical, 10)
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

/// Bold headline plus short points instead of one long paragraph.
private struct MarketBriefView: View {
	let brief: MarketBrief

	var body: some View {
		VStack(alignment: .leading, spacing: 10) {
			HStack(spacing: 8) {
				Image(systemName: "sparkles")
				Text("Was an den Märkten passiert")
					.textCase(.uppercase)
			}
			.font(.footnote.weight(.bold))
			.foregroundStyle(BriefingTopic.wirtschaft.tint)

			if !brief.headline.isEmpty {
				Text(brief.headline)
					.font(.headline)
					.foregroundStyle(.white)
					.fixedSize(horizontal: false, vertical: true)
			}

			VStack(alignment: .leading, spacing: 8) {
				ForEach(brief.points, id: \.self) { point in
					HStack(alignment: .firstTextBaseline, spacing: 10) {
						Circle()
							.fill(BriefingTopic.wirtschaft.tint)
							.frame(width: 6, height: 6)
							.alignmentGuide(.firstTextBaseline) { dimensions in
								dimensions[.bottom] - 1
							}
						Text(point)
							.font(.subheadline)
							.foregroundStyle(Color(white: 0.85))
							.fixedSize(horizontal: false, vertical: true)
					}
				}
			}
		}
	}
}
