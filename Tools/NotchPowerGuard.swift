import Foundation
import Darwin

@main struct NotchPowerGuard {
    static func main() {
        do {
            let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/NotchUnified/PowerGuard")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let lock = open(directory.appendingPathComponent("session.lock").path, O_CREAT | O_RDWR | O_NOFOLLOW, 0o600)
            guard lock >= 0 else { throw PowerGuardFailure("Verrou de session indisponible.") }
            defer { close(lock) }
            guard flock(lock, LOCK_EX | LOCK_NB) == 0 else { throw PowerGuardFailure("Une commande anti-veille est déjà en cours.") }
            defer { flock(lock, LOCK_UN) }
            let core = PowerGuardCore(directory: directory, system: NativeGuardSystem())
            let args = Array(CommandLine.arguments.dropFirst())
            switch args.first {
            case "start":
                guard args.count == 2 else { throw PowerGuardFailure("Durée manquante.") }
                if args[1] == "infinite" { try core.start(seconds: nil) }
                else if let value = Double(args[1]) { try core.start(seconds: value) }
                else { throw PowerGuardFailure("Durée invalide.") }
            case "extend": guard args.count == 2, let value = Double(args[1]) else { throw PowerGuardFailure("Durée manquante.") }; try core.extend(seconds: value)
            case "end": try core.end()
            case "recover": try core.recover()
            case "status": break
            case "check":
                _ = try NativeGuardSystem.run("/usr/bin/sudo", ["-n", "-l", "/usr/bin/pmset", "-a", "disablesleep", "1"])
                _ = try NativeGuardSystem.run("/usr/bin/sudo", ["-n", "-l", "/usr/bin/pmset", "-a", "disablesleep", "0"])
            default: throw PowerGuardFailure("Commande inconnue.")
            }
            FileHandle.standardOutput.write(try JSONEncoder().encode(core.status()))
        } catch {
            let data = (try? JSONSerialization.data(withJSONObject: ["error": error.localizedDescription])) ?? Data()
            FileHandle.standardOutput.write(data); exit(1)
        }
    }
}
