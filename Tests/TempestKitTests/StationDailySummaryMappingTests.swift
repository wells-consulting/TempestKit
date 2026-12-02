//
// TempestKit
// Copyright 2026 Wells Consulting. MIT licensed.
//

import Foundation
import Testing

@testable import TempestKit

/// The one-day bucket's `obs_st_ext` row, in the documented order.
struct StationDailySummaryMappingTests {

    /// A real row: 2020-05-22, then the 33 numbers.
    private static let row: [MixedValueDTO] = [
        .text("2020-05-22"),
        .number(1016.4), .number(1018.2), .number(1015.6),
        .number(18.9), .number(20.1), .number(17.4),
        .number(94), .number(98), .number(87),
        .number(6_954), .number(28_023), .number(0),
        .number(0.4), .number(1.74), .number(0),
        .number(58), .number(234), .number(0),
        .number(0.49), .number(4.16), .number(0),
        .number(299), .number(3), .number(0),
        .number(0), .number(528), .number(2.56),
        .number(0.192_568), .number(nil), .number(18), .number(nil),
        .number(1), .number(0),
    ]

    @Test("A day's summary maps the documented order")
    func mapping() throws {
        let summary = try #require(StationDailySummary(row: Self.row))

        #expect(summary.day == DateComponents(year: 2020, month: 5, day: 22))
        #expect(summary.temperature == 18.9)
        #expect(summary.temperatureHigh == 20.1)
        #expect(summary.temperatureLow == 17.4)
        #expect(summary.windAverage == 0.49)
        #expect(summary.windGust == 4.16)
        #expect(summary.windLull == 0)
        #expect(summary.lightningStrikeCount == 0)
        #expect(summary.precipitation == 0.192_568)
        #expect(summary.precipitationFinal == nil)
        #expect(summary.precipitationMinutes == 18)
        #expect(summary.precipitationMinutesFinal == nil)
        #expect(summary.precipitationType == .rain)
        #expect(summary.recordCount == 528)
    }

    @Test("An epoch day is read as a UTC day")
    func epochDay() throws {
        var row = Self.row
        row[0] = .number(1_590_105_600)  // 2020-05-22T00:00:00Z

        let summary = try #require(StationDailySummary(row: row))

        #expect(summary.day == DateComponents(year: 2020, month: 5, day: 22))
    }

    @Test("A row that isn't the daily shape is dropped")
    func shortRow() {
        #expect(StationDailySummary(row: Array(Self.row.prefix(22))) == nil)
        #expect(StationDailySummary(row: [.text("not a day")]) == nil)
    }
}
