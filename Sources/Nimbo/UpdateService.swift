import AppKit
import Foundation
import Observation
import NimboCore
@preconcurrency import UserNotifications

/// Atualiza o Nimbo com o último build da main que passou no CI.
/// O repositório é privado: consultas e download passam pelo `gh` autenticado no Mac.
@MainActor @Observable
final class UpdateService {
    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(UpdateCheck.Build, UpdateCheck.Status)
        case installing(String)
        case failed(String)
    }

    private(set) var state: State = .idle
    private(set) var lastChecked: Date?
    /// Procura sozinho ao abrir e a cada 6 horas, e avisa por notificação.
    var autoCheck: Bool {
        didSet {
            UserDefaults.standard.set(autoCheck, forKey: "updates.autoCheck")
            schedule()
        }
    }
    let installedCommit = Bundle.main.object(forInfoDictionaryKey: "NimboCommit") as? String
    @ObservationIgnored private var scheduleTask: Task<Void, Never>?
    @ObservationIgnored private let notifier: UpdateNotifier?

    static let interval: Duration = .seconds(6 * 60 * 60)

    /// `background: false` (linha de comando) não agenda verificações nem usa notificações.
    init(background: Bool = true) {
        autoCheck = UserDefaults.standard.object(forKey: "updates.autoCheck") as? Bool ?? true
        notifier = background ? UpdateNotifier() : nil
        notifier?.onInstall = { [weak self] in self?.installAvailable() }
        notifier?.onOpen = { [weak self] in self?.openSettings?() }
        if background { schedule() }
    }

    @ObservationIgnored var openSettings: (() -> Void)?

    var availableBuild: UpdateCheck.Build? {
        if case .available(let build, _) = state { return build }
        return nil
    }

    /// A main está à frente desta cópia, sem mudanças locais a perder: só aí o Nimbo avisa sozinho.
    /// Builds locais fora do GitHub ficam como `.unknown` e só atualizam pelo botão em Ajustes.
    var hasUpdate: Bool {
        if case .available(_, .available) = state { return true }
        return false
    }

    var isBusy: Bool {
        switch state {
        case .checking, .installing: true
        default: false
        }
    }

    private func schedule() {
        scheduleTask?.cancel()
        scheduleTask = nil
        guard autoCheck else { return }
        scheduleTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(45))
            while !Task.isCancelled {
                await self?.check(notify: true)
                try? await Task.sleep(for: Self.interval)
            }
        }
    }

    func check(notify: Bool = false) async {
        guard !isBusy else { return }
        state = .checking
        do {
            let gh = try GitHubCLI.locate()
            guard let latest = try UpdateCheck.parseLatestRun(try await gh.run(["api", UpdateCheck.latestRunPath])) else {
                throw UpdateError.message(L10n.t("Nenhum build da main disponível no CI.", "No main build available from CI."))
            }
            var status = UpdateCheck.status(installed: installedCommit, latest: latest)
            if status == nil, let installedCommit {
                // Commit local que não está no GitHub responde 404: não dá para comparar.
                let data = try? await gh.run(["api", UpdateCheck.comparePath(installed: installedCommit, latest: latest.commit)])
                status = data.flatMap { try? UpdateCheck.parseCompare($0) } ?? .unknown
            }
            lastChecked = Date()
            if status == .upToDate {
                state = .upToDate
            } else {
                state = .available(latest, status ?? .unknown)
                if notify, hasUpdate { notifier?.announce(latest) }
            }
        } catch {
            state = .failed(UpdateError.describe(error))
        }
    }

    func installAvailable() {
        guard let build = availableBuild, !isBusy else { return }
        Task { if await install(build) { NSApp.terminate(nil) } }
    }

    /// Deixa a versão nova pronta e o script de troca esperando este processo sair.
    /// Devolve `true` quando quem chamou deve encerrar o Nimbo.
    func install(_ build: UpdateCheck.Build) async -> Bool {
        let fm = FileManager.default
        let destination = Bundle.main.bundleURL
        let parent = destination.deletingLastPathComponent()
        guard destination.pathExtension == "app", fm.isWritableFile(atPath: parent.path) else {
            state = .failed(L10n.t("Sem permissão para substituir o Nimbo em \(parent.path).",
                                   "No permission to replace Nimbo in \(parent.path)."))
            return false
        }
        let work = fm.temporaryDirectory.appendingPathComponent("nimbo-update-\(UUID().uuidString)")
        var staged: URL?
        do {
            try fm.createDirectory(at: work, withIntermediateDirectories: true)
            defer { try? fm.removeItem(at: work) }
            let gh = try GitHubCLI.locate()
            state = .installing(L10n.t("Baixando…", "Downloading…"))
            _ = try await gh.run(["run", "download", String(build.runID), "-R", UpdateCheck.repository,
                                  "-n", UpdateCheck.artifactName, "-D", work.appendingPathComponent("artifact").path])
            state = .installing(L10n.t("Conferindo…", "Verifying…"))
            let zip = work.appendingPathComponent("artifact/Nimbo.zip")
            let unpacked = work.appendingPathComponent("unpacked")
            _ = try await Shell.run("/usr/bin/ditto", ["-x", "-k", zip.path, unpacked.path])
            let app = unpacked.appendingPathComponent("Nimbo.app")
            try await Self.verify(app, expectedCommit: build.commit)
            state = .installing(L10n.t("Instalando…", "Installing…"))
            // Mesma pasta do app instalado: a troca final é um rename, sem cópia pela metade.
            let target = parent.appendingPathComponent(".Nimbo-update-\(UUID().uuidString).app")
            _ = try await Shell.run("/usr/bin/ditto", [app.path, target.path])
            staged = target
            try Self.launchSwap(staged: target, destination: destination)
        } catch {
            if let staged { try? fm.removeItem(at: staged) }
            state = .failed(UpdateError.describe(error))
            return false
        }
        state = .installing(L10n.t("Reabrindo…", "Relaunching…"))
        return true
    }

    /// Só troca por um app assinado, do Nimbo, do commit esperado e que roda neste Mac.
    private static func verify(_ app: URL, expectedCommit: String) async throws {
        _ = try await Shell.run("/usr/bin/codesign", ["--verify", "--strict", app.path])
        guard let bundle = Bundle(url: app), bundle.bundleIdentifier == UpdateCheck.bundleIdentifier else {
            throw UpdateError.message(L10n.t("O pacote baixado não é o Nimbo.", "The download isn't Nimbo."))
        }
        // Builds anteriores a esta versão não traziam o commit no Info.plist.
        if let commit = bundle.object(forInfoDictionaryKey: "NimboCommit") as? String, commit != expectedCommit {
            throw UpdateError.message(L10n.t("O pacote baixado é de outro commit.", "The download is from a different commit."))
        }
        #if arch(arm64)
        let needed = NSBundleExecutableArchitectureARM64
        #else
        let needed = NSBundleExecutableArchitectureX86_64
        #endif
        guard bundle.executableArchitectures?.contains(NSNumber(value: needed)) == true else {
            throw UpdateError.message(L10n.t("O build da main não roda neste processador.", "The main build doesn't run on this processor."))
        }
    }

    /// Um script espera o Nimbo fechar, troca o app e abre a versão nova.
    /// Se a troca falhar, devolve o app antigo ao lugar.
    private static func launchSwap(staged: URL, destination: URL) throws {
        let script = """
        pid="$1"; staged="$2"; dest="$3"; backup="$3.old-$$"
        while kill -0 "$pid" 2>/dev/null; do sleep 0.2; done
        if mv "$dest" "$backup"; then
            if mv "$staged" "$dest"; then rm -rf "$backup"; else mv "$backup" "$dest"; rm -rf "$staged"; fi
        else
            rm -rf "$staged"
        fi
        open "$dest"
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script, "nimbo-update", String(ProcessInfo.processInfo.processIdentifier),
                             staged.path, destination.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }

    func stop() { scheduleTask?.cancel() }
}

enum UpdateError: Error {
    case message(String)
    case ghMissing
    case command(String)

    static func describe(_ error: Error) -> String {
        switch error as? UpdateError {
        case .message(let text): return text
        case .ghMissing:
            return L10n.t("Instale o GitHub CLI (gh) e entre com uma conta que acesse o repositório.",
                          "Install the GitHub CLI (gh) and sign in with an account that can access the repository.")
        case .command(let output):
            if output.contains("gh auth login") || output.contains("HTTP 401") {
                return L10n.t("O gh não está logado. Rode gh auth login no Terminal.", "gh isn't signed in. Run gh auth login in Terminal.")
            }
            if output.contains("HTTP 404") {
                return L10n.t("Sua conta do GitHub não acessa o repositório do Nimbo.", "Your GitHub account can't access the Nimbo repository.")
            }
            return L10n.t("Não foi possível falar com o GitHub. Verifique a conexão.", "Couldn't reach GitHub. Check your connection.")
        case nil:
            return L10n.t("Não foi possível atualizar: \(error.localizedDescription)", "Couldn't update: \(error.localizedDescription)")
        }
    }
}

struct GitHubCLI {
    let path: String

    static func locate() throws -> GitHubCLI {
        guard let path = UpdateCheck.ghCandidates.first(where: FileManager.default.isExecutableFile(atPath:)) else {
            throw UpdateError.ghMissing
        }
        return GitHubCLI(path: path)
    }

    func run(_ arguments: [String]) async throws -> Data {
        try await Shell.run(path, arguments, environment: ["GH_PROMPT_DISABLED": "1", "NO_COLOR": "1"])
    }
}

enum Shell {
    /// Roda fora da main e devolve a saída; erro com stderr se o código de saída não for zero.
    static func run(_ executable: String, _ arguments: [String], environment: [String: String] = [:]) async throws -> Data {
        try await Task.detached {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
            let output = Pipe(), errors = Pipe()
            process.standardOutput = output
            process.standardError = errors
            process.standardInput = FileHandle.nullDevice
            try process.run()
            // Lê stderr em paralelo para nenhum dos dois pipes encher e travar o processo.
            async let errorData = Task.detached { errors.fileHandleForReading.readDataToEndOfFile() }.value
            let data = output.fileHandleForReading.readDataToEndOfFile()
            let stderr = await errorData
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                throw UpdateError.command(String(decoding: stderr, as: UTF8.self))
            }
            return data
        }.value
    }
}

/// Notificação "Atualização disponível", uma vez por commit, com o botão Atualizar.
@MainActor
final class UpdateNotifier: NSObject, UNUserNotificationCenterDelegate {
    var onInstall: (() -> Void)?
    var onOpen: (() -> Void)?
    nonisolated private static let category = "nimbo.update"
    nonisolated private static let installAction = "nimbo.update.install"

    override init() {
        super.init()
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let install = UNNotificationAction(identifier: Self.installAction, title: L10n.t("Atualizar", "Update"))
        center.setNotificationCategories([UNNotificationCategory(identifier: Self.category, actions: [install],
                                                                 intentIdentifiers: [])])
    }

    func announce(_ build: UpdateCheck.Build) {
        let key = "updates.notifiedCommit"
        guard UserDefaults.standard.string(forKey: key) != build.commit else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = L10n.t("Atualização do Nimbo disponível", "Nimbo update available")
            content.body = build.title ?? L10n.t("Nova versão da main (\(build.shortCommit)).", "New version from main (\(build.shortCommit)).")
            content.categoryIdentifier = Self.category
            center.add(UNNotificationRequest(identifier: "nimbo.update.\(build.commit)", content: content, trigger: nil))
        }
        UserDefaults.standard.set(build.commit, forKey: key)
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        let install = response.actionIdentifier == Self.installAction
        await MainActor.run {
            if install { onInstall?() } else { onOpen?() }
        }
    }
}

/// `--check-update` e `--install-update`: o mesmo caminho do botão, sem abrir o painel.
@MainActor
enum UpdateCommandLine {
    static func runIfRequested(_ arguments: [String] = CommandLine.arguments) {
        let install = arguments.contains("--install-update")
        guard install || arguments.contains("--check-update") else { return }
        let service = UpdateService(background: false)
        Task { @MainActor in
            print("Instalado: \(service.installedCommit ?? "sem commit") em \(Bundle.main.bundleURL.path)")
            await service.check()
            switch service.state {
            case .upToDate:
                print("Atualizado.")
                exit(0)
            case .available(let build, let status):
                print("Main: \(build.commit) (execução \(build.runID)) — \(status)")
                guard install else { exit(service.hasUpdate ? 10 : 0) }
                let ownPID = ProcessInfo.processInfo.processIdentifier
                if NSRunningApplication.runningApplications(withBundleIdentifier: UpdateCheck.bundleIdentifier)
                    .contains(where: { $0.processIdentifier != ownPID }) {
                    print("Feche o Nimbo aberto antes de instalar por aqui.")
                    exit(1)
                }
                if await service.install(build) {
                    print("Pronto: a troca acontece quando este processo sair, e o Nimbo novo abre sozinho.")
                    exit(0)
                }
                if case .failed(let message) = service.state { print("Falhou: \(message)") }
                exit(1)
            case .failed(let message):
                print("Falhou: \(message)")
                exit(1)
            default:
                exit(1)
            }
        }
        dispatchMain()
    }
}
