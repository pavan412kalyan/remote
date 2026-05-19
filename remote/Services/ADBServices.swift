import Foundation
import Network
import Security
import CryptoKit

final class ADBSessionRegistry {
    static let shared = ADBSessionRegistry()
    private var clients: [String: ADBClient] = [:]
    private let lock = NSLock()

    func client(for device: FireTVDevice) -> ADBClient {
        let key = "\(device.host):\(device.port)"
        lock.lock()
        defer { lock.unlock() }
        if let client = clients[key] {
            return client
        }
        let client = ADBClient(host: device.host, port: device.port)
        clients[key] = client
        return client
    }

    func remove(_ device: FireTVDevice) {
        let key = "\(device.host):\(device.port)"
        lock.lock()
        clients[key] = nil
        lock.unlock()
    }
}

actor ADBConnectionService: FireTVConnectionService {
    private var currentState: ConnectionState = .idle
    private let registry: ADBSessionRegistry

    init(registry: ADBSessionRegistry = .shared) {
        self.registry = registry
    }

    var state: ConnectionState { currentState }

    func connect(to device: FireTVDevice) async throws {
        RemoteLogger.info("ADBConnectionService connect \(device.host):\(device.port)")
        currentState = .connecting(device)
        do {
            let client = registry.client(for: device)
            try await client.connect()
            currentState = .connected(device)
            RemoteLogger.info("ADBConnectionService connected \(device.host):\(device.port)")
        } catch ADBError.authorizationRequired {
            RemoteLogger.info("ADBConnectionService authorization required \(device.host):\(device.port)")
            currentState = .pairingRequired(device)
            throw RemoteServiceError.pairingRequired
        } catch {
            RemoteLogger.error("ADBConnectionService failed \(device.host):\(device.port): \(error.localizedDescription)")
            currentState = .failed(error.localizedDescription)
            throw error
        }
    }

    func pair(device: FireTVDevice, code: String) async throws {
        try await connect(to: device)
    }

    func disconnect() async {
        currentState = .disconnected
    }
}

struct ADBRemoteCommandService: RemoteCommandService {
    private let registry: ADBSessionRegistry

    init(registry: ADBSessionRegistry = .shared) {
        self.registry = registry
    }

    func send(_ command: RemoteCommand, to device: FireTVDevice) async throws {
        RemoteLogger.info("ADB command send \(command.label) to \(device.host):\(device.port)")
        let client = registry.client(for: device)
        try await client.connect()
        try await client.shell(command.adbShellCommand)
        RemoteLogger.info("ADB command completed \(command.label)")
    }
}

private extension RemoteCommand {
    var adbShellCommand: String {
        switch self {
        case .up: "input keyevent 19"
        case .down: "input keyevent 20"
        case .left: "input keyevent 21"
        case .right: "input keyevent 22"
        case .select: "input keyevent 23"
        case .back: "input keyevent 4"
        case .home: "input keyevent 3"
        case .menu: "input keyevent 82"
        case .playPause: "input keyevent 85"
        case .rewind: "input keyevent 89"
        case .fastForward: "input keyevent 90"
        case .volumeUp: "input keyevent 24"
        case .volumeDown: "input keyevent 25"
        case .mute: "input keyevent 164"
        case .channelUp: "input keyevent 166"
        case .channelDown: "input keyevent 167"
        case .inputText(let text): "input text \(text.adbEscapedInputText)"
        case .launchApp(let package): "monkey -p \(package) -c android.intent.category.LAUNCHER 1"
        case .power: "input keyevent 26"
        case .customKeyCode(let code): "input keyevent \(code)"
        }
    }
}

private extension String {
    var adbEscapedInputText: String {
        replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: " ", with: "%s")
            .replacingOccurrences(of: "'", with: "\\'")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "&", with: "\\&")
            .replacingOccurrences(of: "|", with: "\\|")
            .replacingOccurrences(of: ";", with: "\\;")
    }
}

enum ADBError: LocalizedError {
    case invalidPort
    case connectionClosed
    case invalidPacket
    case authorizationRequired
    case keyGenerationFailed
    case publicKeyExportFailed
    case signatureFailed
    case shellFailed(String)
    case timedOut(String)

    var errorDescription: String? {
        switch self {
        case .invalidPort: "Invalid ADB port."
        case .connectionClosed: "ADB connection closed."
        case .invalidPacket: "Invalid ADB response."
        case .authorizationRequired: "Look at your Fire TV and approve the ADB debugging prompt, then tap Retry."
        case .keyGenerationFailed: "Could not create an ADB authentication key."
        case .publicKeyExportFailed: "Could not export the ADB public key."
        case .signatureFailed: "Could not sign the ADB authentication challenge."
        case .shellFailed(let message): message
        case .timedOut(let stage): "ADB timed out during \(stage)."
        }
    }
}

actor ADBClient {
    private let host: String
    private let port: Int
    private var connection: NWConnection?
    private var isAuthorized = false
    private var nextLocalID: UInt32 = 1
    private let keyStore = ADBKeyStore()

    init(host: String, port: Int) {
        self.host = host
        self.port = port
    }

    func connect() async throws {
        if connection != nil && isAuthorized { return }
        RemoteLogger.info("ADBClient connect start \(host):\(port)")
        connection?.cancel()
        connection = nil
        isAuthorized = false
        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(port)) else {
            throw ADBError.invalidPort
        }

        let connection = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: .tcp)
        self.connection = connection
        try await withTimeout(seconds: 4, stage: "TCP connect") {
            try await connection.startAndWait()
        }
        RemoteLogger.info("ADBClient TCP ready \(host):\(port)")

        try await send(ADBPacket(command: .cnxn, arg0: 0x01000000, arg1: 4096, payload: Data("host::fire-remote".utf8)))
        RemoteLogger.debug("ADBClient sent CNXN")

        var didTrySignature = false
        for _ in 0..<4 {
            let packet = try await withTimeout(seconds: 4, stage: "ADB authorization") {
                try await self.readPacket()
            }
            RemoteLogger.debug("ADBClient received \(packet.command.name) arg0=\(packet.arg0) arg1=\(packet.arg1) payload=\(packet.payload.count)")
            switch packet.command {
            case .cnxn:
                isAuthorized = true
                RemoteLogger.info("ADBClient authorized \(host):\(port)")
                return
            case .auth where packet.arg0 == ADBAuthType.token.rawValue && !didTrySignature:
                RemoteLogger.info("ADBClient signing auth token")
                let signature = try keyStore.sign(token: packet.payload)
                try await send(ADBPacket(command: .auth, arg0: ADBAuthType.signature.rawValue, arg1: 0, payload: signature))
                didTrySignature = true
            case .auth where packet.arg0 == ADBAuthType.token.rawValue:
                RemoteLogger.info("ADBClient sending public key; approve prompt on TV")
                let publicKey = try keyStore.adbPublicKey()
                try await send(ADBPacket(command: .auth, arg0: ADBAuthType.publicKey.rawValue, arg1: 0, payload: publicKey))
                connection.cancel()
                self.connection = nil
                throw ADBError.authorizationRequired
            case .auth:
                RemoteLogger.info("ADBClient received AUTH type \(packet.arg0); sending public key")
                let publicKey = try keyStore.adbPublicKey()
                try await send(ADBPacket(command: .auth, arg0: ADBAuthType.publicKey.rawValue, arg1: 0, payload: publicKey))
                connection.cancel()
                self.connection = nil
                throw ADBError.authorizationRequired
            default:
                throw ADBError.invalidPacket
            }
        }

        connection.cancel()
        self.connection = nil
        throw ADBError.authorizationRequired
    }

    func shell(_ command: String) async throws {
        RemoteLogger.info("ADB shell start: \(command)")
        try await connect()
        let localID = nextLocalID
        nextLocalID += 1

        try await send(ADBPacket(command: .open, arg0: localID, arg1: 0, payload: Data("shell:\(command)".utf8)))

        var remoteID: UInt32?
        var output = Data()

        while true {
            let packet = try await withTimeout(seconds: 4, stage: "ADB shell response") {
                try await self.readPacket()
            }
            RemoteLogger.debug("ADB shell received \(packet.command.name) local=\(packet.arg1) remote=\(packet.arg0) bytes=\(packet.payload.count)")
            switch packet.command {
            case .okay where packet.arg1 == localID:
                remoteID = packet.arg0
            case .wrte where packet.arg1 == localID:
                output.append(packet.payload)
                try await send(ADBPacket(command: .okay, arg0: localID, arg1: packet.arg0, payload: Data()))
            case .clse where packet.arg1 == localID:
                if let remoteID {
                    try? await send(ADBPacket(command: .clse, arg0: localID, arg1: remoteID, payload: Data()))
                }
                if let text = String(data: output, encoding: .utf8), text.lowercased().contains("error") {
                    throw ADBError.shellFailed(text)
                }
                RemoteLogger.info("ADB shell completed")
                return
            default:
                break
            }
        }
    }

    private func send(_ packet: ADBPacket) async throws {
        guard let connection else { throw ADBError.connectionClosed }
        try await connection.send(data: packet.encoded())
    }

    private func readPacket() async throws -> ADBPacket {
        guard let connection else { throw ADBError.connectionClosed }
        let header = try await connection.receiveExact(length: 24)
        let command = UInt32(littleEndianData: header[0..<4])
        let arg0 = UInt32(littleEndianData: header[4..<8])
        let arg1 = UInt32(littleEndianData: header[8..<12])
        let length = UInt32(littleEndianData: header[12..<16])
        let checksum = UInt32(littleEndianData: header[16..<20])
        let magic = UInt32(littleEndianData: header[20..<24])
        guard command ^ 0xffffffff == magic,
              let adbCommand = ADBCommand(rawValue: command) else {
            throw ADBError.invalidPacket
        }
        let payload = length == 0 ? Data() : try await connection.receiveExact(length: Int(length))
        guard payload.adbChecksum == checksum else { throw ADBError.invalidPacket }
        return ADBPacket(command: adbCommand, arg0: arg0, arg1: arg1, payload: payload)
    }

    private func withTimeout<T>(seconds: TimeInterval, stage: String, operation: @escaping () async throws -> T) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                try await operation()
            }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                throw ADBError.timedOut(stage)
            }
            guard let result = try await group.next() else {
                throw ADBError.timedOut(stage)
            }
            group.cancelAll()
            return result
        }
    }
}

private enum ADBCommand: UInt32 {
    case sync = 0x434e5953
    case cnxn = 0x4e584e43
    case auth = 0x48545541
    case open = 0x4e45504f
    case okay = 0x59414b4f
    case clse = 0x45534c43
    case wrte = 0x45545257

    var name: String {
        switch self {
        case .sync: "SYNC"
        case .cnxn: "CNXN"
        case .auth: "AUTH"
        case .open: "OPEN"
        case .okay: "OKAY"
        case .clse: "CLSE"
        case .wrte: "WRTE"
        }
    }
}

private enum ADBAuthType: UInt32 {
    case token = 1
    case signature = 2
    case publicKey = 3
}

private struct ADBPacket {
    let command: ADBCommand
    let arg0: UInt32
    let arg1: UInt32
    let payload: Data

    func encoded() -> Data {
        var data = Data()
        data.appendLittleEndian(command.rawValue)
        data.appendLittleEndian(arg0)
        data.appendLittleEndian(arg1)
        data.appendLittleEndian(UInt32(payload.count))
        data.appendLittleEndian(payload.adbChecksum)
        data.appendLittleEndian(command.rawValue ^ 0xffffffff)
        data.append(payload)
        return data
    }
}

private extension Data {
    var adbChecksum: UInt32 {
        reduce(UInt32(0)) { $0 &+ UInt32($1) }
    }

    mutating func appendLittleEndian(_ value: UInt32) {
        var littleEndian = value.littleEndian
        append(Data(bytes: &littleEndian, count: MemoryLayout<UInt32>.size))
    }
}

private extension UInt32 {
    init(littleEndianData data: Data.SubSequence) {
        self = data.enumerated().reduce(UInt32(0)) { partial, element in
            partial | (UInt32(element.element) << UInt32(element.offset * 8))
        }
    }
}

private extension NWConnection {
    func startAndWait() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let queue = DispatchQueue(label: "fire-remote.adb.connection")
            let resumer = ContinuationResumer(continuation)
            stateUpdateHandler = { state in
                switch state {
                case .ready:
                    resumer.resume()
                case .failed(let error):
                    resumer.resume(throwing: error)
                default:
                    break
                }
            }
            start(queue: queue)
        }
    }

    func send(data: Data) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            send(content: data, completion: .contentProcessed { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            })
        }
    }

    func receiveExact(length: Int) async throws -> Data {
        var output = Data()
        while output.count < length {
            let chunk = try await receive(minimumIncompleteLength: length - output.count, maximumLength: length - output.count)
            guard !chunk.isEmpty else { throw ADBError.connectionClosed }
            output.append(chunk)
        }
        return output
    }

    private func receive(minimumIncompleteLength: Int, maximumLength: Int) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            receive(minimumIncompleteLength: minimumIncompleteLength, maximumLength: maximumLength) { data, _, isComplete, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let data {
                    continuation.resume(returning: data)
                } else if isComplete {
                    continuation.resume(returning: Data())
                } else {
                    continuation.resume(throwing: ADBError.connectionClosed)
                }
            }
        }
    }
}

private final class ContinuationResumer<T> {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T, Error>?

    init(_ continuation: CheckedContinuation<T, Error>) {
        self.continuation = continuation
    }

    func resume(returning value: T) {
        lock.lock()
        let continuation = continuation
        self.continuation = nil
        lock.unlock()
        continuation?.resume(returning: value)
    }

    func resume(throwing error: Error) {
        lock.lock()
        let continuation = continuation
        self.continuation = nil
        lock.unlock()
        continuation?.resume(throwing: error)
    }
}

private extension ContinuationResumer where T == Void {
    func resume() {
        resume(returning: ())
    }
}

private final class ADBKeyStore {
    private let privateTag = "com.pavankalyanreddythota.firetvremote.adb.private".data(using: .utf8)!
    private let publicTag = "com.pavankalyanreddythota.firetvremote.adb.public".data(using: .utf8)!

    func sign(token: Data) throws -> Data {
        let key = try privateKey()
        guard let signature = SecKeyCreateSignature(
            key,
            .rsaSignatureDigestPKCS1v15SHA1,
            token as CFData,
            nil
        ) else {
            throw ADBError.signatureFailed
        }
        return signature as Data
    }

    func adbPublicKey() throws -> Data {
        let key = try publicKey()
        var error: Unmanaged<CFError>?
        guard let raw = SecKeyCopyExternalRepresentation(key, &error) as Data? else {
            throw ADBError.publicKeyExportFailed
        }
        guard let rsa = RSAPublicKeyParser.parse(raw) else {
            throw ADBError.publicKeyExportFailed
        }
        return try AndroidADBPuplicKeyEncoder.encode(modulus: rsa.modulus, exponent: rsa.exponent)
    }

    private func privateKey() throws -> SecKey {
        if let existing = findKey(tag: privateTag, keyClass: kSecAttrKeyClassPrivate) {
            return existing
        }
        try generateKeyPair()
        guard let key = findKey(tag: privateTag, keyClass: kSecAttrKeyClassPrivate) else {
            throw ADBError.keyGenerationFailed
        }
        return key
    }

    private func publicKey() throws -> SecKey {
        if let existing = findKey(tag: publicTag, keyClass: kSecAttrKeyClassPublic) {
            return existing
        }
        _ = try privateKey()
        guard let key = findKey(tag: publicTag, keyClass: kSecAttrKeyClassPublic) else {
            throw ADBError.keyGenerationFailed
        }
        return key
    }

    private func generateKeyPair() throws {
        let privateAttributes: [String: Any] = [
            kSecAttrIsPermanent as String: true,
            kSecAttrApplicationTag as String: privateTag
        ]
        let publicAttributes: [String: Any] = [
            kSecAttrIsPermanent as String: true,
            kSecAttrApplicationTag as String: publicTag
        ]
        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeySizeInBits as String: 2048,
            kSecPrivateKeyAttrs as String: privateAttributes,
            kSecPublicKeyAttrs as String: publicAttributes
        ]

        var error: Unmanaged<CFError>?
        guard SecKeyCreateRandomKey(attributes as CFDictionary, &error) != nil else {
            throw ADBError.keyGenerationFailed
        }
    }

    private func findKey(tag: Data, keyClass: CFString) -> SecKey? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassKey,
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: keyClass,
            kSecAttrApplicationTag as String: tag,
            kSecReturnRef as String: true
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess else { return nil }
        return (item as! SecKey)
    }
}

private enum AndroidADBPuplicKeyEncoder {
    static func encode(modulus: Data, exponent: UInt32) throws -> Data {
        let modulusBytes = modulus.leftPadded(to: 256)
        let n = BigUInt(wordsLittleEndian: modulusBytes.reversed().chunkedUInt32LittleEndian())
        let rr = BigUInt.powerOfTwoModulo(exponent: 4096, modulus: n)
        let rrBytes = rr.littleEndianBytes(count: 256)
        let n0inv = n.words.first.map { modularInverseNegated($0) } ?? 0

        var data = Data()
        data.appendLittleEndian(64)
        data.appendLittleEndian(n0inv)
        data.append(contentsOf: modulusBytes.reversed())
        data.append(rrBytes)
        data.appendLittleEndian(exponent)
        let base64 = data.base64EncodedString()
        return Data("\(base64) fire-remote@ios\0".utf8)
    }

    private static func modularInverseNegated(_ value: UInt32) -> UInt32 {
        var t: Int64 = 0
        var newT: Int64 = 1
        var r: Int64 = 1 << 32
        var newR: Int64 = Int64(value)
        while newR != 0 {
            let quotient = r / newR
            (t, newT) = (newT, t - quotient * newT)
            (r, newR) = (newR, r - quotient * newR)
        }
        if t < 0 { t += 1 << 32 }
        return UInt32(truncatingIfNeeded: 0 &- UInt32(t))
    }
}

private struct BigUInt: Comparable {
    var words: [UInt32]

    init(wordsLittleEndian words: [UInt32]) {
        self.words = words
        normalize()
    }

    static func < (lhs: BigUInt, rhs: BigUInt) -> Bool {
        let left = lhs.normalizedWords
        let right = rhs.normalizedWords
        guard left.count == right.count else { return left.count < right.count }
        for index in stride(from: left.count - 1, through: 0, by: -1) {
            if left[index] != right[index] {
                return left[index] < right[index]
            }
        }
        return false
    }

    static func == (lhs: BigUInt, rhs: BigUInt) -> Bool {
        lhs.normalizedWords == rhs.normalizedWords
    }

    static func powerOfTwoModulo(exponent: Int, modulus: BigUInt) -> BigUInt {
        var value = BigUInt(wordsLittleEndian: [1])
        for _ in 0..<exponent {
            value.doubleModulo(modulus)
        }
        return value
    }

    mutating func doubleModulo(_ modulus: BigUInt) {
        var carry: UInt64 = 0
        for index in words.indices {
            let doubled = UInt64(words[index]) * 2 + carry
            words[index] = UInt32(doubled & 0xffffffff)
            carry = doubled >> 32
        }
        if carry > 0 { words.append(UInt32(carry)) }
        normalize()
        if self >= modulus {
            subtract(modulus)
        }
    }

    mutating func subtract(_ other: BigUInt) {
        var borrow: Int64 = 0
        for index in 0..<words.count {
            let rhs = index < other.words.count ? Int64(other.words[index]) : 0
            var value = Int64(words[index]) - rhs - borrow
            if value < 0 {
                value += 1 << 32
                borrow = 1
            } else {
                borrow = 0
            }
            words[index] = UInt32(value)
        }
        normalize()
    }

    func littleEndianBytes(count: Int) -> Data {
        var output = Data()
        for word in words {
            output.appendLittleEndian(word)
        }
        if output.count < count {
            output.append(Data(repeating: 0, count: count - output.count))
        }
        return output.prefix(count)
    }

    private var normalizedWords: [UInt32] {
        var copy = self
        copy.normalize()
        return copy.words
    }

    private mutating func normalize() {
        while words.count > 1 && words.last == 0 {
            words.removeLast()
        }
    }
}

private struct RSAPublicKeyParser {
    static func parse(_ data: Data) -> (modulus: Data, exponent: UInt32)? {
        let integers = ASN1IntegerReader.readIntegers(from: data)
        guard integers.count >= 2 else { return nil }
        let modulus = integers[0].dropLeadingZero()
        let exponentBytes = integers[1]
        let exponent = exponentBytes.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        return (modulus, exponent)
    }
}

private enum ASN1IntegerReader {
    static func readIntegers(from data: Data) -> [Data] {
        var result: [Data] = []
        read(data, integers: &result)
        return result
    }

    private static func read(_ data: Data, integers: inout [Data]) {
        var index = data.startIndex
        while index < data.endIndex {
            let tag = data[index]
            index += 1
            guard let length = readLength(data, index: &index), index + length <= data.endIndex else { return }
            let value = data[index..<index + length]
            if tag == 0x02 {
                integers.append(Data(value))
            } else if tag == 0x30 || tag == 0x03 {
                let nested = tag == 0x03 && value.first == 0 ? value.dropFirst() : value
                read(Data(nested), integers: &integers)
            }
            index += length
        }
    }

    private static func readLength(_ data: Data, index: inout Data.Index) -> Int? {
        guard index < data.endIndex else { return nil }
        let first = data[index]
        index += 1
        if first & 0x80 == 0 {
            return Int(first)
        }
        let count = Int(first & 0x7f)
        guard count > 0, index + count <= data.endIndex else { return nil }
        var length = 0
        for byte in data[index..<index + count] {
            length = (length << 8) | Int(byte)
        }
        index += count
        return length
    }
}

private extension Data {
    func leftPadded(to count: Int) -> Data {
        if self.count >= count { return suffix(count) }
        return Data(repeating: 0, count: count - self.count) + self
    }

    func dropLeadingZero() -> Data {
        if first == 0 {
            return dropFirst()
        }
        return self
    }
}

private extension ReversedCollection<Data> {
    func chunkedUInt32LittleEndian() -> [UInt32] {
        var words: [UInt32] = []
        var current: UInt32 = 0
        var shift: UInt32 = 0
        for byte in self {
            current |= UInt32(byte) << shift
            shift += 8
            if shift == 32 {
                words.append(current)
                current = 0
                shift = 0
            }
        }
        if shift > 0 {
            words.append(current)
        }
        return words
    }
}
