import Foundation

/// The user's calendar in MX Training Planner: the competitions they take part in and their practices.
struct PlannerCalendar: Codable, Equatable {
    struct Competition: Codable, Equatable, Identifiable {
        let id: String
        let name: String
        /// Kind and status are the planner's Swedish keys, see `PlannerText`.
        let type: String
        let status: String
        let date: PlannerDay
        /// Last day, for competitions over several days.
        let end: PlannerDay?
        let place: String

        func covers(_ day: PlannerDay) -> Bool { date <= day && day <= (end ?? date) }
    }

    struct Training: Codable, Equatable, Identifiable {
        let id: String
        let type: String
        let date: PlannerDay
        let hours: Double
        let done: Bool
        /// The session in this app that the practice was added from.
        let appSession: String?

        enum State {
            case planned, trained, missed
        }

        /// Trained if it is ticked off, or if there is a session in the app the same day. Missed once the day has passed.
        func state(today: PlannerDay, trainedDays: Set<PlannerDay>) -> State {
            if done || trainedDays.contains(date) { return .trained }
            return date < today ? .missed : .planned
        }

        /// Added from a session in the app, not planned beforehand.
        var isFromApp: Bool { id.hasPrefix("app-") }
    }

    /// E-mail address or name, to show which account is connected.
    let account: String
    /// The user's own list of training types.
    let trainingTypes: [String]
    let competitions: [Competition]
    let trainings: [Training]

    func training(from sessionID: UUID) -> Training? {
        trainings.first { $0.appSession == sessionID.plannerKey }
    }
}

/// A day without a time or time zone, `2027-04-10` in the planner.
struct PlannerDay: Codable, Hashable, Comparable {
    let year: Int
    let month: Int
    let day: Int

    init(_ date: Date, timeZone: TimeZone = .current) {
        let parts = Self.calendar(timeZone).dateComponents([.year, .month, .day], from: date)
        year = parts.year ?? 0
        month = parts.month ?? 0
        day = parts.day ?? 0
    }

    init?(_ text: String) {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        (year, month, day) = (parts[0], parts[1], parts[2])
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let value = PlannerDay(text) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a day: \(text)")
        }
        self = value
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(text)
    }

    var text: String { String(format: "%04d-%02d-%02d", year, month, day) }

    /// Noon, so that the day is the same after a daylight saving change.
    var date: Date {
        Self.calendar(.current).date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantPast
    }

    static func < (a: PlannerDay, b: PlannerDay) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    /// The planner's days are Gregorian, whatever calendar the phone uses.
    private static func calendar(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}

/// A finished session on its way to the planner.
struct PlannerEntry: Encodable, Equatable {
    let session: String
    let date: PlannerDay
    var type: String
    var hours: Double
    var note: String
    /// A planned practice to tick off, instead of adding a new one.
    var completes: String?
}

enum PlannerError: LocalizedError, Equatable {
    /// The connection was removed in the planner, or never finished.
    case notConnected
    case practiceGone
    case connectFailed
    /// The account that looks after the planner's shared calendar.
    case ownerAccount
    case unavailable

    var errorDescription: String? {
        switch self {
        case .notConnected: String(localized: "The connection to MX Training Planner has ended. Connect again from the calendar.")
        case .practiceGone: String(localized: "The planned practice has been changed in MX Training Planner. Check your choice and try again.")
        case .connectFailed: String(localized: "MX Training Planner couldn't be connected. Try again.")
        case .ownerAccount: String(localized: "This account manages the shared calendar in MX Training Planner and can't be deleted.")
        case .unavailable: String(localized: "MX Training Planner can't be reached right now. Check the internet connection and try again.")
        }
    }
}

/// The planner's API for the app.
struct PlannerClient {
    let baseURL: URL
    var session: URLSession = .shared

    private struct TokenRequest: Encodable { let code: String; let verifier: String }
    private struct TokenResponse: Decodable { let token: String }

    /// Swaps the one-time code from the login for a token.
    func token(code: String, verifier: String) async throws -> String {
        let body = try JSONEncoder().encode(TokenRequest(code: code, verifier: verifier))
        let data = try await send("POST", "api/app/token", body: body, badRequest: .connectFailed)
        return try decode(TokenResponse.self, from: data).token
    }

    func calendar(token: String) async throws -> PlannerCalendar {
        try decode(PlannerCalendar.self, from: await send("GET", "api/app/calendar", token: token))
    }

    /// Adds the session and returns the updated calendar. The planner ignores a session it already has.
    func add(_ entry: PlannerEntry, token: String) async throws -> PlannerCalendar {
        let body = try JSONEncoder().encode(entry)
        return try decode(PlannerCalendar.self, from: await send("POST", "api/app/trainings", token: token, body: body))
    }

    func disconnect(token: String) async throws {
        _ = try await send("DELETE", "api/app/token", token: token)
    }

    /// Deletes the account in the planner and everything saved in it.
    func deleteAccount(token: String) async throws {
        _ = try await send("DELETE", "api/app/account", token: token)
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do { return try JSONDecoder().decode(type, from: data) } catch { throw PlannerError.unavailable }
    }

    private func send(_ method: String, _ path: String, token: String? = nil, body: Data? = nil, badRequest: PlannerError = .unavailable) async throws -> Data {
        var request = URLRequest(url: baseURL.appendingPathComponent(path), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.httpMethod = method
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch is URLError {
            throw PlannerError.unavailable
        }
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200..<300: return data
        case 400: throw badRequest
        case 401: throw PlannerError.notConnected
        case 403: throw PlannerError.ownerAccount
        case 404 where method == "POST": throw PlannerError.practiceGone
        default: throw PlannerError.unavailable
        }
    }
}

extension UUID {
    /// How the planner knows a session.
    var plannerKey: String { uuidString.lowercased() }
}
