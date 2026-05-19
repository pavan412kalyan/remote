import Foundation
import os

enum RemoteLogger {
    private static let logger = Logger(subsystem: "com.pavankalyanreddythota.firetvremote", category: "Remote")

    static func debug(_ message: String) {
        logger.debug("\(message, privacy: .public)")
        print("[FireRemote][DEBUG] \(message)")
    }

    static func info(_ message: String) {
        logger.info("\(message, privacy: .public)")
        print("[FireRemote][INFO] \(message)")
    }

    static func error(_ message: String) {
        logger.error("\(message, privacy: .public)")
        print("[FireRemote][ERROR] \(message)")
    }
}
