import Dispatch
import Foundation

struct CommandResult: Sendable {
    let status: Int32
    let output: String

    func requireSuccess(_ command: String) throws {
        guard status == 0 else {
            let detail = output.isEmpty ? "exit status \(status)" : output
            throw MocatError.commandFailed("\(command): \(detail)")
        }
    }
}

enum CommandRunner {
    static func run(_ executable: String, _ arguments: [String], directory: String? = nil) throws -> CommandResult {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = pipe
        process.standardError = pipe
        var environment = ProcessInfo.processInfo.environment
        environment["LC_ALL"] = "C"
        process.environment = environment
        if let directory {
            process.currentDirectoryURL = URL(fileURLWithPath: directory, isDirectory: true)
        }
        try process.run()
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return CommandResult(
            status: process.terminationStatus,
            output: String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    static func runAsync(_ executable: String, _ arguments: [String], directory: String? = nil) async throws -> CommandResult {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(with: Result { try run(executable, arguments, directory: directory) })
            }
        }
    }
}
