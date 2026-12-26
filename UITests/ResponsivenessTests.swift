import XCTest

/// openspec/specs/responsiveness: the three budgets, read from the app's signposts
/// (`App/Shared/Signpost.swift`) over a cold launch, a tap on the add field and one new item.
///
/// The bounds are loose on purpose. This is a Debug build on a simulator, launched by the test
/// runner, on a machine that may be shared: about two seconds of `launch` are the runner
/// attaching, and `keyboard` is the first keyboard of a new process. The budgets themselves
/// (400, 100 and 100 ms) are for a Release build on the shopper's phone. A failure here means
/// something became many times slower, or the keyboard rose more than once.
@MainActor
final class ResponsivenessTests: XCTestCase {
    func testBudgetsOnATypicalHome() {
        measureBudgets(fixture: "typical")
    }

    func testBudgetsWith500Items() {
        measureBudgets(fixture: "items-500")
    }

    func testBudgetsWith1000Items() {
        measureBudgets(fixture: "items-1000")
    }

    private func measureBudgets(fixture: String) {
        // Seen on the CI runner: launch about 8 s, keyboard 1.1 to 2.2 s and once over 6 s, add about 0.3 s.
        let bounds = ["launch": 30.0, "keyboard": 15.0, "add": 2.0]
        Interval.samples = [:]
        let options = XCTMeasureOptions()
        // XCTest adds a first run of its own, so this is two launches: each costs CI most of a minute.
        options.iterationCount = 1
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", fixture]
        var launches = 0

        let intervals = bounds.keys.map {
            Interval(subsystem: "com.mggarofalo.milkandbananas", category: "responsiveness", name: $0)
        }
        measure(metrics: intervals, options: options) {
            app.launch()
            let field = app.textFields["Add an item"]
            field.tap()
            // A new name each time, so every Return creates an item.
            launches += 1
            field.typeText("Zucchini bread \(launches)\n")
            XCTAssertTrue(app.row("Zucchini bread \(launches)").exists)
            XCTAssertEqual(app.sheets.count + app.alerts.count, 0, "Nothing was presented over the list.")
        }

        for (name, bound) in bounds.sorted(by: { $0.key < $1.key }) {
            let seconds = (Interval.samples[name] ?? []).sorted()
            print("MEASURE \(fixture) \(name):", seconds.map { String(format: "%.0f ms", $0 * 1000) }.joined(separator: ", "))
            // One interval for each launch: a second `keyboard` would be the keyboard rising twice.
            XCTAssertEqual(seconds.count, launches, "`\(name)` intervals on \(fixture)")
            if !seconds.isEmpty {
                XCTAssertLessThan(seconds[seconds.count / 2], bound, "The median `\(name)` on \(fixture), in seconds")
            }
        }
    }
}

/// One of the app's signpost intervals as a metric that also keeps what it measured, so the
/// test can count the intervals and hold them to a bound. `measure` alone only compares
/// against a baseline stored per machine. XCTest measures with copies of the metric, so the
/// samples are kept here, by signpost name.
private final class Interval: XCTOSSignpostMetric {
    nonisolated(unsafe) static var samples: [String: [Double]] = [:]

    override func reportMeasurements(
        from start: XCTPerformanceMeasurementTimestamp, to end: XCTPerformanceMeasurementTimestamp
    ) throws -> [XCTPerformanceMeasurement] {
        let measurements = try super.reportMeasurements(from: start, to: end)
        for measurement in measurements {
            // The identifier ends `-<signpost name>.duration`; the value is in nanoseconds.
            guard let name = measurement.identifier.split(separator: "-").last?.split(separator: ".").first,
                  measurement.unitSymbol == "ns" else { continue }
            Self.samples[String(name), default: []].append(measurement.doubleValue / 1_000_000_000)
        }
        return measurements
    }
}
