import Foundation

enum PluginSource {
    static let header = "// Installed by Agent Notify. Uninstall it from the app; edits are overwritten."

    @Sendable static func openCode(command: String) -> String {
        """
        \(header)
        import { spawn } from "node:child_process"

        const COMMAND = \(JSONText.quote(command))

        function send(event, cwd) {
          try {
            const child = spawn(COMMAND, ["hook", "opencode", event], {
              detached: true,
              stdio: ["pipe", "ignore", "ignore"],
            })
            child.on("error", () => {})
            child.stdin.on("error", () => {})
            child.stdin.end(JSON.stringify({ cwd }))
            child.unref()
          } catch {}
        }

        export const AgentNotify = async ({ directory }) => {
          const children = new Set()
          const active = new Set()

          const finish = (id) => {
            if (active.delete(id) && !children.has(id)) send("finished", directory)
          }

          return {
            event: async ({ event }) => {
              const props = event.properties ?? {}
              const id = props.sessionID ?? props.info?.id
              switch (event.type) {
                case "session.created":
                  if (props.info?.parentID) children.add(id)
                  break
                case "session.deleted":
                  children.delete(id)
                  active.delete(id)
                  break
                case "session.error":
                  if (props.error?.name === "MessageAbortedError") active.delete(id)
                  break
                case "session.status":
                  if (props.status?.type === "idle") finish(id)
                  else active.add(id)
                  break
                case "session.idle":
                  finish(id)
                  break
                case "permission.asked":
                case "permission.updated":
                  send("permission", directory)
                  break
              }
            },
          }
        }

        """
    }

    @Sendable static func pi(command: String) -> String {
        """
        \(header)
        import { spawn } from "node:child_process"

        const COMMAND = \(JSONText.quote(command))

        export default function (pi: any) {
          pi.on("agent_settled", (event: any) => {
            if (event?.aborted) return
            try {
              const child = spawn(COMMAND, ["hook", "pi", "finished"], {
                detached: true,
                stdio: ["pipe", "ignore", "ignore"],
              })
              child.on("error", () => {})
              child.stdin.on("error", () => {})
              child.stdin.end(JSON.stringify({ cwd: process.cwd() }))
              child.unref()
            } catch {}
          })
        }

        """
    }
}
