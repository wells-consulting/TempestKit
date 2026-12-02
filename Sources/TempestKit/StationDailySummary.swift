//
// TempestKit
// Copyright 2026 Wells Consulting. MIT licensed.
//

import Foundation

/// One local day of a station's observations, summarized from midnight to
/// midnight in the station's time zone.
///
/// This is the API's `obs_st_ext` row, which a request at
/// `ObservationBucket.oneDay` returns. The averages and the highs and lows
/// are the API's, not ours. Metric: °C, m/s, MB, lux, W/m², mm.
public struct StationDailySummary: Hashable, Sendable {

    /// The station's local day this summary covers.
    public let day: DateComponents

    /// Average temperature, °C.
    public let temperature: Double?
    /// Highest temperature, °C.
    public let temperatureHigh: Double?
    /// Lowest temperature, °C.
    public let temperatureLow: Double?

    /// Average wind, m/s.
    public let windAverage: Double?
    /// Highest gust, m/s.
    public let windGust: Double?
    /// Lowest wind, m/s.
    public let windLull: Double?

    /// Strikes detected that day.
    public let lightningStrikeCount: Double?
    /// Average distance to those strikes, km.
    public let lightningStrikeAverageDistance: Double?

    /// Rain for the local day before RainCheck, mm.
    public let precipitation: Double?
    /// Rain for the local day after RainCheck, mm.
    public let precipitationFinal: Double?
    /// Minutes of rain before RainCheck.
    public let precipitationMinutes: Double?
    /// Minutes of rain after RainCheck.
    public let precipitationMinutesFinal: Double?
    /// What fell that day.
    public let precipitationType: PrecipitationType?
    /// Which RainCheck correction was applied to the rain total.
    public let precipitationAnalysis: PrecipitationAnalysis?

    /// How many observations went into this summary.
    public let recordCount: Double?

    /// Creates a day's summary from the values it describes.
    ///
    /// The client builds these from the JSON, so most apps don't call this
    /// directly.
    ///
    /// - Parameters:
    ///   - day: The station's local day.
    ///   - temperature: Average temperature, °C.
    ///   - temperatureHigh: Highest temperature, °C.
    ///   - temperatureLow: Lowest temperature, °C.
    ///   - windAverage: Average wind, m/s.
    ///   - windGust: Highest gust, m/s.
    ///   - windLull: Lowest wind, m/s.
    ///   - lightningStrikeCount: Strikes detected that day.
    ///   - lightningStrikeAverageDistance: Average distance to those strikes,
    ///     km.
    ///   - precipitation: Rain before RainCheck, mm.
    ///   - precipitationFinal: Rain after RainCheck, mm.
    ///   - precipitationMinutes: Minutes of rain before RainCheck.
    ///   - precipitationMinutesFinal: Minutes of rain after RainCheck.
    ///   - precipitationType: What fell that day.
    ///   - precipitationAnalysis: Which RainCheck correction was applied.
    ///   - recordCount: How many observations went into the summary.
    public init(
        day: DateComponents,
        temperature: Double? = nil,
        temperatureHigh: Double? = nil,
        temperatureLow: Double? = nil,
        windAverage: Double? = nil,
        windGust: Double? = nil,
        windLull: Double? = nil,
        lightningStrikeCount: Double? = nil,
        lightningStrikeAverageDistance: Double? = nil,
        precipitation: Double? = nil,
        precipitationFinal: Double? = nil,
        precipitationMinutes: Double? = nil,
        precipitationMinutesFinal: Double? = nil,
        precipitationType: PrecipitationType? = nil,
        precipitationAnalysis: PrecipitationAnalysis? = nil,
        recordCount: Double? = nil,
    ) {
        self.day = day
        self.temperature = temperature
        self.temperatureHigh = temperatureHigh
        self.temperatureLow = temperatureLow
        self.windAverage = windAverage
        self.windGust = windGust
        self.windLull = windLull
        self.lightningStrikeCount = lightningStrikeCount
        self.lightningStrikeAverageDistance = lightningStrikeAverageDistance
        self.precipitation = precipitation
        self.precipitationFinal = precipitationFinal
        self.precipitationMinutes = precipitationMinutes
        self.precipitationMinutesFinal = precipitationMinutesFinal
        self.precipitationType = precipitationType
        self.precipitationAnalysis = precipitationAnalysis
        self.recordCount = recordCount
    }
}
