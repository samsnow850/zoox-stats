import Foundation
import Testing
@testable import ZooxCore

/// Mutable state shared with fake transports.
final class Box<T>: @unchecked Sendable {
    var value: T
    init(_ value: T) { self.value = value }
}

private func respond(_ json: String, _ status: Int = 200) -> HTTPResponse { HTTPResponse(status: status, body: Data(json.utf8)) }

private func tokens(accessToken: String = "old", expiresAt: Date = Date(timeIntervalSince1970: 0)) -> ZooxTokens {
    ZooxTokens(accessToken: accessToken, refreshToken: "rt", expiresAt: expiresAt, phoneNumber: "+15555550100")
}

private func query(_ url: URL, _ name: String) -> Int? {
    URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == name }?.value.flatMap(Int.init)
}

private func tripsJSON(_ n: Int, from: Int = 0) -> [String] { (0 ..< n).map { #"{"id":"t\#(from + $0)"}"# } }

private func page(_ all: [String], _ url: URL, wrap: (String) -> String = { $0 }) -> HTTPResponse {
    let offset = query(url, "offset") ?? 0
    let limit = query(url, "limit") ?? all.count
    let slice = all.dropFirst(offset).prefix(limit)
    return respond(wrap("[" + slice.joined(separator: ",") + "]"))
}

private let token: (Bool) async throws -> String = { _ in "t" }

private func expectError(_ expected: (ZooxError) -> Bool, _ body: () async throws -> Void) async {
    do {
        try await body()
        Issue.record("expected an error")
    } catch let e as ZooxError {
        #expect(expected(e), "unexpected error \(e)")
    } catch {
        Issue.record("unexpected error type \(error)")
    }
}

private func isLogin(_ e: ZooxError) -> Bool { if case .loginRequired = e { return true } else { return false } }
private func isAPI(_ e: ZooxError) -> Bool { if case .api = e { return true } else { return false } }

@Suite struct ResponseHelperTests {
    @Test func classifiesStatuses() {
        #expect(ZooxClient.classify(status: 200, body: j("{}"), hasList: true) == .ok)
        #expect(ZooxClient.classify(status: 200, body: j("{}"), hasList: false) == .noList)
        #expect(ZooxClient.classify(status: 401, body: j(#"{"error":"x"}"#), hasList: false) == .unauthorized)
        #expect(ZooxClient.classify(status: 403, body: nil, hasList: false) == .blocked)
        #expect(ZooxClient.classify(status: 403, body: j(#"{"error":"forbidden"}"#), hasList: false) == .unauthorized)
        #expect(ZooxClient.classify(status: 500, body: nil, hasList: false) == .error)
    }

    @Test func findsListsInSeveralShapes() {
        #expect(ZooxClient.extractList(j("[1,2]")).key == "(root array)")
        #expect(ZooxClient.extractList(j(#"{"trips":[1]}"#)).key == "trips")
        #expect(ZooxClient.extractList(j(#"{"weird":[1],"other":"x"}"#)).key == "weird")
        #expect(ZooxClient.extractList(j(#"{"nothing":1}"#)).items == nil)
        #expect(ZooxClient.extractList(nil).items == nil)
    }

    @Test func findsTotalsAtRootOrInMeta() {
        #expect(ZooxClient.extractTotal(j(#"{"totalCount":9}"#)) == 9)
        #expect(ZooxClient.extractTotal(j(#"{"metaData":{"totalCount":4}}"#)) == 4)
        #expect(ZooxClient.extractTotal(j(#"{"meta":{"total":3}}"#)) == 3)
        #expect(ZooxClient.extractTotal(j(#"{"count":20}"#)) == nil)
        #expect(ZooxClient.extractTotal(j(#"{"total":20,"metaData":{"totalCount":300}}"#)) == 300)
        #expect(ZooxClient.extractTotal(j(#"{"metaData":{"count":30}}"#)) == 30)
        #expect(ZooxClient.extractTotal(j("{}")) == nil)
        #expect(ZooxClient.extractTotal(j("[]")) == nil)
    }

    @Test func findsErrorMessages() {
        #expect(ZooxClient.apiErrorText(json: j(#"{"message":"bad limit"}"#), text: "") == "bad limit")
        #expect(ZooxClient.apiErrorText(json: j(#"{"error":{"message":"nested"}}"#), text: "") == "nested")
        #expect(ZooxClient.apiErrorText(json: j(#"{"errors":[{"message":"first"}]}"#), text: "") == "first")
        #expect(ZooxClient.apiErrorText(json: j(#"{"errors":["plain"]}"#), text: "") == "plain")
        #expect(ZooxClient.apiErrorText(json: nil, text: "Bad Request: limit") == "Bad Request: limit")
        #expect(ZooxClient.apiErrorText(json: nil, text: "<html>nope</html>") == nil)
        #expect(ZooxClient.apiErrorText(json: nil, text: "") == nil)
        #expect(ZooxClient.apiErrorText(json: .object([("message", .string(String(repeating: "x", count: 500)))]), text: "")?.count == 200)
    }
}

@Suite struct TokenTests {
    @Test func postsFormEncodedRefreshAndReadsTokens() async throws {
        let calls = Box<[HTTPRequest]>([])
        let fresh = try await ZooxClient.refresh(tokens(), transport: { req in
            calls.value.append(req)
            return respond(#"{"id_token":"new","refresh_token":"rt2","expires_in":"1800"}"#)
        }, now: Date(timeIntervalSince1970: 1))
        #expect(fresh.accessToken == "new")
        #expect(fresh.refreshToken == "rt2")
        #expect(fresh.expiresAt == Date(timeIntervalSince1970: 1 + 1800))
        #expect(fresh.phoneNumber == "+15555550100")
        #expect(calls.value.count == 1)
        #expect(calls.value[0].url.absoluteString.hasPrefix("https://securetoken.googleapis.com/v1/token?key="))
        #expect(calls.value[0].method == "POST")
        #expect(String(decoding: calls.value[0].body ?? Data(), as: UTF8.self) == "grant_type=refresh_token&refresh_token=rt")
    }

    @Test func defaultsLifetimeAndKeepsRefreshToken() async throws {
        let fresh = try await ZooxClient.refresh(tokens(), transport: { _ in respond(#"{"id_token":"new"}"#) }, now: Date(timeIntervalSince1970: 0))
        #expect(fresh.expiresAt == Date(timeIntervalSince1970: 3600))
        #expect(fresh.refreshToken == "rt")
    }

    @Test func loginRequiredOn400And401() async {
        for status in [400, 401] {
            await expectError(isLogin) { _ = try await ZooxClient.refresh(tokens(), transport: { _ in respond(#"{"error":{}}"#, status) }) }
        }
    }

    @Test func otherFailuresAreAPIErrors() async {
        await expectError(isAPI) { _ = try await ZooxClient.refresh(tokens(), transport: { _ in respond("{}", 500) }) }
        await expectError(isAPI) { _ = try await ZooxClient.refresh(tokens(), transport: { _ in throw URLError(.notConnectedToInternet) }) }
        await expectError({ $0.errorDescription?.contains("unreadable") == true }) {
            _ = try await ZooxClient.refresh(tokens(), transport: { _ in respond(#"{"nope":true}"#) })
        }
    }

    @Test func returnsValidTokenWithoutNetwork() async throws {
        let t = try await ZooxClient.accessToken(
            load: { tokens(accessToken: "good", expiresAt: Date(timeIntervalSince1970: 600)) },
            save: { _ in Issue.record("should not save") },
            transport: { _ in Issue.record("should not be called"); throw URLError(.badURL) },
            now: Date(timeIntervalSince1970: 0)
        )
        #expect(t == "good")
    }

    @Test func refreshesAndSavesExpiredToken() async throws {
        let saved = Box<ZooxTokens?>(nil)
        let t = try await ZooxClient.accessToken(
            load: { tokens(expiresAt: Date(timeIntervalSince1970: 0.1)) },
            save: { saved.value = $0 },
            transport: { _ in respond(#"{"id_token":"fresh","refresh_token":"rt9","expires_in":3600}"#) },
            now: Date(timeIntervalSince1970: 0.1)
        )
        #expect(t == "fresh")
        #expect(saved.value?.accessToken == "fresh")
        #expect(saved.value?.refreshToken == "rt9")
    }

    @Test func refreshesWhenForced() async throws {
        let t = try await ZooxClient.accessToken(
            load: { tokens(accessToken: "good", expiresAt: Date(timeIntervalSince1970: 600)) },
            save: { _ in },
            force: true,
            transport: { _ in respond(#"{"id_token":"forced"}"#) },
            now: Date(timeIntervalSince1970: 0)
        )
        #expect(t == "forced")
    }

    @Test func requiresStoredSession() async {
        await expectError(isLogin) { _ = try await ZooxClient.accessToken(load: { nil }, save: { _ in }) }
    }
}

@Suite struct FetchAllTripsTests {
    @Test func pagesWithOffsetPageTimesSize() async throws {
        let all = tripsJSON(45)
        let offsets = Box<[Int]>([])
        let result = try await ZooxClient.fetchAllTrips(getToken: token, transport: { req in
            offsets.value.append(query(req.url, "offset") ?? -1)
            return page(all, req.url) { #"{"items":\#($0),"metaData":{"totalCount":45}}"# }
        })
        #expect(result.count == 45)
        #expect(offsets.value == [0, 20, 40])
    }

    @Test func pageCountIsNotTheGrandTotal() async throws {
        let all = tripsJSON(65)
        let withMeta = try await ZooxClient.fetchAllTrips(getToken: token, transport: { req in
            page(all, req.url) { #"{"items":\#($0),"count":20,"metaData":{"totalCount":65}}"# }
        })
        #expect(withMeta.count == 65)
        let noMeta = try await ZooxClient.fetchAllTrips(getToken: token, transport: { req in
            page(all, req.url) { #"{"items":\#($0),"count":20}"# }
        })
        #expect(noMeta.count == 65)
    }

    @Test func keepsRepeatedIdsWithDifferentContents() async throws {
        let result = try await ZooxClient.fetchAllTrips(getToken: token, transport: { req in
            query(req.url, "offset") == 0 ? respond(#"[{"id":"same","n":1},{"id":"same","n":2}]"#) : respond("[]")
        })
        #expect(result.count == 2)
    }

    @Test func stopsOnEmptyPage() async throws {
        let all = tripsJSON(3)
        #expect(try await ZooxClient.fetchAllTrips(getToken: token, transport: { page(all, $0.url) }).count == 3)
    }

    @Test func ignoresTotalEqualToFirstPage() async throws {
        let all = tripsJSON(65)
        let result = try await ZooxClient.fetchAllTrips(getToken: token, transport: { req in
            page(all, req.url) { #"{"items":\#($0),"metaData":{"totalCount":20}}"# }
        })
        #expect(result.count == 65)
    }

    @Test func stopsAtShortPage() async throws {
        let all = tripsJSON(25)
        let offsets = Box<[Int]>([])
        let result = try await ZooxClient.fetchAllTrips(getToken: token, transport: { req in
            offsets.value.append(query(req.url, "offset") ?? -1)
            return page(all, req.url)
        })
        #expect(result.count == 25)
        #expect(offsets.value == [0, 20])
    }

    @Test func asksOnceMoreAfterFullPage() async throws {
        let all = tripsJSON(20)
        let offsets = Box<[Int]>([])
        let result = try await ZooxClient.fetchAllTrips(getToken: token, transport: { req in
            offsets.value.append(query(req.url, "offset") ?? -1)
            return page(all, req.url)
        })
        #expect(result.count == 20)
        #expect(offsets.value == [0, 20])
    }

    @Test func stopsWhenPageAddsNothingNew() async throws {
        let calls = Box(0)
        let result = try await ZooxClient.fetchAllTrips(getToken: token, transport: { _ in
            calls.value += 1
            return respond(#"{"trips":[\#(tripsJSON(2).joined(separator: ","))]}"#)
        }, pageSize: 2)
        #expect(result.count == 2)
        #expect(calls.value == 2)
    }

    @Test func sendsBearerSessionAndUserAgent() async throws {
        let headers = Box<[String: String]>([:])
        _ = try await ZooxClient.fetchAllTrips(getToken: { _ in "abc" }, sessionId: "sess-1", transport: { req in
            headers.value = req.headers
            return respond("[]")
        })
        #expect(headers.value["authorization"] == "Bearer abc")
        #expect(headers.value["x-session-id"] == "sess-1")
        #expect(headers.value["user-agent"]?.contains("ZooxStats") == true)
    }

    @Test func refreshesOnceOn401AndRetries() async throws {
        let forced = Box<[Bool]>([])
        let first = Box(true)
        let result = try await ZooxClient.fetchAllTrips(getToken: { force in
            forced.value.append(force)
            return "t"
        }, transport: { _ in
            if first.value {
                first.value = false
                return respond(#"{"error":"expired"}"#, 401)
            }
            return respond("[]")
        })
        #expect(result.isEmpty)
        #expect(forced.value == [false, true])
    }

    @Test func persistent401NeedsLogin() async {
        await expectError(isLogin) { _ = try await ZooxClient.fetchAllTrips(getToken: token, transport: { _ in respond(#"{"error":"nope"}"#, 401) }) }
    }

    @Test func bodiless403IsBlocked() async {
        await expectError({ $0 == .blocked }) { _ = try await ZooxClient.fetchAllTrips(getToken: token, transport: { _ in respond("", 403) }) }
    }

    @Test func okWithoutListIsIncomplete() async {
        await expectError({ $0.errorDescription?.contains("incomplete") == true }) {
            _ = try await ZooxClient.fetchAllTrips(getToken: token, transport: { _ in respond(#"{"hello":"world"}"#) })
        }
    }

    @Test func serverErrorsAndNetworkFailures() async {
        await expectError(isAPI) { _ = try await ZooxClient.fetchAllTrips(getToken: token, transport: { _ in respond("{}", 500) }) }
        await expectError({ $0.errorDescription?.contains("Could not reach Zoox") == true }) {
            _ = try await ZooxClient.fetchAllTrips(getToken: token, transport: { _ in throw URLError(.notConnectedToInternet) })
        }
    }

    @Test func asksFor20PerPageByDefault() async throws {
        #expect(ZooxClient.defaultPageSize == 20)
        let seen = Box<[String]>([])
        _ = try await ZooxClient.fetchAllTrips(getToken: token, transport: { req in
            seen.value.append("\(query(req.url, "limit") ?? -1)/\(query(req.url, "offset") ?? -1)")
            return respond("[]")
        })
        #expect(seen.value == ["20/0"])
    }

    @Test func stepsPageSizeDownOn400() async throws {
        let all = tripsJSON(7)
        let limits = Box<[Int]>([])
        let result = try await ZooxClient.fetchAllTrips(getToken: token, transport: { req in
            let limit = query(req.url, "limit") ?? -1
            limits.value.append(limit)
            if limit > 10 { return respond(#"{"message":"limit must be at most 10"}"#, 400) }
            return page(all, req.url) { #"{"items":\#($0),"totalCount":7}"# }
        })
        #expect(result.count == 7)
        #expect(limits.value == [20, 10])
    }

    @Test func finallyTriesBareEndpoint() async throws {
        let all = tripsJSON(3)
        let urls = Box<[URL]>([])
        let result = try await ZooxClient.fetchAllTrips(getToken: token, transport: { req in
            urls.value.append(req.url)
            return query(req.url, "limit") != nil ? respond(#"{"error":"bad request"}"#, 400) : respond("[" + all.joined(separator: ",") + "]")
        })
        #expect(result.count == 3)
        #expect(urls.value.count == 4)
        #expect(!urls.value[3].absoluteString.contains("?"))
    }

    @Test func reportsServerTextWhenEveryAttemptFails() async {
        await expectError({ e in
            guard case let .api(msg, _) = e else { return false }
            return msg.contains("HTTP 400") && msg.contains("unsupported query")
        }) {
            _ = try await ZooxClient.fetchAllTrips(getToken: token, transport: { _ in respond(#"{"message":"unsupported query"}"#, 400) })
        }
    }

    @Test func doesNotRetry400AfterFirstPage() async {
        let calls = Box(0)
        await expectError({ $0.errorDescription?.contains("HTTP 400") == true }) {
            _ = try await ZooxClient.fetchAllTrips(getToken: token, transport: { req in
                calls.value += 1
                return query(req.url, "offset") == 0
                    ? respond(#"{"trips":[\#(tripsJSON(20).joined(separator: ","))],"totalCount":99}"#)
                    : respond(#"{"message":"nope"}"#, 400)
            })
        }
        #expect(calls.value == 2)
    }

    @Test func logsRequestsWithoutTheToken() async {
        let log = Box<[ZooxClient.RequestLogEntry]>([])
        await expectError(isAPI) {
            _ = try await ZooxClient.fetchAllTrips(getToken: { _ in "SECRET-TOKEN" }, transport: { _ in respond(#"{"message":"denied for testing"}"#, 400) }, onRequest: { log.value.append($0) })
        }
        #expect(log.value.count >= 2)
        #expect(log.value.first?.httpStatus == 400)
        #expect(log.value.first?.result == "error")
        #expect(log.value.first?.path == "/trips/?limit=20&offset=0")
        #expect(log.value.first?.bodyExcerpt.contains("denied for testing") == true)
        #expect(!log.value.contains { "\($0)".contains("SECRET-TOKEN") })
    }

    @Test func reportsProgress() async throws {
        let seen = Box<[Int]>([])
        _ = try await ZooxClient.fetchAllTrips(getToken: token, transport: { req in
            let offset = query(req.url, "offset") ?? 0
            let items = offset >= 4 ? [] : tripsJSON(2, from: offset)
            return respond(#"{"trips":[\#(items.joined(separator: ","))],"totalCount":4}"#)
        }, pageSize: 2, onProgress: { seen.value.append($0.fetched) })
        #expect(seen.value == [2, 4])
    }
}
