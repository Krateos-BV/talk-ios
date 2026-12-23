//
// SPDX-FileCopyrightText: 2026 Nextcloud GmbH and Nextcloud contributors
// SPDX-License-Identifier: GPL-3.0-or-later
//

import XCTest
import Foundation
@testable import NextcloudTalk

final class IntegrationNCCallController: TestBase {

    func testCallJoinLeave() async throws {
        let activeAccount = NCDatabaseManager.sharedInstance().activeAccount()
        let room = try await createUniqueRoom(prefix: "NCCallController", withAccount: activeAccount)
        let roomController = try await joinRoom(withToken: room.token, withAccount: activeAccount)

        let callControllerDelegate = NCCallControllerDelegateMock()
        let callController = NCCallController(delegate: callControllerDelegate, room: room, account: activeAccount, isAudioOnly: false, userSessionId: roomController.userSessionId, voiceChatMode: true)

        callController.startCall()
        await fulfillment(of: [callControllerDelegate.expectationDidJoin], timeout: TestConstants.timeoutShort)

        // The server only lists sessions which pinged within the last 30 seconds. Joining a call does not
        // ping, the first signaling pull does, and it is sent right after joining. When creating the call
        // controller blocked for longer than that (audio setup on a CI virtual machine), our session is
        // only listed once that pull reached the server, so ask until it is there.
        let deadline = Date().addingTimeInterval(TestConstants.timeoutShort)
        var foundOwnSession = false

        repeat {
            foundOwnSession = await isSessionInCall(roomController.userSessionId, inRoom: room.token, forAccount: activeAccount)

            if !foundOwnSession {
                try await Task.sleep(for: .seconds(1))
            }
        } while !foundOwnSession && Date() < deadline

        // Check if we find our own session in the call
        XCTAssertTrue(foundOwnSession)

        callController.leaveCall(forAll: true)
        await fulfillment(of: [callControllerDelegate.expectationDidEndCall], timeout: TestConstants.timeoutShort)
    }

    private func isSessionInCall(_ sessionId: String, inRoom token: String, forAccount account: TalkAccount) async -> Bool {
        await withCheckedContinuation { continuation in
            NCAPIController.sharedInstance().getPeersForCall(inRoom: token, forAccount: account) { peers, error, statusCode in
                XCTAssertEqual(statusCode, 0)
                XCTAssertNil(error)

                let found = peers?.contains(where: { ($0 as [String: Any])["sessionId"] as? String == sessionId }) ?? false
                continuation.resume(returning: found)
            }
        }
    }

}
