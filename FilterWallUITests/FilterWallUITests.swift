import XCTest

/// Drives the app in Demo mode: `-uiTesting` gives a clean store, English, simulated traffic and no opening presentation.
@MainActor
final class FilterWallUITests: XCTestCase {
    private var app: XCUIApplication!
    /// How long to wait for the window to catch up. Generous, because a busy Mac is slow to redraw.
    private let patience: TimeInterval = 20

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

    /// Finds an element by identifier or label, whatever kind of control SwiftUI made of it.
    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// Waits for a control to carry a text, in its label or its value.
    private func shows(_ id: String, _ text: String, timeout: TimeInterval = 20) -> Bool {
        let carries = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@ OR title CONTAINS %@", text, text, text)
        return app.descendants(matching: .any).matching(identifier: id).matching(carries).firstMatch.waitForExistence(timeout: timeout)
    }

    /// Clicks the item of the menu that is open. The menu bar may hold a command with the same title,
    /// so only an item that can be clicked counts. Says whether one turned up in time.
    @discardableResult
    private func chooseFromOpenMenu(_ title: String, within timeout: TimeInterval? = nil) -> Bool {
        let items = app.menuItems.matching(NSPredicate(format: "title == %@", title))
        let deadline = Date().addingTimeInterval(timeout ?? patience)
        while Date() < deadline {
            if let visible = items.allElementsBoundByIndex.last(where: { $0.isHittable }) {
                visible.click()
                return true
            }
            usleep(200_000)
        }
        return false
    }

    /// Opens an element's context menu and picks from it. A click that lands while the window is
    /// still settling opens nothing, so it is tried again.
    private func choose(_ title: String, fromMenuOf element: XCUIElement) {
        for _ in 0..<3 {
            element.rightClick()
            if chooseFromOpenMenu(title, within: 4) { return }
        }
        XCTFail("the context menu never offered \(title)")
    }

    /// Goes to a section and waits until the window shows it.
    private func open(_ section: String) {
        let arrived = app.windows.matching(NSPredicate(format: "title ==[c] %@", section)).firstMatch
        for _ in 0..<3 {
            app.activate()
            app.buttons["nav-" + section].click()
            if arrived.waitForExistence(timeout: 4) { return }
        }
        XCTFail("the window never showed \(section)")
    }

    func testStartsInDemoModeWithoutPresentation() {
        XCTAssertFalse(element("intro").exists)
        XCTAssertFalse(element("setup-guide").exists)
        XCTAssertTrue(element("demo-badge").exists)
        XCTAssertTrue(element("protection-status").waitForExistence(timeout: patience))
        snapshot("dashboard")
    }

    func testNavigatesEverySection() {
        open("connections")
        XCTAssertTrue(element("connections-list").waitForExistence(timeout: 10))
        snapshot("connections")
        open("apps")
        XCTAssertTrue(element("apps-list").waitForExistence(timeout: 10))
        snapshot("apps")
        open("rules")
        XCTAssertTrue(app.buttons["rules-new"].waitForExistence(timeout: patience))
        snapshot("rules")
        open("log")
        XCTAssertTrue(app.menuButtons["log-export"].waitForExistence(timeout: patience))
        snapshot("log")
        open("blocklists")
        XCTAssertTrue(app.buttons["blocklists-import"].firstMatch.waitForExistence(timeout: patience))
        snapshot("blocklists")
        open("dashboard")
        XCTAssertTrue(element("protection-status").waitForExistence(timeout: patience))

        // The same sections answer to Command-1…6.
        app.typeKey("4", modifierFlags: .command)
        XCTAssertTrue(app.buttons["rules-new"].waitForExistence(timeout: patience))
        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(element("protection-status").waitForExistence(timeout: patience))
    }

    func testCreatesEditsAndDeletesRule() {
        open("rules")
        app.buttons["rules-new"].click()
        let save = app.buttons["editor-save"]
        XCTAssertTrue(save.waitForExistence(timeout: patience))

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
        XCTAssertTrue(sentence.waitForExistence(timeout: patience))

        choose("Edit", fromMenuOf: sentence)
        XCTAssertTrue(save.waitForExistence(timeout: patience))
        let editedPort = app.textFields["editor-port"]
        editedPort.click()
        editedPort.typeKey("a", modifierFlags: .command)
        editedPort.typeText("8443")
        save.click()
        let edited = app.staticTexts["Blocks any app from connecting to *.uitest-domain.example on port 8443"]
        XCTAssertTrue(edited.waitForExistence(timeout: patience))

        choose("Delete", fromMenuOf: edited)
        XCTAssertTrue(edited.waitForNonExistence(timeout: patience))

        // The editor can delete the rule it is showing too.
        app.buttons["rules-new"].click()
        XCTAssertTrue(save.waitForExistence(timeout: patience))
        XCTAssertFalse(app.buttons["editor-delete"].exists, "a rule that does not exist yet has nothing to delete")
        let secondPort = app.textFields["editor-port"]
        secondPort.click()
        secondPort.typeText("9443")
        save.click()
        let second = app.staticTexts["Blocks any app from connecting anywhere on port 9443"]
        XCTAssertTrue(second.waitForExistence(timeout: patience))
        choose("Edit", fromMenuOf: second)
        let delete = app.buttons["editor-delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: patience))
        delete.click()
        XCTAssertTrue(second.waitForNonExistence(timeout: patience))
    }

    func testTestsAConnectionAgainstTheRules() {
        open("rules")
        app.buttons["rules-test"].click()
        let destination = app.textFields["tester-destination"]
        XCTAssertTrue(destination.waitForExistence(timeout: patience))
        destination.click()
        destination.typeText("pixel.adgrid.example")
        // The demo rules block that domain for every app.
        XCTAssertTrue(shows("tester-result", "Would be blocked"))
        snapshot("rule-tester")
        app.buttons["tester-done"].click()
        XCTAssertTrue(destination.waitForNonExistence(timeout: patience))
    }

    func testPausesForAWhileAndResumes() {
        let pause = element("pause-menu")
        XCTAssertTrue(pause.waitForExistence(timeout: patience))
        pause.click()
        // The menu bar has a command of the same name; this is the one in the menu just opened.
        pause.menuItems["Pause for 5 Minutes"].click()
        XCTAssertTrue(shows("protection-status", "Paused"))
        snapshot("paused")
        element("pause-menu").click()
        XCTAssertTrue(shows("protection-status", "Demo mode"))
    }

    func testMonitorsOnlyAndGoesBackToBlocking() {
        app.menuBars.menuBarItems["Protection"].click()
        app.menuItems["Monitor Only"].click()
        XCTAssertTrue(shows("protection-status", "Monitoring"))
        let stop = app.buttons["monitor-stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: patience))
        snapshot("monitoring")
        stop.click()
        XCTAssertTrue(shows("protection-status", "Demo mode"))
        XCTAssertTrue(stop.waitForNonExistence(timeout: patience))
    }

    func testSwitchesLanguageFromTheSidebar() {
        element("language-pt").click()
        XCTAssertTrue(shows("nav-apps", "Aplicações"))
        XCTAssertTrue(shows("nav-log", "Registo"))
        element("language-en").click()
        XCTAssertTrue(shows("nav-apps", "Apps"))
    }

    func testAnswersAnAlert() {
        let alerts = app.buttons["toolbar-alerts"]
        XCTAssertTrue(alerts.waitForExistence(timeout: patience))
        // The scripted demo raises one alert from Quill Chat about a second after launch.
        sleep(3)
        // The newest alert is on top; in the scripted demo that is Quill Chat.
        let block = app.buttons["alert-block"].firstMatch
        // Another app's window in front can swallow the click, so the list is opened until it shows.
        for _ in 0..<3 where !block.exists {
            app.activate()
            alerts.click()
            _ = block.waitForExistence(timeout: 6)
        }
        XCTAssertTrue(block.exists)
        snapshot("alert")
        block.click()
        app.typeKey(.escape, modifierFlags: [])

        open("rules")
        let blocked = NSPredicate(format: "value BEGINSWITH 'Blocks ' OR label BEGINSWITH 'Blocks '")
        XCTAssertEqual(app.staticTexts.matching(blocked).count, 5, "the four demo block rules plus the one just made")
    }

    func testSwitchesLanguageAndAppearance() {
        // Through the menu, not the shortcut: where the comma sits depends on the keyboard layout.
        app.menuBars.menuBarItems["FilterWall"].click()
        app.menuItems["Settings…"].click()
        // Settings reopens on the tab last used, so go to the first one.
        let general = app.toolbars.buttons["General"]
        XCTAssertTrue(general.waitForExistence(timeout: patience))
        general.click()
        let portuguese = app.radioButtons["Português (PT-PT)"]
        XCTAssertTrue(portuguese.waitForExistence(timeout: patience))
        portuguese.click()
        XCTAssertTrue(shows("nav-connections", "Ligações"))
        snapshot("settings-pt")

        // The appearance choices are now in Portuguese too.
        XCTAssertTrue(app.radioButtons["Claro"].waitForExistence(timeout: patience))
        app.radioButtons["Claro"].click()
        snapshot("settings-light")
        app.radioButtons["Escuro"].click()
        app.radioButtons["Sistema"].click()

        app.radioButtons["English"].click()
        XCTAssertTrue(shows("nav-connections", "Connections"))
    }

    func testBlockAllNeedsConfirmationToSwitchOff() {
        let blockAll = app.buttons["block-all"].firstMatch
        XCTAssertTrue(blockAll.waitForExistence(timeout: patience))
        blockAll.click()
        XCTAssertTrue(app.staticTexts["Everything blocked"].firstMatch.waitForExistence(timeout: patience))
        snapshot("block-all")

        app.buttons["block-all"].firstMatch.click()
        let confirm = app.buttons["confirm-unblock"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: patience))
        confirm.click()
        XCTAssertTrue(app.staticTexts["Everything blocked"].firstMatch.waitForNonExistence(timeout: patience))
    }
}
