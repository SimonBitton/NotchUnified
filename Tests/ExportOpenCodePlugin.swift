import Foundation
@main struct ExportOpenCodePlugin {
    static func main() throws {
        let value = CommandLine.arguments.contains("--v2") ? try OpenCodeHooks.pluginV2(helper: "/usr/bin/true") : try OpenCodeHooks.plugin(helper: "/usr/bin/true")
        try value.write(toFile: CommandLine.arguments[1], atomically: true, encoding: .utf8)
    }
}
