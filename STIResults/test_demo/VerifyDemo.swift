import Foundation

/// The Mac script compiles this entry point with the actual reader/layout/parser/model
/// files. No duplicate extraction algorithm or prebuilt JSON is used to seed the app.
@main
enum VerifyDemo {
    static func main() {
        do {
            guard (2...3).contains(CommandLine.arguments.count) else {
                throw VerificationError.failed("Usage: VerifyDemo <sample PDF> [expected JSON]")
            }
            let source = URL(fileURLWithPath: CommandLine.arguments[1])
            let text = try PDFReportReader().readText(from: source)
            guard let report = STITextParser().parse(text), report.isValid else {
                // Stop before copying when extraction is incomplete or changes a
                // result/specimen. Never generate substitute results to make a demo pass.
                throw VerificationError.failed("No supported STI result pairs were extracted from this PDF.")
            }
            if CommandLine.arguments.count == 3 {
                let expectedURL = URL(fileURLWithPath: CommandLine.arguments[2])
                let expected = try JSONDecoder().decode(SavedSTIReport.self, from: Data(contentsOf: expectedURL))
                guard expected.isValid, report == expected.report else {
                    throw VerificationError.failed("The report differs from its reviewed expected results. Run DemoReportTests in Xcode for diagnostics.")
                }
            }
            guard report.dateLabel == nil || report.dateLabel == "Collection date" else {
                throw VerificationError.failed("A non-collection date was retained.")
            }
            print("Verified \(source.lastPathComponent): \(report.results.count) recognized results; date collected: \(report.header.collectionDate).")
        } catch {
            // A nonzero status prevents the Python driver from seeding an invalid PDF.
            FileHandle.standardError.write(Data("Demo verification failed: \(error)\n".utf8))
            exit(1)
        }
    }

    private enum VerificationError: Error, CustomStringConvertible {
        case failed(String)
        var description: String {
            switch self { case let .failed(message): return message }
        }
    }
}
