import Foundation

struct ImportError: LocalizedError, Equatable {
    var message: String
    var errorDescription: String? { message }
}

enum RideImport {
    /// Minimal RFC 4180-style CSV parser (quoted fields, escaped quotes, CRLF).
    static func parseCSV(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var chars = Array(text)
        if chars.first == "\u{FEFF}" { chars.removeFirst() }
        var i = 0
        func endRow() {
            row.append(field)
            field = ""
            if row.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) { rows.append(row) }
            row = []
        }
        while i < chars.count {
            let c = chars[i]
            if inQuotes {
                if c == "\"" {
                    if i + 1 < chars.count, chars[i + 1] == "\"" {
                        field.append("\"")
                        i += 1
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.append(c)
                }
            } else if c == "\"" {
                inQuotes = true
            } else if c == "," {
                row.append(field)
                field = ""
            } else if c == "\n" || c == "\r" || c == "\r\n" {
                // Swift treats "\r\n" as a single Character.
                endRow()
            } else {
                field.append(c)
            }
            i += 1
        }
        endRow()
        return rows
    }

    private static func normaliseHeader(_ h: String) -> String {
        h.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: #"[\s-]+"#, with: "_", options: .regularExpression)
    }

    private static func csvToObjects(_ text: String) -> [JSON] {
        let rows = parseCSV(text)
        guard rows.count >= 2 else { return [] }
        // Translate the spreadsheet labels used by Zoox Stats into trip parser keys.
        let aliases = ["drop_off": "dropoff", "fare_(usd)": "fare", "vehicle": "vehicle_name",
                       "dropoff_time": "drop_off_time"]
        let headers = rows[0].map { normaliseHeader($0) }.map { aliases[$0] ?? $0 }
        let precise = headers.contains("pickup_time") && headers.contains("drop_off_time")
        return rows.dropFirst().map { r in
            var entries: [(key: String, value: JSON)] = []
            for (i, h) in headers.enumerated() {
                // The displayed clock times omit the date and time zone.
                if precise && (h == "start_time" || h == "end_time") { continue }
                let v = (i < r.count ? r[i] : "").trimmingCharacters(in: .whitespaces)
                if !h.isEmpty, !v.isEmpty, !entries.contains(where: { $0.key == h }) { entries.append((h, .string(v))) }
            }
            if !precise, let day = entries.first(where: { $0.key == "date" })?.value.stringValue {
                for index in entries.indices where ["start_time", "end_time"].contains(entries[index].key) {
                    guard let time = entries[index].value.stringValue, !time.contains("-"),
                          !time.contains("/"), time.contains(":") else { continue }
                    entries[index].value = .string(day + " " + time.replacingOccurrences(of: "\u{202F}", with: " "))
                }
            }
            return .object(entries)
        }
    }

    /// Turns the text of an imported file into rides. Accepts JSON (a list of trips, or an object
    /// containing one) or CSV with a header row. Both go through the same field-alias parser as
    /// live Zoox data.
    static func parse(_ text: String) throws -> [Ride] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ImportError(message: "That file is empty.") }

        let raw: [JSON]
        if trimmed.hasPrefix("[") || trimmed.hasPrefix("{") {
            guard let json = try? JSON.parse(trimmed) else { throw ImportError(message: "That file isn't valid JSON.") }
            raw = ZooxClient.extractList(json).items ?? (json.isObject ? [json] : [])
        } else {
            raw = csvToObjects(trimmed)
        }

        let rides = TripParser.parseTrips(raw)
        if rides.isEmpty {
            throw ImportError(message: "No rides found in that file. A CSV needs a header row with columns like start_time, miles, fare, pickup and dropoff.")
        }
        return rides
    }
}
