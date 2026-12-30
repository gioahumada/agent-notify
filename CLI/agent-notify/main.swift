import AgentNotifyKit
import Darwin
import Foundation

let usage = """
Usage: agent-notify [AGENT] [--event finished|permission] [--message TEXT] [--icon PATH]
       agent-notify hook AGENT EVENT   (used by installed hooks; reads JSON from stdin)

  AGENT           \(Agent.all.map(\.id).joined(separator: ", "))
  --message TEXT  Text to show instead of the default
  --icon PATH     Image file to show instead of the agent's icon
"""

func fail(_ text: String) -> Never {
    fputs("agent-notify: \(text)\n", stderr)
    exit(2)
}

func readPayload() -> Data {
    guard isatty(STDIN_FILENO) == 0 else { return Data() }
    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 65536)
    let deadline = Date().addingTimeInterval(1)
    while deadline.timeIntervalSinceNow > 0 {
        var descriptor = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
        guard poll(&descriptor, 1, Int32(max(1, deadline.timeIntervalSinceNow * 1000))) > 0 else { break }
        let count = read(STDIN_FILENO, &buffer, buffer.count)
        guard count > 0 else { break }
        data.append(contentsOf: buffer[..<count])
    }
    return data
}

func launchApp() {
    guard let executable = Bundle.main.executableURL?.resolvingSymlinksInPath() else { return }
    let app = executable.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    guard app.pathExtension == "app" else { return }
    let open = Process()
    open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    open.arguments = ["-g", app.path, "--args", "--background"]
    try? open.run()
    open.waitUntilExit()
}

func deliver(_ request: NoticeRequest) -> Bool {
    if (try? NoticeSocket.send(request)) != nil { return true }
    launchApp()
    for _ in 0..<50 {
        usleep(100_000)
        if (try? NoticeSocket.send(request)) != nil { return true }
    }
    return false
}

var arguments = Array(CommandLine.arguments.dropFirst())[...]

if arguments.first == "hook" {
    arguments.removeFirst()
    guard arguments.count == 2, let agent = Agent.named(arguments[arguments.startIndex]),
          let event = AgentEvent(rawValue: arguments[arguments.startIndex + 1]) else { exit(0) }
    let project = NoticeRequest.project(fromHookPayload: readPayload())
    _ = deliver(NoticeRequest(agent: agent.id, event: event, project: project))
    exit(0)
}

var request = NoticeRequest()
while let argument = arguments.popFirst() {
    switch argument {
    case "--help", "-h":
        print(usage)
        exit(0)
    case "--message", "--icon", "--event":
        guard let value = arguments.popFirst(), !value.isEmpty else { fail("missing value for \(argument)") }
        if argument == "--message" {
            request.message = value
        } else if argument == "--event" {
            guard let event = AgentEvent(rawValue: value) else { fail("unknown event: \(value)") }
            request.event = event
        } else {
            let url = URL(fileURLWithPath: (value as NSString).expandingTildeInPath)
            guard FileManager.default.isReadableFile(atPath: url.path) else { fail("cannot read icon: \(value)") }
            request.iconPath = url.path
        }
    default:
        guard !argument.hasPrefix("-"), request.agent == nil else { fail("unknown argument: \(argument)\n\(usage)") }
        request.agent = Agent.named(argument)?.id
    }
}
guard deliver(request) else {
    fputs("agent-notify: could not reach the Agent Notify app\n", stderr)
    exit(1)
}
