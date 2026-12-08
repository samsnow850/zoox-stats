import Foundation

/// The smallest HTTP surface the client needs, so tests can fake Zoox's gateway.
struct HTTPRequest {
    var url: URL
    var method: String
    var headers: [String: String]
    var body: Data?
}

struct HTTPResponse {
    var status: Int
    var body: Data
}

typealias HTTPTransport = (HTTPRequest) async throws -> HTTPResponse

enum ZooxClient {
    nonisolated static let urlSessionTransport: HTTPTransport = { req in
        var r = URLRequest(url: req.url)
        r.httpMethod = req.method
        r.httpBody = req.body
        r.timeoutInterval = 30
        for (k, v) in req.headers { r.setValue(v, forHTTPHeaderField: k) }
        let (data, response) = try await URLSession.shared.data(for: r)
        return HTTPResponse(status: (response as? HTTPURLResponse)?.statusCode ?? 0, body: data)
    }

    // MARK: Response helpers

    enum Classification: String { case ok, unauthorized, blocked, noList = "no_list", error }

    /// A 403 with no JSON body means the request was stopped at Zoox's edge (not by their API),
    /// which is reported as "blocked" rather than "signed out".
    static func classify(status: Int, body: JSON?, hasList: Bool) -> Classification {
        if (200 ..< 300).contains(status) { return hasList ? .ok : .noList }
        if status == 401 { return .unauthorized }
        if status == 403 { return body == nil || body == .null ? .blocked : .unauthorized }
        return .error
    }

    /// Finds the list of trips in a response: a bare array, or the first array-valued key.
    static func extractList(_ body: JSON?) -> (items: [JSON]?, key: String?) {
        guard let body else { return (nil, nil) }
        if let items = body.arrayValue { return (items, "(root array)") }
        guard let entries = body.objectEntries else { return (nil, nil) }
        for k in ["items", "rides", "trips", "data", "results"] {
            if let v = body[k]?.arrayValue { return (v, k) }
        }
        for e in entries {
            if let v = e.value.arrayValue { return (v, e.key) }
        }
        return (nil, nil)
    }

    static func extractTotal(_ body: JSON?) -> Int? {
        guard let body, body.isObject else { return nil }
        func read(_ h: JSON, _ keys: [String]) -> Int? {
            for k in keys {
                if let n = h[k]?.numberValue, n.isFinite { return Int(n) }
            }
            return nil
        }
        // Metadata blocks are authoritative. A bare root-level `count` is usually "items in this
        // page", not the grand total, so it is deliberately not used.
        for k in ["metaData", "meta", "pagination"] {
            if let holder = body[k], holder.isObject, let n = read(holder, ["totalCount", "total", "totalItems", "count"]) { return n }
        }
        return read(body, ["totalCount", "total", "totalItems"])
    }

    /// Pulls a short human-readable message out of an error response, if there is one.
    static func apiErrorText(json: JSON?, text: String) -> String? {
        func fromObject(_ o: JSON, _ depth: Int) -> String? {
            for k in ["message", "error_description", "detail", "details", "title", "reason", "error"] {
                if case let .string(s)? = o[k] {
                    let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty { return t }
                }
                if let v = o[k], v.isObject, depth < 3, let inner = fromObject(v, depth + 1) { return inner }
            }
            if let errs = o["errors"]?.arrayValue, let first = errs.first {
                if case let .string(s) = first {
                    let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty { return t }
                }
                if first.isObject, depth < 3 { return fromObject(first, depth + 1) }
            }
            return nil
        }
        var found: String?
        if let json, json.isObject { found = fromObject(json, 0) }
        if found == nil {
            let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty, !t.hasPrefix("<"), !t.hasPrefix("{"), !t.hasPrefix("[") { found = t }
        }
        return found.map { String($0.prefix(200)) }
    }

    // MARK: Tokens

    /// Exchanges the Firebase refresh token for a fresh ID token.
    static func refresh(_ tokens: ZooxTokens, transport: HTTPTransport = urlSessionTransport, now: Date = Date()) async throws -> ZooxTokens {
        var comps = URLComponents(string: ZooxConfig.tokenURL)!
        comps.queryItems = [URLQueryItem(name: "key", value: ZooxConfig.apiKey)]
        var form = URLComponents()
        form.queryItems = [URLQueryItem(name: "grant_type", value: "refresh_token"), URLQueryItem(name: "refresh_token", value: tokens.refreshToken)]
        let body = (form.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)

        let res: HTTPResponse
        do {
            res = try await transport(HTTPRequest(
                url: comps.url!,
                method: "POST",
                headers: ["content-type": "application/x-www-form-urlencoded", "user-agent": ZooxConfig.userAgent],
                body: body
            ))
        } catch {
            throw ZooxError.api("Network error while refreshing your Zoox sign-in.", status: nil)
        }
        let json = try? JSON.parse(data: res.body)
        if res.status == 400 || res.status == 401 { throw ZooxError.expired }
        guard (200 ..< 300).contains(res.status), let json, json.isObject else {
            throw ZooxError.api("Zoox token refresh failed (HTTP \(res.status))", status: res.status)
        }
        guard case let .string(idToken)? = json["id_token"], !idToken.isEmpty else {
            throw ZooxError.api("Zoox sign-in returned an unreadable response.", status: res.status)
        }
        let refreshToken = json["refresh_token"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 } ?? tokens.refreshToken
        let expiresIn = TripParser.toNumber(json["expires_in"]).flatMap { $0 > 0 ? $0 : nil } ?? 3600
        return ZooxTokens(accessToken: idToken, refreshToken: refreshToken, expiresAt: now.addingTimeInterval(expiresIn), phoneNumber: tokens.phoneNumber)
    }

    static let expirySkew: TimeInterval = 60

    /// Returns a valid ID token, refreshing (and saving) it when it is missing, stale or forced.
    static func accessToken(
        load: () throws -> ZooxTokens?,
        save: (ZooxTokens) throws -> Void,
        force: Bool = false,
        transport: HTTPTransport = urlSessionTransport,
        now: Date = Date()
    ) async throws -> String {
        guard let tokens = try load() else { throw ZooxError.loginRequired("Connect your Zoox account first.") }
        if !force, tokens.expiresAt.addingTimeInterval(-expirySkew) > now { return tokens.accessToken }
        let fresh = try await refresh(tokens, transport: transport, now: now)
        try save(fresh)
        return fresh.accessToken
    }

    nonisolated static func newSessionId() -> String { UUID().uuidString.lowercased() }

    // MARK: Trips

    /// One line of the on-device request log shown on the Diagnostics screen.
    struct RequestLogEntry: Identifiable {
        let id = UUID()
        var at: Date
        /// Path and query only; never includes tokens.
        var path: String
        var httpStatus: Int?
        var result: String
        /// First part of the response body, for debugging. Stays on the device.
        var bodyExcerpt: String
        var items: Int?
        var total: Int?
    }

    struct SyncProgress { var fetched: Int; var total: Int? }

    /// Zoox's gateway answers HTTP 400 to page sizes it doesn't like. The mobile app uses 20, so
    /// that is the default; if the very first request is rejected with a 400 the client steps down
    /// to smaller sizes, and finally tries the bare endpoint with no paging parameters.
    nonisolated static let defaultPageSize = 20
    static let pageSizeFallbacks = [10, 5]
    nonisolated static let defaultMaxPages = 150

    private struct PageResult {
        var status: Classification
        var items: [JSON]?
        var total: Int?
        var httpStatus: Int
        var errorText: String?
    }

    private static func requestPage(token: String, sessionId: String, limit: Int?, offset: Int, transport: HTTPTransport, log: (RequestLogEntry) -> Void) async throws -> PageResult {
        let path = ZooxConfig.tripsPath + (limit.map { "?limit=\($0)&offset=\(offset)" } ?? "")
        let at = Date()
        let res: HTTPResponse
        do {
            res = try await transport(HTTPRequest(
                url: URL(string: ZooxConfig.apiBase + path)!,
                method: "GET",
                headers: [
                    "accept": "application/json",
                    "authorization": "Bearer \(token)",
                    "user-agent": ZooxConfig.userAgent,
                    "x-session-id": sessionId,
                ],
                body: nil
            ))
        } catch {
            log(RequestLogEntry(at: at, path: path, httpStatus: nil, result: "network_error", bodyExcerpt: ""))
            throw ZooxError.api("Could not reach Zoox. Check your connection and try again.", status: nil)
        }
        let text = String(decoding: res.body, as: UTF8.self)
        let json = text.isEmpty ? nil : try? JSON.parse(text)
        let items = extractList(json).items
        let status = classify(status: res.status, body: json, hasList: items != nil)
        let total = extractTotal(json)
        log(RequestLogEntry(at: at, path: path, httpStatus: res.status, result: status.rawValue, bodyExcerpt: String(text.prefix(400)), items: items?.count, total: total))
        return PageResult(
            status: status,
            items: status == .ok ? items : nil,
            total: total,
            httpStatus: res.status,
            errorText: status == .ok ? nil : apiErrorText(json: json, text: text)
        )
    }

    private static func describeFailure(_ httpStatus: Int, _ errorText: String?) -> String {
        let base = httpStatus == 400 ? "Zoox rejected the ride request (HTTP 400)" : "Zoox returned HTTP \(httpStatus) while loading rides"
        return errorText.map { "\(base): \($0)" } ?? base
    }

    /// Downloads the whole trip history using the same paging rules as the Zoox app: request page
    /// after page (offset = page × size) until a page is empty, adds nothing new, or is shorter than
    /// the page size. The "total" in the response is informational only.
    ///
    /// `getToken(true)` must return a freshly refreshed token.
    static func fetchAllTrips(
        getToken: (Bool) async throws -> String,
        sessionId: String = newSessionId(),
        transport: HTTPTransport = urlSessionTransport,
        pageSize: Int = defaultPageSize,
        maxPages: Int = defaultMaxPages,
        onProgress: (SyncProgress) -> Void = { _ in },
        onRequest: (RequestLogEntry) -> Void = { _ in }
    ) async throws -> [JSON] {
        // Page sizes to try, in order; nil means "no paging parameters at all".
        let attempts: [Int?] = [pageSize] + pageSizeFallbacks.filter { $0 < pageSize } + [nil]

        var all: [JSON] = []
        var seen = Set<String>()
        var offset = 0
        var pageIndex = 0
        var total: Int?
        var attemptIdx = 0
        var token = try await getToken(false)
        var refreshedThisPage = false
        var pageNo = 0

        while pageNo < maxPages {
            let size = attempts[attemptIdx]
            let page = try await requestPage(token: token, sessionId: sessionId, limit: size, offset: offset, transport: transport, log: onRequest)

            switch page.status {
            case .unauthorized:
                if refreshedThisPage { throw ZooxError.expired }
                token = try await getToken(true)
                refreshedThisPage = true
                continue
            case .blocked:
                throw ZooxError.blocked
            case .noList:
                throw ZooxError.api("Zoox returned an incomplete ride history.", status: page.httpStatus)
            case .error:
                // A 400 on the very first request usually means the page size is wrong: try the next one.
                if page.httpStatus == 400, offset == 0, pageNo == 0, attemptIdx < attempts.count - 1 {
                    attemptIdx += 1
                    continue
                }
                throw ZooxError.api(describeFailure(page.httpStatus, page.errorText), status: page.httpStatus)
            case .ok:
                break
            }
            guard let items = page.items else { throw ZooxError.api(describeFailure(page.httpStatus, page.errorText), status: page.httpStatus) }

            refreshedThisPage = false
            pageNo += 1
            if let t = page.total { total = t }

            var added = 0
            for item in items {
                // Exact-duplicate detection only: trip ids are not guaranteed unique across shapes.
                let key = item.serialized
                if seen.insert(key).inserted {
                    all.append(item)
                    added += 1
                }
            }
            // Like the Zoox app: the next page starts at pageIndex × pageSize.
            pageIndex += 1
            offset = size == nil ? offset + items.count : pageIndex * size!
            if !items.isEmpty { onProgress(SyncProgress(fetched: all.count, total: total)) }

            // Stopping rules, copied from the Zoox app. The total Zoox reports is deliberately NOT
            // used: it has been observed to equal the size of the first page.
            if items.isEmpty || added == 0 { break }
            if size == nil || items.count < size! { break }
        }
        return all
    }
}
