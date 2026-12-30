import XCTest
@testable import AgentNotifyKit

final class SocketTests: XCTestCase {
    func testDeliversConcurrentRequestsAndRejectsSecondServer() throws {
        let url = URL(fileURLWithPath: "/tmp/an-\(UUID().uuidString.prefix(8)).sock")
        FileManager.default.createFile(atPath: url.path, contents: nil)
        let received = expectation(description: "all")
        received.expectedFulfillmentCount = 20
        let server = try NoticeServer(url: url) { _ in received.fulfill() }
        XCTAssertThrowsError(try NoticeServer(url: url) { _ in })
        DispatchQueue.concurrentPerform(iterations: 20) { index in
            do { try NoticeSocket.send(NoticeRequest(agent: "pi", message: "\(index)"), to: url) } catch { XCTFail("\(error)") }
        }
        wait(for: [received], timeout: 5)
        server.stop()
        XCTAssertThrowsError(try NoticeSocket.send(NoticeRequest(), to: url))
    }

    func testProjectName() {
        XCTAssertEqual(NoticeRequest.project(fromHookPayload: Data(#"{"cwd":"/a/web app"}"#.utf8)), "web app")
        XCTAssertEqual(NoticeRequest.project(fromHookPayload: Data(#"{"workspacePaths":["/a/b"]}"#.utf8)), "b")
        XCTAssertNil(NoticeRequest.project(fromHookPayload: Data()))
    }
}
