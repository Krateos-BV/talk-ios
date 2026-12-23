//
// SPDX-FileCopyrightText: 2026 Krateos B.V.
// SPDX-License-Identifier: GPL-3.0-or-later
//

import XCTest
@testable import NextcloudTalk

/// XEN-563: QR codes, login links and imported accounts must not sign in to another server than the portal.
final class UnitXeniaLoginServerTest: XCTestCase {

    private func loginServer(_ address: String, unlocked: Bool = false) -> String? {
        LoginViewController.loginServer(for: address, unlocked: unlocked)
    }

    func testPortalIsAcceptedInItsCanonicalForm() {
        for address in ["https://portal.xeniacloud.eu",
                        "https://portal.xeniacloud.eu/",
                        "https://Portal.XeniaCloud.eu",
                        "HTTPS://portal.xeniacloud.eu",
                        "https://portal.xeniacloud.eu:443"] {
            XCTAssertEqual(loginServer(address), LoginViewController.xeniaCloudServerURL, address)
        }
    }

    func testOtherServersAreRefused() {
        for address in ["https://cloud.example.com",
                        "http://portal.xeniacloud.eu",
                        "portal.xeniacloud.eu",
                        "https://portal.xeniacloud.eu.example.com",
                        "https://example.com/portal.xeniacloud.eu",
                        "https://portal.xeniacloud.eu@example.com",
                        "https://user:password@portal.xeniacloud.eu",
                        "https://portal.xeniacloud.eu:8443",
                        "https://portal.xeniacloud.eu/nextcloud",
                        "https://portal.xeniacloud.eu?next=https://example.com",
                        "https://auth.xeniacloud.eu",
                        ""] {
            XCTAssertNil(loginServer(address), address)
        }
    }

    func testTheUITestsCanUseTheirLocalServer() {
        XCTAssertEqual(loginServer("http://localhost:8080", unlocked: true), "http://localhost:8080")
    }
}
