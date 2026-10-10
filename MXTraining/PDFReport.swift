import SwiftUI
import UIKit

/// Skapar en PDF med resultatet för en träning – för att dela i en chatt eller skriva ut.
@MainActor
enum PDFReport {
    static let pageSize = CGSize(width: 595, height: 842) // A4 i punkter
    static let margin: CGFloat = 36
    static let blockSpacing: CGFloat = 22
    static let titleSpacing: CGFloat = 8
    static let footerHeight: CGFloat = 20

    static var contentWidth: CGFloat { pageSize.width - 2 * margin }
    private static var contentBottom: CGFloat { pageSize.height - margin - footerHeight }

    enum ExportError: LocalizedError {
        case couldNotCreateContext

        var errorDescription: String? { String(localized: "PDF-filen kunde inte skapas.") }
    }

    /// Skriver PDF:en till en temporär fil och returnerar adressen.
    static func write(session: TrainingSession, store: Store) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: session.exportFileName(extension: "pdf"))
        try data(session: session, store: store).write(to: url, options: .atomic)
        return url
    }

    static func data(session: TrainingSession, store: Store) throws -> Data {
        let photo = session.site?.photoFileName.flatMap(PhotoStorage.load).map(compressedForPDF)

        var blocks = [Block(ReportHeader(session: session, photo: photo))]
        if session.tracks.count > 1 {
            blocks.append(Block(SectionTitle(text: String(localized: "Översikt – bästa tid per bana")), keepWithNext: true))
            blocks.append(Block(OverviewTable(session: session).fixedSize()))
        }
        for track in session.tracks {
            let trackPhoto = track.photoFileName.flatMap(PhotoStorage.load).map(compressedForPDF)
            blocks.append(Block(SectionTitle(text: track.name, subtitle: track.trimmedNotes, photo: trackPhoto), keepWithNext: true))
            // Tabellens naturliga bredd – krymps nedan om den inte får plats.
            blocks.append(Block(TrackTable(session: session, track: track).fixedSize()))
            if session.sectorCount(track: track.id) != nil {
                blocks.append(Block(SectorTable(session: session, track: track).fixedSize()))
            }
        }
        blocks.append(Block(ResultsFootnote().frame(width: contentWidth, alignment: .leading)))

        // Mät alla block först så att en rubrik aldrig hamnar ensam längst ner på en sida.
        let sizes = blocks.map { measure($0.view, store: store) }
        let scales = sizes.map { min(1, contentWidth / $0.width, (contentBottom - margin) / $0.height) }
        let heights = zip(sizes, scales).map { $0.height * $1 }

        let output = NSMutableData()
        var mediaBox = CGRect(origin: .zero, size: pageSize)
        let info: [CFString: Any] = [
            kCGPDFContextTitle: session.title,
            kCGPDFContextCreator: "MX Training",
        ]
        guard let consumer = CGDataConsumer(data: output as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, info as CFDictionary)
        else { throw ExportError.couldNotCreateContext }

        var page = 0
        var y: CGFloat = 0 // avstånd från sidans överkant

        func newPage() {
            if page > 0 { finishPage() }
            context.beginPDFPage(nil)
            page += 1
            y = margin
        }

        func finishPage() {
            draw(ReportFooter(title: session.title, page: page), in: context, top: pageSize.height - margin - footerHeight + 6, store: store)
            context.endPDFPage()
        }

        for (index, block) in blocks.enumerated() {
            let spacing = block.keepWithNext ? titleSpacing : blockSpacing
            var needed = heights[index]
            if block.keepWithNext, index + 1 < blocks.count {
                needed += spacing + heights[index + 1]
            }
            if page == 0 || y + needed > contentBottom {
                newPage()
            }
            // Krymp block som är bredare än sidan (många varv) eller högre än en hel sida.
            let scale = scales[index]
            let height = heights[index]
            renderer(for: block.view, store: store).render { _, render in
                context.saveGState()
                context.translateBy(x: margin, y: pageSize.height - y - height)
                context.scaleBy(x: scale, y: scale)
                render(context)
                context.restoreGState()
            }
            y += height + spacing
        }
        if page > 0 { finishPage() }
        context.closePDF()
        return output as Data
    }

    /// Bilden behöver inte vara skarpare än sidan. Den kodas som JPEG igen eftersom
    /// en JPEG-baserad bild bäddas in komprimerad i PDF:en, men en omritad bild gör det inte.
    private static func compressedForPDF(_ image: UIImage) -> UIImage {
        let maxDimension = 2 * contentWidth
        guard max(image.size.width, image.size.height) > maxDimension,
              let data = image.preparedForStorage(maxDimension: maxDimension).jpegData(compressionQuality: 0.7),
              let jpeg = UIImage(data: data)
        else { return image }
        return jpeg
    }

    private struct Block {
        let view: AnyView
        var keepWithNext: Bool

        init(_ view: some View, keepWithNext: Bool = false) {
            self.view = AnyView(view)
            self.keepWithNext = keepWithNext
        }
    }

    private static func measure(_ view: some View, store: Store) -> CGSize {
        var size = CGSize.zero
        renderer(for: view, store: store).render { measured, _ in size = measured }
        return size
    }

    private static func renderer(for view: some View, store: Store) -> ImageRenderer<some View> {
        let renderer = ImageRenderer(content: view
            .environment(store)
            .environment(\.isPrinting, true)
            .environment(\.colorScheme, .light)
            .dynamicTypeSize(.xSmall))
        renderer.proposedSize = ProposedViewSize(width: contentWidth, height: nil)
        return renderer
    }

    private static func draw(_ view: some View, in context: CGContext, top: CGFloat, store: Store) {
        renderer(for: view, store: store).render { size, render in
            context.saveGState()
            context.translateBy(x: margin, y: pageSize.height - top - size.height)
            render(context)
            context.restoreGState()
        }
    }
}

// MARK: - Innehåll

private struct ReportHeader: View {
    let session: TrainingSession
    let photo: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "stopwatch.fill")
                    .foregroundStyle(Color.brand)
                Text("MX TRAINING · TRÄNINGSRESULTAT")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(session.title)
                    .font(.title2.bold())
                    .fixedSize(horizontal: false, vertical: true)
                Text(session.date.formatted(date: .complete, time: .shortened))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("\(session.riders.count) åkare · \(session.tracks.count) banor · \(session.completedRunCount) varv")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if let photo {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
                    .frame(width: PDFReport.contentWidth, height: 250)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            SiteDetails(session: session)

            let fastest = session.fastestPerTrack
            if !fastest.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Dagens snabbaste")
                        .font(.headline)
                    ForEach(fastest, id: \.track.id) { entry in
                        HStack(spacing: 6) {
                            Image(systemName: "trophy.fill")
                                .foregroundStyle(Theme.sign)
                            Text("\(entry.track.name):")
                                .foregroundStyle(.secondary)
                            RiderName(rider: entry.rider, badgeSize: 16)
                                .fontWeight(.semibold)
                            Text(TimeFormat.lap(entry.time))
                                .monospacedDigit()
                        }
                        .font(.subheadline)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.sign.opacity(0.14)))
            }
        }
        .frame(width: PDFReport.contentWidth, alignment: .leading)
    }
}

private struct SectionTitle: View {
    let text: String
    var subtitle: String?
    var photo: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text)
                .font(.title3.bold())
            HStack(alignment: .top, spacing: 12) {
                if let photo {
                    Image(uiImage: photo)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 190, height: 125)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(width: PDFReport.contentWidth, alignment: .leading)
    }
}

private struct ReportFooter: View {
    let title: String
    let page: Int

    var body: some View {
        HStack {
            Text("Skapad med MX Training · \(title)")
                .lineLimit(1)
            Spacer()
            Text("Sida \(page)")
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .frame(width: PDFReport.contentWidth)
    }
}
