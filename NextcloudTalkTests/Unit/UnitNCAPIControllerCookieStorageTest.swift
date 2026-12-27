//
// SPDX-FileCopyrightText: 2026 XeniaTech
// SPDX-License-Identifier: GPL-3.0-or-later
//

import XCTest
@testable import NextcloudTalk

final class UnitNCAPIControllerCookieStorageTest: XCTestCase {

    // XEN-609: releasing the cookie storage while a request still reads it crashes in CFNetwork
    func testRemovingSessionManagersKeepsAnEmptiedCookieStorage() throws {
        let account = TalkAccount()
        account.accountId = "cookie-storage-\(UUID().uuidString)"

        let cookieStorage = NCAPIController.sharedInstance().getHTTPCookieStorage(forAccountId: account.accountId)
        let cookie = try XCTUnwrap(HTTPCookie(properties: [.name: "session", .value: "1", .domain: "localhost", .path: "/"]))
        cookieStorage.setCookie(cookie)

        NCAPIController.sharedInstance().removeAPISessionManager(forAccount: account)

        XCTAssertTrue(cookieStorage === NCAPIController.sharedInstance().getHTTPCookieStorage(forAccountId: account.accountId))
        XCTAssertEqual(cookieStorage.cookies?.count ?? 0, 0)
    }

    // XEN-609: the unregister request runs while the account's cookies are deleted, so it must not read them
    func testUnregisterSessionManagerUsesNoCookieStorage() {
        let sessionManager = NCAPIController.sharedInstance().cookielessAPISessionManager(authHeader: "Basic dGVzdA==")

        XCTAssertNil(sessionManager.session.configuration.httpCookieStorage)
        XCTAssertEqual(sessionManager.value(forHTTPHeaderField: "Authorization"), "Basic dGVzdA==")
    }
}
