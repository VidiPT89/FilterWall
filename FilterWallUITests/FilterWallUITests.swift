import XCTest

/// Drives the app in Demo mode: `-uiTesting` gives a clean store, English, simulated traffic and no opening presentation.
@MainActor
final class FilterWallUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uiTesting"]
        app.launch()
        XCTAssertTrue(app.buttons["nav-dashboard"].waitForExistence(timeout: 15))
    }

    override func tearDown() async throws {
        app.terminate()
    }

    /// Saves a picture of the window when FILTERWALL_SCREENSHOTS names a folder.
    private func snapshot(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["FILTERWALL_SCREENSHOTS"] else { return }
        let url = URL(fileURLWithPath: folder).appendingPathComponent(name + ".png")
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try? app.windows.firstMatch.screenshot().pngRepresentation.write(to: url)
    }

    private func open(_ section: String) {
        app.buttons["nav-" + section].click()
    }

    func testStartsInDemoModeWithoutPresentation() {
        XCTAssertFalse(app.otherElements["intro"].exists)
        XCTAssertTrue(app.staticTexts["demo-badge"].exists || app.otherElements["demo-badge"].exists || app.images["demo-badge"].exists)
        XCTAssertTrue(app.staticTexts["protection-status"].waitForExistence(timeout: 5))
        snapshot("dashboard")
    }

    func testNavigatesEverySection() {
        open("connections")
        XCTAssertTrue(app.outlines["connections-list"].waitForExistence(timeout: 10) || app.tables["connections-list"].exists)
        snapshot("connections")
        open("rules")
        XCTAssertTrue(app.buttons["rules-new"].waitForExistence(timeout: 5))
        snapshot("rules")
        open("log")
        XCTAssertTrue(app.buttons["log-export"].waitForExistence(timeout: 5))
        snapshot("log")
        open("blocklists")
        XCTAssertTrue(app.buttons["blocklists-import"].firstMatch.waitForExistence(timeout: 5))
        snapshot("blocklists")
        open("dashboard")
        XCTAssertTrue(app.staticTexts["protection-status"].waitForExistence(timeout: 5))

        // The same sections answer to Command-1…5.
        app.typeKey("3", modifierFlags: .command)
        XCTAssertTrue(app.buttons["rules-new"].waitForExistence(timeout: 5))
        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["protection-status"].waitForExistence(timeout: 5))
    }

    func testCreatesEditsAndDeletesRule() {
        open("rules")
        app.buttons["rules-new"].click()
        let save = app.buttons["editor-save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))

        app.popUpButtons["editor-target-kind"].click()
        app.menuItems["A domain and its subdomains"].click()
        let value = app.textFields["editor-target-value"]
        value.click()
        value.typeText("uitest-domain.example")
        let port = app.textFields["editor-port"]
        port.click()
        port.typeText("443")
        snapshot("rule-editor")
        save.click()

        let sentence = app.staticTexts["Blocks any app from connecting to *.uitest-domain.example on port 443"]
        XCTAssertTrue(sentence.waitForExistence(timeout: 5))

        sentence.rightClick()
        app.menuItems["Edit"].click()
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        let notes = app.textFields["editor-notes"]
        notes.click()
        notes.typeText("edited by test")
        save.click()
        XCTAssertTrue(app.staticTexts["edited by test"].waitForExistence(timeout: 5))

        sentence.rightClick()
        app.menuItems["Delete"].click()
        XCTAssertTrue(sentence.waitForNonExistence(timeout: 5))
    }

    func testAnswersAnAlert() {
        let alerts = app.buttons["toolbar-alerts"]
        XCTAssertTrue(alerts.waitForExistence(timeout: 5))
        // The scripted demo raises one alert from Quill Chat about a second after launch.
        sleep(3)
        alerts.click()
        let block = app.buttons["alert-block"].firstMatch
        XCTAssertTrue(block.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Quill Chat"].firstMatch.exists)
        snapshot("alert")
        block.click()
        XCTAssertTrue(app.staticTexts["alerts-empty"].waitForExistence(timeout: 5) || block.waitForNonExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])

        open("rules")
        XCTAssertTrue(app.staticTexts["Blocks Quill Chat from connecting to *.quillchat.example"].waitForExistence(timeout: 5))
    }

    func testSwitchesLanguageAndAppearance() {
        app.typeKey(",", modifierFlags: .command)
        let language = app.segmentedControls["settings-language"].firstMatch
        XCTAssertTrue(language.waitForExistence(timeout: 5))
        language.buttons["Português (PT-PT)"].click()
        XCTAssertTrue(app.buttons["nav-connections"].staticTexts["Ligações"].waitForExistence(timeout: 5)
            || app.staticTexts["Ligações"].waitForExistence(timeout: 2))
        snapshot("settings-pt")

        let appearance = app.segmentedControls["settings-appearance"].firstMatch
        appearance.buttons["Claro"].click()
        snapshot("settings-light")
        appearance.buttons["Escuro"].click()
        appearance.buttons["Sistema"].click()

        language.buttons["English"].click()
        XCTAssertTrue(app.staticTexts["Connections"].waitForExistence(timeout: 5))
    }

    func testBlockAllNeedsConfirmationToSwitchOff() {
        let blockAll = app.buttons["block-all"].firstMatch
        XCTAssertTrue(blockAll.waitForExistence(timeout: 5))
        blockAll.click()
        let status = app.staticTexts["protection-status"]
        XCTAssertTrue(app.staticTexts["Everything blocked"].waitForExistence(timeout: 5))
        XCTAssertTrue(status.exists)
        snapshot("block-all")

        app.buttons["block-all"].firstMatch.click()
        let confirm = app.buttons["confirm-unblock"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.click()
        XCTAssertTrue(app.staticTexts["Everything blocked"].waitForNonExistence(timeout: 5))
    }
}
