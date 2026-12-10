import Darwin
import Foundation
import Testing
@testable import NimboCore

@Suite("Filtro dos pedidos ao servidor local")
struct HookRequestFilterTests {
    private let script: [String: String] = [
        "host": "127.0.0.1:48233", "user-agent": "curl/8.7.1", "accept": "*/*",
        "content-type": "application/json", "x-nimbo-ppid": "4242", "content-length": "2",
    ]

    private func headers(_ changes: [String: String?]) -> [String: String] {
        var headers = script
        for (name, value) in changes { headers[name] = value }
        return headers
    }

    @Test("Aceita o pedido do script, por 127.0.0.1 ou localhost")
    func acceptsScript() {
        #expect(AgentHookConfig.acceptsRequest(headers: script))
        #expect(AgentHookConfig.acceptsRequest(headers: headers(["host": "localhost:48233"])))
        #expect(AgentHookConfig.acceptsRequest(headers: headers(["content-type": "application/json; charset=utf-8"])))
    }

    @Test("Recusa pedidos com marcas de navegador")
    func rejectsBrowsers() {
        #expect(!AgentHookConfig.acceptsRequest(headers: headers(["origin": "https://site.example"])))
        #expect(!AgentHookConfig.acceptsRequest(headers: headers(["origin": "null"])))
        #expect(!AgentHookConfig.acceptsRequest(headers: headers(["sec-fetch-site": "cross-site"])))
        #expect(!AgentHookConfig.acceptsRequest(headers: headers(["sec-fetch-mode": "no-cors"])))
    }

    @Test("Recusa outro Host (DNS apontando para 127.0.0.1) e outra porta")
    func rejectsOtherHosts() {
        #expect(!AgentHookConfig.acceptsRequest(headers: headers(["host": "site.example:48233"])))
        #expect(!AgentHookConfig.acceptsRequest(headers: headers(["host": "127.0.0.1:9999"])))
        #expect(!AgentHookConfig.acceptsRequest(headers: headers(["host": nil])))
    }

    @Test("Recusa corpo que não é JSON (o que um site consegue mandar sem preflight)")
    func rejectsSimpleBodies() {
        #expect(!AgentHookConfig.acceptsRequest(headers: headers(["content-type": "text/plain;charset=UTF-8"])))
        #expect(!AgentHookConfig.acceptsRequest(headers: headers(["content-type": "application/x-www-form-urlencoded"])))
        #expect(!AgentHookConfig.acceptsRequest(headers: headers(["content-type": nil])))
    }

    @Test("Um POST de site, como o navegador manda, é recusado")
    func rejectsRawBrowserRequest() throws {
        let raw = "POST /hook?agent=claude&event=PermissionRequest HTTP/1.1\r\nHost: 127.0.0.1:48233\r\n"
            + "Origin: https://site.example\r\nSec-Fetch-Site: cross-site\r\nSec-Fetch-Mode: no-cors\r\n"
            + "Content-Type: text/plain;charset=UTF-8\r\nContent-Length: 2\r\n\r\n{}"
        guard case .complete(let request) = HTTPRequest.parse(Data(raw.utf8)) else { Issue.record("incompleto"); return }
        #expect(!AgentHookConfig.acceptsRequest(headers: request.headers))
        #expect(String(decoding: HTTPRequest.response(status: 403), as: UTF8.self).hasPrefix("HTTP/1.1 403 Forbidden\r\n"))
    }

    @Test("O pedido real do script, enviado pelo curl, passa pelo filtro", arguments: ["Stop", "PermissionRequest"])
    func realScriptPasses(event: String) throws {
        let server = try LoopbackServer()
        let folder = FileManager.default.temporaryDirectory.appending(path: "nimbo-hook-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let target = "127.0.0.1:\(AgentHookConfig.port)/"
        #expect(AgentHookConfig.scriptContents.contains(target))
        let scriptURL = folder.appending(path: AgentHookConfig.scriptName)
        try AgentHookConfig.scriptContents.replacingOccurrences(of: target, with: "127.0.0.1:\(server.port)/")
            .write(to: scriptURL, atomically: true, encoding: .utf8)

        let body = Data(#"{"session_id":"s1","hook_event_name":"\#(event)"}"#.utf8)
        let input = Pipe()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [scriptURL.path, "claude", event]
        process.standardInput = input
        process.standardOutput = FileHandle.nullDevice
        try process.run()
        input.fileHandleForWriting.write(body)
        try input.fileHandleForWriting.close()

        let request = try #require(server.receiveRequest())
        process.waitUntilExit()
        #expect(AgentHookConfig.acceptsRequest(headers: request.headers, port: server.port))
        #expect(request.method == "POST")
        #expect(request.path == "/hook")
        #expect(request.query == ["agent": "claude", "event": event])
        #expect(request.body == body)
    }
}

/// Servidor TCP de um pedido só, em 127.0.0.1 numa porta livre, para ver o que o curl manda.
private final class LoopbackServer {
    let port: UInt16
    private let socketFD: Int32

    init() throws {
        let socketFD = socket(AF_INET, SOCK_STREAM, 0)
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = 0
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(socketFD, $0, length) == 0 && listen(socketFD, 1) == 0 && getsockname(socketFD, $0, &length) == 0
            }
        }
        guard socketFD >= 0, bound else {
            close(socketFD)
            throw POSIXError(.EADDRNOTAVAIL)
        }
        self.socketFD = socketFD
        port = UInt16(bigEndian: address.sin_port)
    }

    deinit { close(socketFD) }

    /// Espera até 10 s pela conexão, lê o pedido inteiro e responde 200 vazio.
    func receiveRequest() -> HTTPRequest? {
        var waiting = pollfd(fd: socketFD, events: Int16(POLLIN), revents: 0)
        guard poll(&waiting, 1, 10_000) > 0 else { return nil }
        let client = accept(socketFD, nil, nil)
        guard client >= 0 else { return nil }
        defer { close(client) }
        var timeout = timeval(tv_sec: 5, tv_usec: 0)
        setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        var buffer = Data()
        var chunk = [UInt8](repeating: 0, count: 4096)
        while true {
            let count = read(client, &chunk, chunk.count)
            guard count > 0 else { return nil }
            buffer.append(contentsOf: chunk[0..<count])
            switch HTTPRequest.parse(buffer) {
            case .complete(let request):
                let response = HTTPRequest.response(status: 200)
                _ = response.withUnsafeBytes { write(client, $0.baseAddress, response.count) }
                return request
            case .invalid: return nil
            case .incomplete: continue
            }
        }
    }
}
