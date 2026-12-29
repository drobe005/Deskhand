import XCTest
@testable import ScreenResizeCore

/// Group F — when the welcome window shows, and which step.
@MainActor
final class FirstRunModelTests: XCTestCase {

    private var defaults: UserDefaults!
    private var preferences: PreferencesStore!
    private var firstRun: FirstRunModel!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: "FirstRunModelTests-\(UUID().uuidString)")
        preferences = PreferencesStore(defaults: defaults)
        firstRun = FirstRunModel(preferences: preferences)
    }

    override func tearDown() {
        firstRun = nil; preferences = nil; defaults = nil
        super.tearDown()
    }

    /// Stands in for a relaunch.
    private func relaunch(isTrusted: Bool, isWindowsEnabled: Bool = true) {
        firstRun = FirstRunModel(preferences: preferences)
        firstRun.update(isTrusted: isTrusted, isWindowsEnabled: isWindowsEnabled)
    }

    // MARK: - First run

    func testF1_showsOnFirstLaunchAtStepOne() {
        firstRun.update(isTrusted: false, isWindowsEnabled: true)
        XCTAssertTrue(firstRun.shouldPresent)
        XCTAssertEqual(firstRun.step, .tools)
        XCTAssertEqual(firstRun.stepLabel, "Step 1 of 2")
        XCTAssertFalse(firstRun.isPermissionReminder)
    }

    func testF2_continueAndBackMoveBetweenTheTwoSteps() {
        firstRun.advance()
        XCTAssertEqual(firstRun.step, .layout)
        XCTAssertEqual(firstRun.stepLabel, "Step 2 of 2")
        firstRun.advance()
        XCTAssertEqual(firstRun.step, .layout, "there is no third step")
        firstRun.back()
        XCTAssertEqual(firstRun.step, .tools)
        firstRun.back()
        XCTAssertEqual(firstRun.step, .tools)
    }

    func testF3_grantingAccessDuringFirstRunDoesNotCloseTheWindow() {
        firstRun.update(isTrusted: false, isWindowsEnabled: true)
        firstRun.update(isTrusted: true, isWindowsEnabled: true)
        XCTAssertTrue(firstRun.shouldPresent, "the layout step is still to come")
    }

    func testF4_finishingClosesItForGood() {
        firstRun.update(isTrusted: true, isWindowsEnabled: true)
        firstRun.advance()
        firstRun.finish()
        XCTAssertFalse(firstRun.shouldPresent)
        XCTAssertEqual(firstRun.step, .tools)
        XCTAssertEqual(defaults.object(forKey: "shell.firstRunCompleted") as? Bool, true)

        relaunch(isTrusted: true)
        XCTAssertFalse(firstRun.shouldPresent)
    }

    func testF5_skippingAccessibilityIsNotLosingIt() {
        firstRun.update(isTrusted: false, isWindowsEnabled: true)
        firstRun.finish()
        XCTAssertFalse(firstRun.shouldPresent)

        relaunch(isTrusted: false)
        XCTAssertFalse(firstRun.shouldPresent, "never granted, so nothing was lost")
    }

    // MARK: - Lost permission

    func testF6_losingAccessBringsTheWindowBackAsAOneStepReminder() {
        firstRun.update(isTrusted: true, isWindowsEnabled: true)
        firstRun.finish()

        firstRun.update(isTrusted: false, isWindowsEnabled: true)
        XCTAssertTrue(firstRun.shouldPresent)
        XCTAssertTrue(firstRun.isPermissionReminder)
        XCTAssertNil(firstRun.stepLabel)
        firstRun.advance()
        XCTAssertEqual(firstRun.step, .tools, "the reminder has no layout step")
    }

    func testF7_theReminderClosesByItselfWhenAccessReturns() {
        firstRun.update(isTrusted: true, isWindowsEnabled: true)
        firstRun.finish()
        firstRun.update(isTrusted: false, isWindowsEnabled: true)
        XCTAssertTrue(firstRun.shouldPresent)

        firstRun.update(isTrusted: true, isWindowsEnabled: true)
        XCTAssertFalse(firstRun.shouldPresent)
    }

    func testF8_lossIsNoticedAcrossARelaunch() {
        firstRun.update(isTrusted: true, isWindowsEnabled: true)
        firstRun.finish()

        // A rebuild or an update can drop the grant while the app is not running.
        relaunch(isTrusted: false)
        XCTAssertTrue(firstRun.shouldPresent)
    }

    func testF9_dismissingTheReminderStopsItUntilAccessIsGrantedAndLostAgain() {
        firstRun.update(isTrusted: true, isWindowsEnabled: true)
        firstRun.finish()
        firstRun.update(isTrusted: false, isWindowsEnabled: true)
        firstRun.finish()
        XCTAssertFalse(firstRun.shouldPresent)

        relaunch(isTrusted: false)
        XCTAssertFalse(firstRun.shouldPresent, "no nagging on every launch")

        firstRun.update(isTrusted: true, isWindowsEnabled: true)
        firstRun.update(isTrusted: false, isWindowsEnabled: true)
        XCTAssertTrue(firstRun.shouldPresent, "granted and lost again")
    }

    func testF10_noReminderWhileTheWindowsToolIsOff() {
        firstRun.update(isTrusted: true, isWindowsEnabled: true)
        firstRun.finish()

        firstRun.update(isTrusted: false, isWindowsEnabled: false)
        XCTAssertFalse(firstRun.shouldPresent)

        firstRun.update(isTrusted: false, isWindowsEnabled: true)
        XCTAssertTrue(firstRun.shouldPresent, "turning Windows back on brings it up")
    }

    func testF11_finishIsSafeToCallTwice() {
        firstRun.update(isTrusted: true, isWindowsEnabled: true)
        firstRun.finish()
        firstRun.finish()
        XCTAssertFalse(firstRun.shouldPresent)
        XCTAssertTrue(firstRun.hasCompleted)
    }
}
