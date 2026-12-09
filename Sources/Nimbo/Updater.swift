import AppKit
import Foundation
import NimboCore
import Observation

/// Atualiza o Nimbo a partir das releases do GitHub: procura, baixa o `Nimbo.zip`, confere a
/// assinatura e troca o app no lugar, reabrindo em seguida. Nada roda sem a release existir.
@MainActor @Observable
final class Updater {
    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(UpdateOffer)
        case installing(UpdateOffer)
        case failed(String)
    }

    static let repository = "lancaabruno/nimbo"
    private static let autoCheckKey = "updates.autoCheck"
    private static let lastCheckKey = "updates.lastCheck"
    private static let checkInterval: TimeInterval = 6 * 60 * 60

    private(set) var state: State = .idle
    private(set) var lastCheck: Date?
    var automaticallyChecks: Bool {
        didSet {
            UserDefaults.standard.set(automaticallyChecks, forKey: Self.autoCheckKey)
            scheduleChecks()
        }
    }

    let currentVersion: AppVersion?
    var currentVersionText: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    var offer: UpdateOffer? {
        if case .available(let offer) = state { return offer }
        return nil
    }

    @ObservationIgnored private var timer: Task<Void, Never>?

    init() {
        let defaults = UserDefaults.standard
        automaticallyChecks = defaults.object(forKey: Self.autoCheckKey) as? Bool ?? true
        lastCheck = defaults.object(forKey: Self.lastCheckKey) as? Date
        currentVersion = AppVersion(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
        scheduleChecks()
    }

    func stop() { timer?.cancel() }

    /// Verifica ao abrir (depois de um tempo, para não competir com a inicialização) e a cada 6 h.
    private func scheduleChecks() {
        timer?.cancel()
        guard automaticallyChecks else { timer = nil; return }
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(15))
            while !Task.isCancelled {
                await self?.check(quietly: true)
                try? await Task.sleep(for: .seconds(Self.checkInterval))
            }
        }
    }

    /// `quietly`: a verificação automática não substitui um erro anterior nem mostra falhas de rede.
    func check(quietly: Bool = false) async {
        switch state {
        case .checking, .installing: return
        default: break
        }
        guard let currentVersion else {
            if !quietly { state = .failed(L10n.t("Esta cópia não tem número de versão.", "This copy has no version number.")) }
            return
        }
        let previous = state
        if !quietly { state = .checking }
        do {
            let release = try await Self.fetchLatestRelease()
            lastCheck = Date()
            UserDefaults.standard.set(lastCheck, forKey: Self.lastCheckKey)
            state = UpdateOffer.evaluate(release, current: currentVersion).map(State.available) ?? .upToDate
        } catch {
            state = quietly ? previous : .failed(Self.message(for: error))
        }
    }

    /// Baixa, confere e instala; o app fecha e reabre já na versão nova.
    func install() async {
        guard let offer else { return }
        state = .installing(offer)
        do {
            let appURL = Bundle.main.bundleURL
            try Self.checkCanReplace(appURL)
            let staged = try await Self.download(offer, replacing: appURL)
            try Self.relaunch(replacing: appURL, with: staged.app, staging: staged.folder)
            NSApp.terminate(nil)
        } catch {
            state = .failed(Self.message(for: error))
        }
    }

    // MARK: - GitHub

    enum UpdateError: LocalizedError {
        case notFound, http(Int), invalidPackage, wrongVersion, readOnly, translocated

        var errorDescription: String? {
            switch self {
            case .notFound:
                L10n.t("Nenhuma release encontrada. Se o repositório é privado, entre no GitHub CLI (gh auth login).",
                       "No release found. If the repository is private, sign in to the GitHub CLI (gh auth login).")
            case .http(let code):
                L10n.t("O GitHub respondeu com erro \(code).", "GitHub responded with error \(code).")
            case .invalidPackage:
                L10n.t("O pacote baixado não é um Nimbo válido ou a assinatura não confere.",
                       "The downloaded package isn't a valid Nimbo or its signature doesn't match.")
            case .wrongVersion:
                L10n.t("O pacote baixado não tem a versão anunciada.", "The downloaded package isn't the announced version.")
            case .readOnly:
                L10n.t("Sem permissão para substituir o Nimbo nesta pasta. Mova o app para Aplicativos.",
                       "No permission to replace Nimbo in this folder. Move the app to Applications.")
            case .translocated:
                L10n.t("O macOS está abrindo o Nimbo de um local temporário. Mova o app para Aplicativos e abra de novo.",
                       "macOS is running Nimbo from a temporary location. Move the app to Applications and open it again.")
            }
        }
    }

    private static func message(for error: Error) -> String {
        if let error = error as? UpdateError { return error.errorDescription ?? "" }
        if (error as? URLError) != nil {
            return L10n.t("Não foi possível falar com o GitHub. Verifique a conexão.", "Couldn't reach GitHub. Check your connection.")
        }
        return error.localizedDescription
    }

    private static func fetchLatestRelease() async throws -> GitHubRelease {
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        await authorize(&request)
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response)
        return try GitHubRelease.decode(data)
    }

    private static func download(_ offer: UpdateOffer, replacing appURL: URL) async throws -> (app: URL, folder: URL) {
        var request = URLRequest(url: offer.assetURL)
        request.setValue("application/octet-stream", forHTTPHeaderField: "Accept")
        await authorize(&request)
        let (file, response) = try await URLSession.shared.download(for: request, delegate: StripAuthOnRedirect())
        try validate(response)

        // Pasta temporária no mesmo volume do app, para a troca final ser um simples `mv`.
        let folder = try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                                 appropriateFor: appURL, create: true)
        let zip = folder.appending(path: UpdateOffer.assetName)
        try FileManager.default.moveItem(at: file, to: zip)
        return try await Task.detached {
            try run("/usr/bin/ditto", ["-x", "-k", zip.path, folder.path])
            try? FileManager.default.removeItem(at: zip)
            let app = folder.appending(path: "Nimbo.app")
            guard let bundle = Bundle(url: app),
                  bundle.bundleIdentifier == Bundle.main.bundleIdentifier,
                  (try? run("/usr/bin/codesign", ["--verify", "--strict", app.path])) != nil
            else { throw UpdateError.invalidPackage }
            guard let version = (bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
                .flatMap(AppVersion.init), version == offer.version else { throw UpdateError.wrongVersion }
            _ = try? run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", app.path])
            return (app, folder)
        }.value
    }

    private static func validate(_ response: URLResponse) throws {
        guard let status = (response as? HTTPURLResponse)?.statusCode else { return }
        if status == 404 { throw UpdateError.notFound }
        guard (200..<300).contains(status) else { throw UpdateError.http(status) }
    }

    /// Repositório privado: usa a sessão do GitHub CLI, se houver. Público: funciona sem token.
    private static func authorize(_ request: inout URLRequest) async {
        let token = await Task.detached { () -> String? in
            for gh in ["/opt/homebrew/bin/gh", "/usr/local/bin/gh"] where FileManager.default.isExecutableFile(atPath: gh) {
                if let output = try? run(gh, ["auth", "token", "--hostname", "github.com"]),
                   !output.isEmpty { return output }
            }
            return nil
        }.value
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
    }

    // MARK: - Troca do app

    private static func checkCanReplace(_ appURL: URL) throws {
        if appURL.path.contains("/AppTranslocation/") { throw UpdateError.translocated }
        guard FileManager.default.isWritableFile(atPath: appURL.deletingLastPathComponent().path),
              FileManager.default.isWritableFile(atPath: appURL.path) else { throw UpdateError.readOnly }
    }

    /// Um shell separado espera este processo sair, troca o bundle e abre a versão nova.
    /// Se a troca falhar no meio, devolve o app antigo ao lugar.
    private static func relaunch(replacing appURL: URL, with newApp: URL, staging: URL) throws {
        let script = """
        while kill -0 "$1" 2>/dev/null; do sleep 0.2; done
        old="$4/Nimbo-old.app"
        if mv "$2" "$old"; then
            mv "$3" "$2" || mv "$old" "$2"
        fi
        rm -rf "$4"
        open "$2"
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script, "nimbo-update",
                             String(ProcessInfo.processInfo.processIdentifier),
                             appURL.path, newApp.path, staging.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }

    /// Roda um utilitário do sistema e devolve a saída; erro se terminar com status diferente de zero.
    @discardableResult
    nonisolated private static func run(_ tool: String, _ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw UpdateError.invalidPackage }
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// O download de um asset redireciona para um endereço assinado de outro host, que recusa o
/// cabeçalho `Authorization`. Mantém o token só no GitHub.
private final class StripAuthOnRedirect: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? {
        var request = request
        if request.url?.host() != "api.github.com" {
            request.setValue(nil, forHTTPHeaderField: "Authorization")
        }
        return request
    }
}
