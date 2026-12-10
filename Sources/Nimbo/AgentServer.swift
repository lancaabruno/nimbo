import Foundation
import Network
import NimboCore

/// Uma conexão de hook. Eventos comuns são respondidos na hora; pedidos de permissão
/// ficam abertos até a decisão. Se o agente desistir (resposta dada no terminal), `onClosed` avisa.
@MainActor
final class HookConnection {
    private let connection: NWConnection
    private var buffer = Data()
    private(set) var isFinished = false
    var onRequest: ((HTTPRequest, HookConnection) -> Void)?
    /// O agente fechou a conexão antes da resposta.
    var onClosed: (() -> Void)?
    /// A conexão terminou, respondida ou não (para o servidor soltar a referência).
    var onFinish: (() -> Void)?

    init(_ connection: NWConnection) {
        self.connection = connection
    }

    /// Tempo para o pedido chegar inteiro; o `curl` do script manda tudo de uma vez.
    static let requestDeadline: Duration = .seconds(10)
    private var hasRequest = false

    func start() {
        Task { [weak self] in
            try? await Task.sleep(for: Self.requestDeadline)
            guard let self, !self.hasRequest else { return }
            self.closed()
        }
        connection.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                switch state {
                case .failed, .cancelled: self?.closed()
                default: break
                }
            }
        }
        connection.start(queue: .main)
        receive()
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, complete, error in
            MainActor.assumeIsolated {
                guard let self else { return }
                if let data { self.buffer.append(data) }
                switch HTTPRequest.parse(self.buffer) {
                case .complete(let request):
                    self.hasRequest = true
                    self.onRequest?(request, self)
                    if !self.isFinished { self.watchForClose() }
                case .invalid:
                    self.respond(status: 400)
                case .incomplete:
                    if complete || error != nil { self.closed() } else { self.receive() }
                }
            }
        }
    }

    /// Depois do pedido inteiro, qualquer fim de leitura significa que o agente desistiu.
    private func watchForClose() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1024) { [weak self] _, _, complete, error in
            MainActor.assumeIsolated {
                guard let self, !self.isFinished else { return }
                if complete || error != nil { self.closed() } else { self.watchForClose() }
            }
        }
    }

    func respond(status: Int = 200, body: Data = Data()) {
        guard !isFinished else { return }
        isFinished = true
        let connection = connection
        connection.send(content: HTTPRequest.response(status: status, body: body), completion: .contentProcessed { _ in
            connection.cancel()
        })
        onFinish?()
    }

    private func closed() {
        guard !isFinished else { return }
        isFinished = true
        connection.cancel()
        onClosed?()
        onFinish?()
    }

    func cancel() {
        isFinished = true
        connection.cancel()
    }
}

/// Servidor HTTP mínimo em 127.0.0.1, só para os hooks dos agentes deste Mac.
@MainActor
final class AgentServer {
    enum State: Equatable { case stopped, starting, ready, failed(String) }

    private(set) var state: State = .stopped { didSet { onStateChange?(state) } }
    var onStateChange: ((State) -> Void)?
    var onRequest: ((HTTPRequest, HookConnection) -> Void)?
    private var listener: NWListener?
    private var connections: [ObjectIdentifier: HookConnection] = [:]
    /// Conexões abertas ao mesmo tempo (pedidos de permissão ficam abertos até a resposta).
    static let maxConnections = 64

    func start() {
        guard listener == nil, let port = NWEndpoint.Port(rawValue: AgentHookConfig.port) else { return }
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: port)
        parameters.allowLocalEndpointReuse = true
        do {
            let listener = try NWListener(using: parameters)
            listener.stateUpdateHandler = { [weak self] state in
                MainActor.assumeIsolated { self?.listenerChanged(state) }
            }
            listener.newConnectionHandler = { [weak self] connection in
                MainActor.assumeIsolated { self?.accept(connection) }
            }
            state = .starting
            listener.start(queue: .main)
            self.listener = listener
        } catch {
            state = .failed(L10n.t("Não foi possível abrir a porta \(AgentHookConfig.port).", "Couldn't open port \(AgentHookConfig.port)."))
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        connections.values.forEach { $0.cancel() }
        connections.removeAll()
        state = .stopped
    }

    private func listenerChanged(_ newState: NWListener.State) {
        switch newState {
        case .ready: state = .ready
        case .failed(let error):
            listener?.cancel()
            listener = nil
            if case .posix(let code) = error, code == .EADDRINUSE {
                state = .failed(L10n.t("A porta \(AgentHookConfig.port) está em uso por outro app.", "Port \(AgentHookConfig.port) is in use by another app."))
            } else {
                state = .failed(L10n.t("O servidor local parou: \(error.localizedDescription)", "The local server stopped: \(error.localizedDescription)"))
            }
        case .cancelled: if state == .ready { state = .stopped }
        default: break
        }
    }

    private func accept(_ connection: NWConnection) {
        guard connections.count < Self.maxConnections else {
            connection.cancel()
            return
        }
        let hook = HookConnection(connection)
        let id = ObjectIdentifier(hook)
        connections[id] = hook
        hook.onRequest = { [weak self] request, hook in
            if let handler = self?.onRequest { handler(request, hook) } else { hook.respond(status: 404) }
        }
        hook.onFinish = { [weak self] in self?.connections[id] = nil }
        hook.start()
    }
}
