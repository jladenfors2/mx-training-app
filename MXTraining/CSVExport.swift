import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// Exports a session as CSV (semicolon-separated so it opens correctly in Swedish Excel/Numbers).
struct CSVExport: Transferable {
    let session: TrainingSession

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { export in
            SentTransferredFile(try export.writeFile())
        }
    }

    var fileName: String { session.exportFileName(extension: "csv") }

    var csv: String {
        let date = session.date.formatted(date: .numeric, time: .shortened)
        let place = session.site?.placeName ?? ""
        let conditions = session.conditions.map(\.label).joined(separator: ", ")
        var lines = [String(localized: "Date;Session;Place;Conditions;Track;Track description;Rider;Lap;Time (s);Time;Section times", comment: "CSV header row, keep the semicolons")]
        for track in session.tracks {
            for rider in session.riders {
                for (index, run) in session.completedRuns(rider: rider.id, track: track.id).enumerated() {
                    let time = run.lapTime
                    let seconds = time.map { String(format: "%.2f", $0).replacingOccurrences(of: ".", with: ",") } ?? ""
                    let display = time.map { TimeFormat.lap($0) } ?? "DNF"
                    let splits = run.splitTimes.enumerated().map { "\(TimeFormat.split($0 + 1)) \(TimeFormat.lap($1))" }.joined(separator: " | ")
                    lines.append([date, session.title, place, conditions, track.name, track.trimmedNotes ?? "", rider.name, "\(index + 1)", seconds, display, splits]
                        .map(Self.cell)
                        .joined(separator: ";"))
                }
            }
        }
        return lines.joined(separator: "\n")
    }

    /// Text that can't break the table, and that Excel and Numbers don't read as a formula.
    private static func cell(_ text: String) -> String {
        let line = text.replacingOccurrences(of: ";", with: ",").components(separatedBy: .newlines).joined(separator: " ")
        guard let first = line.trimmed.first, "=+-@".contains(first) else { return line }
        return "'" + line
    }

    func writeFile() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: fileName)
        try csv.write(to: url, atomically: true, encoding: .utf8)
        return url
    }
}

extension TrainingSession {
    /// "Day session at Täby · wet 2026-10-09.pdf" – without characters that are not allowed in file names.
    func exportFileName(extension ext: String) -> String {
        let unsafe = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let safeTitle = title.components(separatedBy: unsafe).joined(separator: "-")
        let day = date.formatted(.iso8601.year().month().day())
        return "\(safeTitle) \(day).\(ext)"
    }
}
