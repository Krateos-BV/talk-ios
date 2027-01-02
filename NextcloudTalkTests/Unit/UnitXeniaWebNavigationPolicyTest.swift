//
// SPDX-FileCopyrightText: 2026 Krateos B.V.
// SPDX-License-Identifier: GPL-3.0-or-later
//

import XCTest
@testable import NextcloudTalk

/// App Review (Guideline 3.1.1, XEN-381) must not reach plans, pricing or sign-up from the privacy page or the login.
final class UnitXeniaWebNavigationPolicyTest: XCTestCase {

    private func url(_ string: String) throws -> URL {
        try XCTUnwrap(URL(string: string))
    }

    // MARK: - Privacy statement

    func testPrivacyURLIsHTTPS() throws {
        XCTAssertEqual(try url(privacyURL).scheme, "https")
    }

    /// The single-page policy does not follow redirects, so privacyURL must be the final URL.
    /// https://xeniacloud.eu/privacy-policy/ answers 301 to /privacy-statement-eu/, which left the page blank on iPad (XEN-381).
    func testPrivacyURLIsTheFinalStatementURL() throws {
        let privacy = try url(privacyURL)

        XCTAssertEqual(privacy.host, "xeniacloud.eu")
        XCTAssertEqual(privacy.path, "/privacy-statement-eu")
    }

    func testPrivacyAllowsTheStatementItself() throws {
        let policy = XeniaWebNavigationPolicy.singlePage(url: try url(privacyURL))

        for string in [
            "https://xeniacloud.eu/privacy-statement-eu/",
            "https://xeniacloud.eu/privacy-statement-eu",
            "https://XeniaCloud.eu/privacy-statement-eu/#cookies",
            "https://xeniacloud.eu/privacy-statement-eu/?lang=en"
        ] {
            XCTAssertTrue(policy.allows(try url(string), isMainFrame: true), string)
        }
    }

    func testPrivacyBlocksEverythingElse() throws {
        let policy = XeniaWebNavigationPolicy.singlePage(url: try url(privacyURL))

        for string in [
            "https://xeniacloud.eu/",
            "https://xeniacloud.eu/#personal-pricing",
            "https://xeniacloud.eu/#business-pricing",
            "https://xeniacloud.eu/pricing-en/",
            "https://auth.xeniacloud.eu/if/flow/enrollment/",
            "https://portal.xeniacloud.eu/privacy-statement-eu/",
            "http://xeniacloud.eu/privacy-statement-eu/",
            "https://xeniacloud.eu/privacy-policy/",
            "mailto:privacy@example.com"
        ] {
            XCTAssertFalse(policy.allows(try url(string), isMainFrame: true), string)
        }
    }

    func testPrivacyNeverOpensNewWindowsButLoadsFrames() throws {
        let policy = XeniaWebNavigationPolicy.singlePage(url: try url(privacyURL))

        XCTAssertFalse(policy.allows(try url(privacyURL), isMainFrame: nil))
        XCTAssertFalse(policy.allows(try url("https://xeniacloud.eu/pricing-en/"), isMainFrame: nil))
        XCTAssertTrue(policy.allows(try url("https://consent.example.com/widget"), isMainFrame: false))
        XCTAssertFalse(policy.allows(nil, isMainFrame: true))
    }

    // MARK: - Login

    func testLoginAllowsSignInPages() throws {
        let policy = XeniaWebNavigationPolicy.login(serverURL: try url(LoginViewController.xeniaCloudServerURL))

        for string in [
            "https://portal.xeniacloud.eu/index.php/login/flow",
            "https://portal.xeniacloud.eu/index.php/login?redirect_url=/index.php/login/flow",
            "https://portal.xeniacloud.eu/apps/user_oidc/login/1",
            "https://auth.xeniacloud.eu/application/o/authorize/?client_id=x",
            "https://auth.xeniacloud.eu/if/flow/default-authentication-flow/",
            "https://Auth.XeniaCloud.eu/if/flow/default-authentication-flow/"
        ] {
            XCTAssertTrue(policy.allows(try url(string), isMainFrame: true), string)
        }
    }

    func testLoginBlocksWebsiteAndSignUp() throws {
        let policy = XeniaWebNavigationPolicy.login(serverURL: try url(LoginViewController.xeniaCloudServerURL))

        for string in [
            "https://xeniacloud.eu/",
            "https://xeniacloud.eu/#personal-pricing",
            "https://xeniacloud.eu/pricing-en/",
            "https://auth.xeniacloud.eu/if/flow/enrollment/",
            "https://auth.xeniacloud.eu/if/flow/default-Enrollment-flow/",
            "http://portal.xeniacloud.eu/index.php/login/flow",
            "https://github.com/nextcloud/talk-ios",
            "https://portal.xeniacloud.eu.example.com/"
        ] {
            XCTAssertFalse(policy.allows(try url(string), isMainFrame: true), string)
        }
    }

    func testLoginNeverOpensNewWindows() throws {
        let policy = XeniaWebNavigationPolicy.login(serverURL: try url(LoginViewController.xeniaCloudServerURL))

        XCTAssertFalse(policy.allows(try url("https://xeniacloud.eu/pricing-en/"), isMainFrame: nil))
        XCTAssertFalse(policy.allows(try url("https://portal.xeniacloud.eu/index.php/login/flow"), isMainFrame: nil))
        XCTAssertTrue(policy.allows(try url("https://challenges.cloudflare.com/turnstile/v0/api.js"), isMainFrame: false))
    }

    func testLoginAllowsTheTestServerOnlyWithItsOwnScheme() throws {
        let policy = XeniaWebNavigationPolicy.login(serverURL: try url("http://localhost:8080"))

        XCTAssertTrue(policy.allows(try url("http://localhost:8080/index.php/login/flow"), isMainFrame: true))
        XCTAssertFalse(policy.allows(try url("http://portal.xeniacloud.eu/index.php/login/flow"), isMainFrame: true))
        XCTAssertFalse(policy.allows(try url("http://localhost:8080/index.php/apps/registration/enrollment"), isMainFrame: true))
        XCTAssertFalse(policy.allows(try url("https://xeniacloud.eu/pricing-en/"), isMainFrame: true))
    }

    // MARK: - Lost Login Flow

    func testSignInPagesAreInsideTheLoginFlow() throws {
        let server = try url(LoginViewController.xeniaCloudServerURL)

        for string in [
            "https://portal.xeniacloud.eu/index.php/login/flow",
            "https://portal.xeniacloud.eu/index.php/login/flow?user=jane",
            "https://portal.xeniacloud.eu/index.php/login/flow/grant?stateToken=x",
            "https://portal.xeniacloud.eu/index.php/login/challenge/totp",
            "https://portal.xeniacloud.eu/login",
            "https://portal.xeniacloud.eu/index.php/lostpassword/reset/form/token/jane",
            "https://portal.xeniacloud.eu/index.php/apps/user_oidc/code?code=x",
            "https://auth.xeniacloud.eu/if/flow/default-authentication-flow/",
            "https://auth.xeniacloud.eu/"
        ] {
            XCTAssertFalse(XeniaWebNavigationPolicy.isOutsideLoginFlow(try url(string), serverURL: server), string)
        }
    }

    func testSignedInPagesAreOutsideTheLoginFlow() throws {
        let server = try url(LoginViewController.xeniaCloudServerURL)

        for string in [
            "https://portal.xeniacloud.eu/",
            "https://portal.xeniacloud.eu/index.php",
            "https://portal.xeniacloud.eu/index.php/apps/dashboard/",
            "https://portal.xeniacloud.eu/apps/files/",
            "https://portal.xeniacloud.eu/index.php/unsupported?redirect_url=x",
            "https://portal.xeniacloud.eu/index.php/loginx"
        ] {
            XCTAssertTrue(XeniaWebNavigationPolicy.isOutsideLoginFlow(try url(string), serverURL: server), string)
        }
    }

    func testLoginFlowPathsAreRelativeToTheServerPath() throws {
        let server = try url("http://localhost:8080/nextcloud/")

        XCTAssertFalse(XeniaWebNavigationPolicy.isOutsideLoginFlow(try url("http://localhost:8080/nextcloud/index.php/login/flow"), serverURL: server))
        XCTAssertTrue(XeniaWebNavigationPolicy.isOutsideLoginFlow(try url("http://localhost:8080/nextcloud/index.php/apps/dashboard/"), serverURL: server))
        XCTAssertTrue(XeniaWebNavigationPolicy.isOutsideLoginFlow(try url("http://localhost:8080/login"), serverURL: server))
    }

    @MainActor
    func testLoginFlowIsRestartedAtMostTwice() throws {
        let viewController = AuthenticationViewController(serverUrl: LoginViewController.xeniaCloudServerURL)
        let flow = try url("https://portal.xeniacloud.eu/index.php/login/flow")
        let dashboard = try url("https://portal.xeniacloud.eu/index.php/apps/dashboard/")

        XCTAssertFalse(viewController.shouldRestartLoginFlow(for: flow))
        XCTAssertTrue(viewController.shouldRestartLoginFlow(for: dashboard))
        XCTAssertTrue(viewController.shouldRestartLoginFlow(for: dashboard))
        XCTAssertFalse(viewController.shouldRestartLoginFlow(for: dashboard))
    }

    // MARK: - Wiring

    @MainActor
    func testAuthenticationViewControllerImplementsResponseDelegateSelector() {
        let viewController = AuthenticationViewController(serverUrl: LoginViewController.xeniaCloudServerURL)

        XCTAssertTrue(viewController.responds(to: NSSelectorFromString("webView:decidePolicyForNavigationResponse:decisionHandler:")))
    }

    @MainActor
    func testPrivacyViewControllerImplementsDelegateSelector() throws {
        let viewController = PrivacyStatementViewController(url: try url(privacyURL))

        XCTAssertTrue(viewController.responds(to: NSSelectorFromString("webView:decidePolicyForNavigationAction:decisionHandler:")))
        XCTAssertEqual(viewController.navigationPolicy.rule, XeniaWebNavigationPolicy.singlePage(url: try url(privacyURL)).rule)
    }

    @MainActor
    func testPrivacyViewControllerHidesSiteChrome() throws {
        let script = PrivacyStatementViewController.hideSiteChromeScript

        for selector in ["#site-header", "#site-footer", "#xenia-footer", ".cmplz-cookiebanner", ".cmplz-manage-consent"] {
            XCTAssertTrue(script.contains(selector), selector)
        }

        XCTAssertTrue(script.contains("display: none !important"))
        XCTAssertFalse(script.contains("#cmplz-document"), "The statement itself must stay visible")

        let viewController = PrivacyStatementViewController(url: try url(privacyURL))
        viewController.loadViewIfNeeded()

        let scripts = try XCTUnwrap(viewController.webView?.configuration.userContentController.userScripts)
        XCTAssertTrue(scripts.contains { $0.source == script && $0.injectionTime == .atDocumentStart })
    }
}
