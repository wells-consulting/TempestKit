//
// TempestKit
// Copyright 2026 Wells Consulting. MIT licensed.
//

import Foundation

/// An `/observations/stn/{id}` response at `bucket=1440`, exactly as the API
/// sends it.
///
/// Each row is the station's local day as text (`2026-05-22`) followed by the
/// 33 numbers in `obs_st_ext`. The date can also arrive as an epoch, which is
/// why the first value is a mixed type.
struct StationDailySummariesResponseDTO: Decodable, Sendable {

    let status: ResponseStatusDTO?
    let rows: [[MixedValueDTO]]
    let obFields: [String]?

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        status = try container.decodeIfPresent(ResponseStatusDTO.self, forKey: .status)
        rows = try container.decodeIfPresent([[MixedValueDTO]].self, forKey: .rows) ?? []
        obFields = try container.decodeIfPresent([String].self, forKey: .obFields)
    }

    private enum CodingKeys: String, CodingKey {
        case status
        case rows = "obs"
        case obFields = "ob_fields"
    }
}
