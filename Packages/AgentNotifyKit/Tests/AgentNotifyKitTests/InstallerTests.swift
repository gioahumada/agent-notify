import XCTest
@testable import AgentNotifyKit

final class InstallerTests: XCTestCase {
    private var home: URL!
    private var installer: Installer!

    override func setUpWithError() throws {
        home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        installer = Installer(home: home, command: "/Users/o'neil/Agent Notify/bin/agent-notify",
                              backups: home.appendingPathComponent("Backups"))
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: home) }

    private func put(_ text: String, _ agent: Agent) throws {
        let url = installer.configURL(agent)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func text(_ agent: Agent) throws -> String { try String(contentsOf: installer.configURL(agent), encoding: .utf8) }

    func testEveryAgentRoundTripsFromNothing() throws {
        for agent in Agent.all {
            XCTAssertEqual(try installer.state(agent), .notInstalled, agent.id)
            try installer.install(agent)
            let first = try text(agent)
            XCTAssertEqual(try installer.state(agent), .installed, agent.id)
            try installer.install(agent)
            XCTAssertEqual(try text(agent), first, "\(agent.id): reinstalling must not duplicate")
            try installer.uninstall(agent)
            XCTAssertEqual(try installer.state(agent), .notInstalled, agent.id)
        }
    }

    func testOtherSettingsAndHooksSurviveByteForByte() throws {
        let original = """
        {
          "zeta": 1.0,
          "url": "https:\\/\\/x.dev\\/\\u00e9",
          "hooks": {
            "Stop": [
              {
                "hooks": [
                  {
                    "type": "command",
                    "command": "other"
                  }
                ]
              }
            ],
            "Empty": []
          },
          "alpha": {}
        }

        """
        for id in ["claude", "codex", "gemini", "droid"] {
            let agent = Agent.named(id)!
            try put(original, agent)
            try installer.install(agent)
            XCTAssertTrue(try text(agent).contains("\"other\""))
            try installer.uninstall(agent)
            XCTAssertEqual(try text(agent), original, id)
        }
        XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath: home.appendingPathComponent("Backups").path).isEmpty)
    }

    func testOwnHandlerInsideSharedGroupIsRemovedAlone() throws {
        let agent = Agent.named("claude")!
        try put(#"{"hooks":{"Stop":[{"hooks":[{"command":"a"},{"command":"'/x/Agent Notify/bin/agent-notify' hook claude old"}]}]}}"#, agent)
        XCTAssertEqual(try installer.state(agent), .outdated)
        try installer.uninstall(agent)
        let root = try JSONDocument(data: Data(try text(agent).utf8)).root
        XCTAssertEqual(root["hooks"]?["Stop"]?.arrayValue?.first?["hooks"]?.arrayValue?.count, 1)
    }

    func testInvalidOrUnexpectedFilesAreLeftAlone() throws {
        let agent = Agent.named("claude")!
        for bad in ["{ // comment\n}", "[]", #"{"hooks":[]}"#, #"{"hooks":{"Stop":{}}}"#] {
            try put(bad, agent)
            XCTAssertThrowsError(try installer.install(agent), bad)
            XCTAssertEqual(try text(agent), bad)
        }
        let plugin = Agent.named("opencode")!
        try put("// mine", plugin)
        XCTAssertThrowsError(try installer.install(plugin))
        XCTAssertThrowsError(try installer.uninstall(plugin))
        XCTAssertEqual(try text(plugin), "// mine")
    }

    func testSymlinkAndPermissionsArePreserved() throws {
        let agent = Agent.named("claude")!
        let real = home.appendingPathComponent("dotfiles.json")
        try Data("{}".utf8).write(to: real)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: real.path)
        let link = installer.configURL(agent)
        try FileManager.default.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        try installer.install(agent)
        XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: link.path), real.path)
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: real.path)[.posixPermissions] as? Int, 0o600)
        XCTAssertTrue(try String(contentsOf: real, encoding: .utf8).contains("hook claude finished"))
    }

    func testHookCommandRunsInShellAndDrainsInputWhenAppIsMissing() throws {
        for id in ["claude", "antigravity"] {
            let agent = Agent.named(id)!
            guard case .hooks(let spec) = agent.integration else { return XCTFail() }
            let shell = Process()
            shell.executableURL = URL(fileURLWithPath: "/bin/sh")
            shell.arguments = ["-c", installer.hookCommand(agent, spec, .finished)]
            let input = Pipe(), output = Pipe()
            shell.standardInput = input
            shell.standardOutput = output
            try shell.run()
            input.fileHandleForWriting.write(Data(#"{"cwd":"/tmp"}"#.utf8))
            try input.fileHandleForWriting.close()
            shell.waitUntilExit()
            XCTAssertEqual(shell.terminationStatus, 0)
            let printed = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            XCTAssertEqual(printed, id == "claude" ? "" : "{\"decision\":\"stop\"}\n")
        }
    }
}
