import Foundation

/// Regras da atualização pela main: qual build baixar e se ele é mais novo que o instalado.
/// O repositório é privado, então o app fala com o GitHub pelo `gh` já autenticado no Mac.
public enum UpdateCheck {
    public static let repository = "lancaabruno/nimbo"
    public static let workflowFile = "build.yml"
    public static let artifactName = "Nimbo-macOS"
    public static let bundleIdentifier = "com.lancaabruno.nimbo"

    /// Último build da main que passou no CI, com o artefato a baixar.
    public struct Build: Equatable, Sendable {
        public let runID: Int
        public let commit: String
        public let title: String?
        public let date: Date?

        public init(runID: Int, commit: String, title: String? = nil, date: Date? = nil) {
            self.runID = runID
            self.commit = commit
            self.title = title
            self.date = date
        }

        public var shortCommit: String { String(commit.prefix(7)) }
    }

    public enum Status: Equatable, Sendable {
        case upToDate
        /// A main tem `commits` commits que este app não tem.
        case available(commits: Int)
        /// Este app tem mudanças que não estão na main (build local de um branch).
        /// Atualizar troca pela main e perde essas mudanças, por isso não é oferecido sozinho.
        case localChanges(missing: Int)
        /// Não dá para comparar: app sem commit embutido ou commit que não está no GitHub.
        case unknown
    }

    /// Caminho da API das execuções do CI na main, só pushes que passaram.
    public static var latestRunPath: String {
        "repos/\(repository)/actions/workflows/\(workflowFile)/runs?branch=main&event=push&status=success&per_page=1"
    }

    public static func comparePath(installed: String, latest: String) -> String {
        "repos/\(repository)/compare/\(installed)...\(latest)"
    }

    public static func parseLatestRun(_ data: Data) throws -> Build? {
        struct Response: Decodable {
            struct Run: Decodable {
                let id: Int
                let head_sha: String
                let display_title: String?
                let created_at: String?
            }
            let workflow_runs: [Run]
        }
        guard let run = try JSONDecoder().decode(Response.self, from: data).workflow_runs.first,
              isCommit(run.head_sha) else { return nil }
        let date = run.created_at.flatMap { try? Date($0, strategy: .iso8601) }
        return Build(runID: run.id, commit: run.head_sha, title: run.display_title, date: date)
    }

    /// Resposta de `compare/instalado...main`: "ahead" quer dizer que a main está à frente.
    public static func parseCompare(_ data: Data) throws -> Status {
        struct Response: Decodable {
            let status: String
            let ahead_by: Int
            let behind_by: Int
        }
        let compare = try JSONDecoder().decode(Response.self, from: data)
        switch compare.status {
        case "identical": return .upToDate
        case "ahead": return .available(commits: compare.ahead_by)
        case "behind": return .localChanges(missing: 0)
        case "diverged": return .localChanges(missing: compare.ahead_by)
        default: return .unknown
        }
    }

    public static func status(installed: String?, latest: Build) -> Status? {
        guard let installed, isCommit(installed) else { return .unknown }
        return installed.lowercased() == latest.commit.lowercased() ? .upToDate : nil
    }

    /// SHA completo em hexadecimal: só isso entra em caminhos da API e na comparação.
    public static func isCommit(_ value: String) -> Bool {
        value.count == 40 && value.allSatisfy(\.isHexDigit)
    }

    /// Onde procurar o `gh`: apps abertos pelo Finder não herdam o PATH do terminal.
    public static let ghCandidates = ["/opt/homebrew/bin/gh", "/usr/local/bin/gh", "/usr/bin/gh"]
}
