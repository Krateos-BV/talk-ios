//
// SPDX-FileCopyrightText: 2023 Nextcloud GmbH and Nextcloud contributors
// SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation
import XCTest

final class UILoginTest: UITestCase {

    func testLogin() {
        let app = launchApp(with: ["-TestResetAccounts"])

        let serverAddressHttpsTextField = app.textFields["Server address https://…"]
        waitForReady(object: serverAddressHttpsTextField, timeout: TestConstants.timeoutLong).tap()
        serverAddressHttpsTextField.typeText(TestConstants.server)

        let loginButton = app.buttons["Log in"]
        XCTAssert(loginButton.waitForExistence(timeout: TestConstants.timeoutLong))
        loginButton.tap()

        let loginWebview = app.webViews["interactiveWebLoginView"]
        waitForReady(object: loginWebview, timeout: TestConstants.timeoutLong)

        // Wait for the login button to be available and to get enabled/hittable
        // Newer servers render the button as a plain link without a button role
        let loginButtonWeb = waitForEitherElementToExist(loginWebview.buttons["Log in"], loginWebview.links["Log in"], TestConstants.timeoutLong)
        waitForReady(object: loginButtonWeb, timeout: TestConstants.timeoutLong)

        loginButtonWeb.tap()

        let usernameTextField = loginWebview.descendants(matching: .textField).firstMatch
        let passwordTextField = loginWebview.descendants(matching: .secureTextField).firstMatch

        XCTAssert(usernameTextField.waitForExistence(timeout: TestConstants.timeoutLong))
        XCTAssert(passwordTextField.waitForExistence(timeout: TestConstants.timeoutLong))

        usernameTextField.tap()
        usernameTextField.typeText(TestConstants.username + "\n")

        passwordTextField.tap()
        passwordTextField.typeText(TestConstants.password + "\n")

        let accountAccess = loginWebview.staticTexts["Account access"]
        XCTAssert(accountAccess.waitForExistence(timeout: TestConstants.timeoutLong))

        let grantAccessButton = loginWebview.buttons["Grant access"]
        waitForReady(object: grantAccessButton, timeout: TestConstants.timeoutLong)

        // Wait again for the webview to be ready
        waitForReady(object: loginWebview)

        grantAccessButton.tap()

        // When the account switcher gets enabled, we have atleast 1 account in the app and are online
        waitForReady(object: app.buttons["LoadedProfileButton"], timeout: TestConstants.timeoutLong)
    }

    // XEN-708: a login link that starts the app has to lead to the login page
    func testLoginLinkStartingTheApp() throws {
        guard #available(iOS 16.4, *) else { throw XCTSkip("XCUIApplication.open needs iOS 16.4") }

        let app = XCUIApplication()
        app.terminate()
        app.launchArguments += ["-AppleLanguages", "(en-US)", "-AppleLocale", "\"en-US\""]
        app.launchArguments += ["-TestEnvironment", "-TestResetAccounts"]

        app.open(try XCTUnwrap(URL(string: "nextcloudtalk://login?server=\(TestConstants.server)")))
        allowNotificationPrompt()

        XCTAssert(app.webViews["interactiveWebLoginView"].waitForExistence(timeout: TestConstants.timeoutLong))
    }

}

// Without -TestEnvironment the server is locked like in a release build. That also removes the allocation label
// which UITestCase checks, so these tests do not derive from it.
final class UIServerLockTest: XCTestCase {

    // XEN-708: a refused login link that starts the app has to say why nothing happens
    func testRefusedLoginLinkStartingTheApp() throws {
        guard #available(iOS 16.4, *) else { throw XCTSkip("XCUIApplication.open needs iOS 16.4") }

        let app = XCUIApplication()
        app.terminate()
        app.launchArguments += ["-AppleLanguages", "(en-US)", "-AppleLocale", "\"en-US\""]

        app.open(try XCTUnwrap(URL(string: "nextcloudtalk://login?server=https://example.com")))
        allowNotificationPrompt()

        XCTAssert(app.alerts["Server not supported"].waitForExistence(timeout: TestConstants.timeoutLong))
    }

}

private extension XCTestCase {

    // A fresh simulator asks to allow notifications, and the prompt hides what the app shows until it is answered.
    // Allowed, because the answer stays on the simulator and the notification integration test needs it
    func allowNotificationPrompt() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons["Allow"]

        if allow.waitForExistence(timeout: TestConstants.timeoutShort) {
            allow.tap()
        }
    }

}
