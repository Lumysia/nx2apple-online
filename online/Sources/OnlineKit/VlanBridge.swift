import Foundation
import BurrowKit
import RoomServerKit
import Darwin
import BurrowModel

public enum VlanAddress {
    static let network: UInt32 = 0x0A0D_0000
    static let broadcast: UInt32 = 0x0A0D_FFFF
    static let roomServer: UInt32 = 0x0A0D_FFFC
    static let natCheck: UInt32 = 0x0A0D_FFFD
    static let natCheckSecondary: UInt32 = 0x0A0D_FFFE
    static let prefix: UInt16 = 16

    public static func of(slot: UInt16) -> UInt32 { network | (UInt32(slot) + 1) }

    public static func slot(of address: UInt32) -> UInt16? {
        guard address & 0xFFFF_0000 == network, address & 0xFFFF != 0, address & 0xFFFF < roomServer & 0xFFFF else { return nil }
        return UInt16(address & 0xFFFF - 1)
    }

    public static func isBroadcast(_ address: UInt32) -> Bool { address == broadcast || address == 0xFFFF_FFFF }

    public static func text(_ address: UInt32) -> String {
        [24, 16, 8, 0].map { String(address >> UInt32($0) & 0xFF) }.joined(separator: ".")
    }
}

enum RoomServerRoute: Equatable {
    case here
    case host(slot: UInt16)
    case nobody

    static func of(serving: Bool, members: [(slot: UInt16, host: Bool)]) -> Self {
        if serving { return .here }
        return members.first(where: \.host).map { .host(slot: $0.slot) } ?? .nobody
    }
}

enum VlanHeader {
    static let size = 12
    static let data: UInt8 = 0
    static let connect: UInt8 = 1
    static let hello: UInt8 = 2
    static let log: UInt8 = 3
    static let network: UInt8 = 4

    /// The game's network from now on: its address on the room's network and the bridge's port, or none (address 0).
    static func network(address: UInt32, relay: UInt16) -> [UInt8] {
        make(network, address: address, port: address == 0 ? 0 : relay, localPort: address == 0 ? 0 : VlanAddress.prefix)
    }

    static func make(_ kind: UInt8, address: UInt32, port: UInt16, localPort: UInt16) -> [UInt8] {
        [UInt8(ascii: "N"), UInt8(ascii: "V"), kind, 0]
            + withUnsafeBytes(of: address.bigEndian, Array.init)
            + withUnsafeBytes(of: port.bigEndian, Array.init)
            + withUnsafeBytes(of: localPort.bigEndian, Array.init)
    }

    static func read(_ bytes: [UInt8]) -> (kind: UInt8, address: UInt32, port: UInt16, localPort: UInt16)? {
        guard bytes.count >= size, bytes[0] == UInt8(ascii: "N"), bytes[1] == UInt8(ascii: "V") else { return nil }
        let address = bytes[4..<8].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        return (bytes[2], address, UInt16(bytes[8]) << 8 | UInt16(bytes[9]), UInt16(bytes[10]) << 8 | UInt16(bytes[11]))
    }
}

enum VlanFrame {
    static let headerSize = 2 * MemoryLayout<UInt16>.size

    static func make(toPort: UInt16, fromPort: UInt16) -> [UInt8] {
        withUnsafeBytes(of: toPort.bigEndian, Array.init) + withUnsafeBytes(of: fromPort.bigEndian, Array.init)
    }

    static func read(_ bytes: [UInt8]) -> (toPort: UInt16, fromPort: UInt16)? {
        guard bytes.count >= headerSize else { return nil }
        return (UInt16(bytes[0]) << 8 | UInt16(bytes[1]), UInt16(bytes[2]) << 8 | UInt16(bytes[3]))
    }
}

final class VlanBridge: @unchecked Sendable {
    static let protocolVersion = 1

    let port: UInt16
    let address: UInt32
    private let room: BurrowRoom
    private let udp: Int32
    private let listener: Int32
    private let queue = DispatchQueue(label: "io.github.lumysia.nx2apple-online.vlan")
    private var sources: [DispatchSourceRead] = []
    private var tasks: [Task<Void, Never>] = []
    private var inbox: UInt16 = 0
    private var gameSaidHello = false
    private var lines: [String] = []
    private var announced: [UInt16: (to: UInt32, port: UInt16)] = [:]
    private var waiting: [UInt16: CheckedContinuation<(to: UInt32, port: UInt16)?, Never>] = [:]
    private var serverPort: UInt16 = 0
    private var probes: Set<UInt16> = []
    private var stopped = false
    private var isClosed: Bool { queue.sync { stopped } }
    private let relay: RoomRelay?
    private var flows: [Peer: Flow] = [:]

    private struct Peer: Hashable {
        let address: UInt32
        let port: UInt16
    }

    private struct Traffic {
        var packets = 0
        var bytes = 0
        var first = 0

        mutating func add(_ size: Int) {
            if packets == 0 { first = size }
            packets += 1
            bytes += size
        }

        var summary: String { "\(packets)pkts/\(bytes)B first=\(first)B" }
    }

    private struct Flow {
        var sent = Traffic()
        var received = Traffic()
        var failed = 0
        var active = true
    }

    private enum Packet {
        case sent(Int), received(Int), failed
    }

    private func count(_ peer: Peer, _ packet: Packet) {
        queue.async {
            guard !self.stopped else { return }
            if self.flows.isEmpty { self.scheduleReport() }
            var flow = self.flows[peer] ?? Flow()
            switch packet {
            case .sent(let size): flow.sent.add(size)
            case .received(let size): flow.received.add(size)
            case .failed: flow.failed += 1
            }
            flow.active = true
            self.flows[peer] = flow
        }
    }

    private func scheduleReport() {
        queue.asyncAfter(deadline: .now() + 2) { [weak self] in self?.reportFlows() }
    }

    private func reportFlows() {
        for (peer, flow) in flows {
            let ended = stopped || !flow.active
            say("UDP peer=\(VlanAddress.text(peer.address)):\(peer.port) sent=\(flow.sent.summary) received=\(flow.received.summary) failed=\(flow.failed)\(ended ? " ended" : "")")
            if ended { flows.removeValue(forKey: peer) }
            else { flows[peer]?.active = false }
        }
        if !flows.isEmpty { scheduleReport() }
    }

    var environment: [String: String] {
        let files = LocalPlayTable.files(in: AppFolders.data())
        var environment = ["DM_NETWORK": "vlan", "DM_VLAN_IP": "\(VlanAddress.text(address))/\(VlanAddress.prefix)", "DM_VLAN_RELAY": "127.0.0.1:\(port)",
                           "DM_LOCALPLAY_TABLE": files.table.path, "DM_LOCALPLAY_OVERRIDE": files.override.path,
                           "DM_ROOM_SERVER": VlanAddress.text(VlanAddress.roomServer), "DM_ROOM_NAT": VlanAddress.text(VlanAddress.natCheck), "DM_ROOM_NAT_ALT": VlanAddress.text(VlanAddress.natCheckSecondary)]
        return environment
    }

    static func networkAccountID(person: String, device: String? = nil) -> String {
        let text = device.map { person + ":" + $0 } ?? person
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 { hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01b3 }
        return String(format: "%016llx", hash == 0 ? 1 : hash)
    }

    init(room: BurrowRoom, titleID: String, hosting: Bool) throws {
        self.room = room
        address = VlanAddress.of(slot: room.slot())
        relay = RoomRelay(server: VlanAddress.natCheck, own: address)
        let sockets = try Self.bindPair()
        udp = sockets.udp
        listener = sockets.tcp
        port = sockets.port
        if hosting, let title = UInt64(titleID, radix: 16) {
            serverPort = RoomServer.start(titleID: title) { [weak self] line in self?.say(line) } ?? 0
        }
        let datagrams = DispatchSource.makeReadSource(fileDescriptor: udp, queue: queue)
        datagrams.setEventHandler { [weak self] in self?.readEngine() }
        datagrams.setCancelHandler { [udp] in Darwin.close(udp) }
        let connections = DispatchSource.makeReadSource(fileDescriptor: listener, queue: queue)
        connections.setEventHandler { [weak self] in self?.acceptEngine() }
        connections.setCancelHandler { [listener] in Darwin.close(listener) }
        sources = [datagrams, connections]
        sources.forEach { $0.resume() }
        tasks = [
            Task { [room] in
                while let datagram = await room.nextDatagram() { self.deliver(datagram) }
            },
            Task { [room] in
                while let incoming = await room.nextStream() {
                    Task { await self.incoming(incoming) }
                }
            },
        ]
    }

    var answers: Bool {
        Self.answers(on: port) { local in queue.sync { _ = probes.insert(local) } }
            && (serverPort == 0 || Self.answers(on: serverPort) { _ in })
    }

    static func answers(on target: UInt16, before: (UInt16) -> Void) -> Bool {
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { Darwin.close(fd) }
        var local = loopback(0)
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        guard withSockaddr(&local, { bind(fd, $0, length) }) == 0,
              withSockaddr(&local, { getsockname(fd, $0, &length) }) == 0 else { return false }
        before(UInt16(bigEndian: local.sin_port))
        var address = loopback(target)
        return withSockaddr(&address, { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }) == 0
    }

    func say(_ line: String) {
        Task { @MainActor in OnlineLog.note("room", line) }
        queue.async {
            self.lines.append(line)
            if self.lines.count > 64 { self.lines.removeFirst(self.lines.count - 64) }
            self.tell(line)
        }
    }

    func close() {
        queue.sync {
            stopped = true
            reportFlows()
        }
        if serverPort != 0 { RoomServer.stop() }
        tasks.forEach { $0.cancel() }
        queue.async {
            self.sources.forEach { $0.cancel() }
            self.sources = []
            self.waiting.values.forEach { $0.resume(returning: nil) }
            self.waiting = [:]
        }
    }

    private static func bindPair() throws -> (udp: Int32, tcp: Int32, port: UInt16) {
        for _ in 0..<16 {
            let udp = socket(AF_INET, SOCK_DGRAM, 0)
            guard udp >= 0 else { break }
            var address = loopback(0)
            var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            guard withSockaddr(&address, { bind(udp, $0, length) }) == 0,
                  withSockaddr(&address, { getsockname(udp, $0, &length) }) == 0 else { Darwin.close(udp); continue }
            let port = UInt16(bigEndian: address.sin_port)
            let tcp = socket(AF_INET, SOCK_STREAM, 0)
            var on: Int32 = 1
            setsockopt(tcp, SOL_SOCKET, SO_REUSEADDR, &on, socklen_t(MemoryLayout<Int32>.size))
            var same = loopback(port)
            guard tcp >= 0, withSockaddr(&same, { bind(tcp, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }) == 0, listen(tcp, 32) == 0 else {
                Darwin.close(udp)
                if tcp >= 0 { Darwin.close(tcp) }
                continue
            }
            _ = fcntl(udp, F_SETFL, fcntl(udp, F_GETFL) | O_NONBLOCK)
            _ = fcntl(tcp, F_SETFL, fcntl(tcp, F_GETFL) | O_NONBLOCK)
            return (udp, tcp, port)
        }
        throw POSIXError(.EADDRINUSE)
    }

    private func readEngine() {
        var buffer = [UInt8](repeating: 0, count: 65_536)
        while true {
            var from = sockaddr_in()
            var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            let size = withSockaddr(&from) { recvfrom(udp, &buffer, buffer.count, 0, $0, &length) }
            guard size >= 0 else { return }
            guard from.sin_addr.s_addr == UInt32(0x7F00_0001).bigEndian,
                  let header = VlanHeader.read(Array(buffer[0..<size])) else { continue }
            let fromPort = UInt16(bigEndian: from.sin_port)
            switch header.kind {
            case VlanHeader.data:
                if header.address == VlanAddress.natCheck, header.port == RoomRelay.port {
                    if let output = relay?.fromEngine(Array(buffer[VlanHeader.size..<size]), clientPort: fromPort) { route(output) }
                    continue
                }
                if RoomServer.natCheckPorts.contains(header.port),
                   answerNatCheck(Array(buffer[VlanHeader.size..<size]), to: (header.address, header.port), from: fromPort) { continue }
                let target: UInt16
                if VlanAddress.isBroadcast(header.address) {
                    target = roomEveryone()
                } else if header.address == VlanAddress.roomServer {
                    guard case .host(let slot) = roomServerRoute else { continue }
                    target = slot
                } else if header.address != address, let slot = VlanAddress.slot(of: header.address) {
                    target = slot
                } else {
                    continue
                }
                let frame = VlanFrame.make(toPort: header.port, fromPort: fromPort) + buffer[VlanHeader.size..<size]
                sendFrame(frame, to: target, port: header.port)
            case VlanHeader.connect:
                let target = (to: header.address, port: header.port)
                if let waiter = waiting.removeValue(forKey: header.localPort) {
                    waiter.resume(returning: target)
                } else {
                    announced[header.localPort] = target
                }
            case VlanHeader.hello:
                inbox = fromPort
                gameSaidHello = true
                lines.forEach(tell)
            default:
                continue
            }
        }
    }

    private func answerNatCheck(_ request: [UInt8], to: (address: UInt32, port: UInt16), from port: UInt16) -> Bool {
        guard let answer = RoomServer.natCheck(request, from: (address, port), to: to,
                                               servers: (VlanAddress.natCheck, VlanAddress.natCheckSecondary)) else { return false }
        send(VlanHeader.make(VlanHeader.data, address: answer.address, port: answer.port, localPort: 0) + answer.reply, to: port)
        return true
    }

    /// The port of the running game's inbox, once its engine said hello here or the game was moved onto this room; 0 otherwise.
    var gameInbox: UInt16 { queue.sync { inbox } }

    /// The game's engine said hello here: it started on this bridge, or answered being moved onto it.
    var gameAnswered: Bool { queue.sync { gameSaidHello } }

    /// Moves the running game listening at `inbox` onto this room's network, this bridge then being its relay, or off any network. It plays on either way.
    func setGameNetwork(_ network: GameNetwork, inbox: UInt16) {
        queue.sync {
            let onRoom = network == .room
            self.inbox = onRoom ? inbox : 0
            gameSaidHello = false
            send(VlanHeader.network(address: onRoom ? address : 0, relay: port), to: inbox)
        }
    }

    private func tell(_ line: String) {
        guard inbox != 0 else { return }
        let text = line.unicodeScalars.filter { $0.value >= 0x20 && $0.value != 0x7F }
        let bytes = VlanHeader.make(VlanHeader.log, address: 0, port: 0, localPort: 0) + Array(String(String.UnicodeScalarView(text)).utf8.prefix(400))
        send(bytes, to: inbox)
    }

    private func send(_ bytes: [UInt8], to port: UInt16) {
        var target = Self.loopback(port)
        _ = withSockaddr(&target) { sendto(udp, bytes, bytes.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
    }

    private func route(_ output: RoomRelay.Output) {
        switch output {
        case let .engine(port, from, fromPort, bytes):
            send(VlanHeader.make(VlanHeader.data, address: from, port: fromPort, localPort: 0) + bytes, to: port)
        case let .room(to, port, fromPort, bytes):
            guard to != address, let slot = VlanAddress.slot(of: to) else { return }
            sendFrame(VlanFrame.make(toPort: port, fromPort: fromPort) + bytes, to: slot, port: port)
        }
    }

    private func sendFrame(_ frame: [UInt8], to slot: UInt16, port: UInt16) {
        let peer = Peer(address: slot == roomEveryone() ? VlanAddress.broadcast : VlanAddress.of(slot: slot), port: port)
        do {
            try room.sendDatagram(to: slot, data: Data(frame))
            count(peer, .sent(frame.count - VlanFrame.headerSize))
        } catch {
            count(peer, .failed)
        }
    }

    private func deliver(_ datagram: BurrowDatagram) {
        let bytes = [UInt8](datagram.data)
        guard let frame = VlanFrame.read(bytes) else { return }
        count(Peer(address: VlanAddress.of(slot: datagram.from), port: frame.fromPort), .received(bytes.count - VlanFrame.headerSize))
        if let output = relay?.fromRoom(Array(bytes[VlanFrame.headerSize...]), from: VlanAddress.of(slot: datagram.from), fromPort: frame.fromPort, toPort: frame.toPort) {
            route(output)
            return
        }
        let header = VlanHeader.make(VlanHeader.data, address: VlanAddress.of(slot: datagram.from), port: frame.fromPort, localPort: 0)
        send(header + bytes[VlanFrame.headerSize...], to: frame.toPort)
    }

    private func acceptEngine() {
        while true {
            var from = sockaddr_in()
            var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            let fd = withSockaddr(&from) { accept(listener, $0, &length) }
            guard fd >= 0 else { return }
            guard from.sin_addr.s_addr == UInt32(0x7F00_0001).bigEndian else { Darwin.close(fd); continue }
            let peer = UInt16(bigEndian: from.sin_port)
            let socket = VlanSocket(fd: fd, queue: queue)
            Task { await self.outgoing(socket, from: peer) }
        }
    }

    private func announcement(for port: UInt16) async -> (to: UInt32, port: UInt16)? {
        await withCheckedContinuation { continuation in
            queue.async {
                if let target = self.announced.removeValue(forKey: port) {
                    continuation.resume(returning: target)
                    return
                }
                self.waiting[port] = continuation
                self.queue.asyncAfter(deadline: .now() + 2) {
                    self.waiting.removeValue(forKey: port)?.resume(returning: nil)
                }
            }
        }
    }

    private func outgoing(_ socket: VlanSocket, from peer: UInt16) async {
        if queue.sync(execute: { probes.remove(peer) }) != nil {
            socket.close()
            return
        }
        guard let target = await announcement(for: peer) else {
            say("room server: a game connection was never announced, dropped")
            socket.close()
            return
        }
        if target.to == VlanAddress.roomServer {
            await toRoomServer(socket, port: target.port, from: peer)
            return
        }
        if target.to == address {
            guard let server = server(for: target.port) else {
                say("room server: nothing on this device's port \(target.port), connection dropped")
                socket.close()
                return
            }
            say("room server: a game on this device connects")
            await Self.splice(socket, server)
            return
        }
        guard target.to != address, let slot = VlanAddress.slot(of: target.to),
              let stream = try? await room.openStream(to: slot),
              (try? await stream.send(data: Data(VlanFrame.make(toPort: target.port, fromPort: peer)))) != nil else {
            socket.close()
            return
        }
        await Self.pump(socket, stream)
    }

    private var roomServerRoute: RoomServerRoute {
        RoomServerRoute.of(serving: serverPort != 0, members: room.members().map { (slot: $0.slot, host: $0.host) })
    }

    private func toRoomServer(_ socket: VlanSocket, port: UInt16, from peer: UInt16) async {
        let deadline = Date().addingTimeInterval(OnlineRoom.hostAwayWindow)
        var holding = false
        while true {
            switch roomServerRoute {
            case .here:
                guard let server = server(for: port) else {
                    say("room server: nothing on port \(port), connection dropped")
                    socket.close()
                    return
                }
                say("room server: a game on this device connects")
                await Self.splice(socket, server)
                return
            case .host(let slot):
                if let stream = try? await room.openStream(to: slot),
                   (try? await stream.send(data: Data(VlanFrame.make(toPort: port, fromPort: peer)))) != nil {
                    if holding { say("room server: the host is back, the held connection goes through") }
                    await Self.pump(socket, stream)
                    return
                }
            case .nobody:
                break
            }
            guard Date() < deadline, !isClosed else {
                say("room server: the host stayed away, connection dropped")
                socket.close()
                return
            }
            if !holding {
                say("room server: the host is away, holding the game's connection for up to \(Int(OnlineRoom.hostAwayWindow)) s")
                holding = true
            }
            try? await Task.sleep(for: .seconds(2))
        }
    }

    private func incoming(_ incoming: BurrowIncomingStream) async {
        var head = [UInt8]()
        while head.count < VlanFrame.headerSize {
            guard let chunk = try? await incoming.stream.receive() else { return }
            head += chunk
        }
        guard let frame = VlanFrame.read(head) else { return }
        if let server = server(for: frame.toPort) {
            say("room server: a game from slot \(incoming.from) connects")
            if head.count > VlanFrame.headerSize, !server.write(Data(head[VlanFrame.headerSize...])) { server.close(); return }
            await Self.pump(server, incoming.stream)
            return
        }
        let inbox = queue.sync { self.inbox }
        guard inbox != 0 else { return }
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return }
        var local = Self.loopback(0)
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        var on: Int32 = 1
        setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &on, socklen_t(MemoryLayout<Int32>.size))
        guard Self.withSockaddr(&local, { bind(fd, $0, length) }) == 0,
              Self.withSockaddr(&local, { getsockname(fd, $0, &length) }) == 0 else { Darwin.close(fd); return }
        send(VlanHeader.make(VlanHeader.connect, address: VlanAddress.of(slot: incoming.from), port: frame.fromPort,
                             localPort: UInt16(bigEndian: local.sin_port)), to: inbox)
        var engine = Self.loopback(frame.toPort)
        guard Self.withSockaddr(&engine, { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }) == 0 else {
            Darwin.close(fd)
            return
        }
        let socket = VlanSocket(fd: fd, queue: queue)
        if head.count > VlanFrame.headerSize, !socket.write(Data(head[VlanFrame.headerSize...])) {
            socket.close()
            return
        }
        await Self.pump(socket, incoming.stream)
    }

    private func server(for port: UInt16) -> VlanSocket? {
        guard serverPort != 0, port == RoomServer.gamePort else { return nil }
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        var server = Self.loopback(serverPort)
        guard Self.withSockaddr(&server, { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }) == 0 else {
            say("room server: not reachable on port \(serverPort) (errno \(errno))")
            Darwin.close(fd)
            return nil
        }
        return VlanSocket(fd: fd, queue: queue)
    }

    private static func splice(_ a: VlanSocket, _ b: VlanSocket) async {
        await withTaskGroup(of: Void.self) { group in
            for (from, to) in [(a, b), (b, a)] {
                group.addTask {
                    for await chunk in from.chunks {
                        guard to.write(chunk) else { break }
                    }
                    to.finishWriting()
                }
            }
        }
        a.close()
        b.close()
    }

    private static func pump(_ socket: VlanSocket, _ stream: BurrowStream) async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                for await chunk in socket.chunks {
                    guard (try? await stream.send(data: chunk)) != nil else { break }
                }
                try? await stream.finish()
            }
            group.addTask {
                while let chunk = try? await stream.receive() {
                    guard socket.write(chunk) else { break }
                }
                socket.finishWriting()
            }
        }
        socket.close()
    }

    static func loopback(_ port: UInt16) -> sockaddr_in {
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr = in_addr(s_addr: UInt32(0x7F00_0001).bigEndian)
        return address
    }

    static func withSockaddr<T>(_ address: inout sockaddr_in, _ body: (UnsafeMutablePointer<sockaddr>) -> T) -> T {
        withUnsafeMutablePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1, body) }
    }

    private func withSockaddr<T>(_ address: inout sockaddr_in, _ body: (UnsafeMutablePointer<sockaddr>) -> T) -> T {
        Self.withSockaddr(&address, body)
    }
}

final class VlanSocket: @unchecked Sendable {
    let fd: Int32
    let chunks: AsyncStream<Data>
    private let queue: DispatchQueue
    private var source: DispatchSourceRead?
    private var cancelled = false
    private var closing = false

    init(fd: Int32, queue: DispatchQueue) {
        self.fd = fd
        self.queue = queue
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) & ~O_NONBLOCK)
        var on: Int32 = 1
        setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &on, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        var continuation: AsyncStream<Data>.Continuation?
        chunks = AsyncStream { continuation = $0 }
        let stream = continuation!
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak source] in
            var buffer = [UInt8](repeating: 0, count: 65_536)
            let size = read(fd, &buffer, buffer.count)
            if size > 0 {
                stream.yield(Data(buffer[0..<size]))
            } else if size == 0 || (errno != EAGAIN && errno != EINTR) {
                source?.cancel()
            }
        }
        source.setCancelHandler { [self] in
            stream.finish()
            cancelled = true
            if closing { Darwin.close(fd) }
        }
        stream.onTermination = { [weak source] _ in source?.cancel() }
        self.source = source
        source.resume()
    }

    func write(_ data: Data) -> Bool {
        data.withUnsafeBytes { raw in
            guard var base = raw.baseAddress else { return true }
            var left = raw.count
            while left > 0 {
                let written = Darwin.write(fd, base, left)
                if written < 0 {
                    if errno == EINTR { continue }
                    return false
                }
                left -= written
                base += written
            }
            return true
        }
    }

    func finishWriting() { shutdown(fd, SHUT_WR) }

    func close() {
        queue.async {
            guard !self.closing else { return }
            self.closing = true
            if self.cancelled {
                Darwin.close(self.fd)
            } else {
                self.source?.cancel()
            }
        }
    }
}
