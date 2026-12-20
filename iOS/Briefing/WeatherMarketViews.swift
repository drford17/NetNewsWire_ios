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

/// Market tiles (two per row) plus the AI explanation of what is moving and why.
struct MarketsCard: View {
	let quotes: [MarketQuote]
	let summary: String?

	private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

	var body: some View {
		VStack(alignment: .leading, spacing: 14) {
			LazyVGrid(columns: columns, spacing: 10) {
				ForEach(quotes) { quote in
					QuoteTile(quote: quote)
				}
			}

			if let summary, !summary.isEmpty {
				VStack(alignment: .leading, spacing: 8) {
					HStack(spacing: 8) {
						Image(systemName: "sparkles")
						Text("Was an den Märkten passiert")
					}
					.font(.footnote.weight(.bold))
					.foregroundStyle(BriefingTopic.wirtschaft.tint)
					Text(summary)
						.font(.callout)
						.lineSpacing(3)
						.foregroundStyle(Color(white: 0.9))
						.fixedSize(horizontal: false, vertical: true)
				}
				.padding(.top, 2)
			}

			Text("Kurse verzögert · keine Anlageberatung")
				.font(.caption2)
				.foregroundStyle(BriefingStyle.secondaryText)
		}
		.padding(16)
		.background(BriefingStyle.card)
		.clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
	}
}

private struct QuoteTile: View {
	let quote: MarketQuote

	private var isUp: Bool {
		quote.changePct >= 0
	}

	var body: some View {
		VStack(alignment: .leading, spacing: 4) {
			Text(quote.name)
				.font(.footnote.weight(.semibold))
				.foregroundStyle(.white)
				.lineLimit(1)
			Text(quote.price.formatted(.number.precision(.fractionLength(quote.price < 10 ? 4 : 2)).locale(Locale(identifier: "de_AT"))))
				.font(.subheadline.monospacedDigit())
				.foregroundStyle(Color(white: 0.85))
				.lineLimit(1)
				.minimumScaleFactor(0.8)
			Text((quote.changePct / 100).formatted(.percent.precision(.fractionLength(2)).sign(strategy: .always()).locale(Locale(identifier: "de_AT"))))
				.font(.footnote.weight(.semibold).monospacedDigit())
				.padding(.horizontal, 7)
				.padding(.vertical, 2)
				.background((isUp ? Color.green : Color.red).opacity(0.85), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
				.foregroundStyle(.white)
		}
		.frame(maxWidth: .infinity, alignment: .leading)
		.padding(10)
		.background(BriefingStyle.cardRaised.opacity(0.6))
		.clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
	}
}
