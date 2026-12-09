import Foundation

/// Versão no formato `1.2.3` (aceita o `v` das tags e ignora sufixos como `-beta`).
public struct AppVersion: Comparable, CustomStringConvertible, Sendable {
    public let parts: [Int]

    public init?(_ text: String) {
        var text = text.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("v") || text.hasPrefix("V") { text.removeFirst() }
        let core = text.split(separator: "-", maxSplits: 1).first.map(String.init) ?? ""
        let parts = core.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard !parts.isEmpty, parts.count <= 4, parts.allSatisfy({ $0 != nil }) else { return nil }
        self.parts = parts.compactMap { $0 }
    }

    public var description: String { parts.map(String.init).joined(separator: ".") }

    public static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        let count = max(lhs.parts.count, rhs.parts.count)
        for index in 0..<count {
            let a = index < lhs.parts.count ? lhs.parts[index] : 0
            let b = index < rhs.parts.count ? rhs.parts[index] : 0
            if a != b { return a < b }
        }
        return false
    }

    public static func == (lhs: AppVersion, rhs: AppVersion) -> Bool { !(lhs < rhs) && !(rhs < lhs) }
}

/// O que interessa de `GET /repos/{dono}/{repo}/releases/latest` da API do GitHub.
public struct GitHubRelease: Decodable, Sendable {
    public struct Asset: Decodable, Sendable {
        public let id: Int
        public let name: String
        public let size: Int
        /// Endereço da API do arquivo; com `Accept: application/octet-stream` devolve o conteúdo,
        /// inclusive em repositórios privados.
        public let url: URL
    }

    public let tagName: String
    public let name: String?
    public let body: String?
    public let htmlURL: URL
    public let draft: Bool
    public let prerelease: Bool
    public let publishedAt: Date?
    public let assets: [Asset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name", name, body, htmlURL = "html_url", draft, prerelease
        case publishedAt = "published_at", assets
    }

    public static func decode(_ data: Data) throws -> GitHubRelease {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(GitHubRelease.self, from: data)
    }
}

/// Uma versão mais nova pronta para instalar.
public struct UpdateOffer: Equatable, Sendable {
    public let version: AppVersion
    public let assetURL: URL
    public let assetSize: Int
    public let notesURL: URL
    public let notes: String?

    /// Nome do pacote que `scripts/release.sh` anexa a cada release.
    public static let assetName = "Nimbo.zip"

    /// A release só vira oferta se for publicada, estável, mais nova que a instalada e trouxer o ZIP.
    public static func evaluate(_ release: GitHubRelease, current: AppVersion) -> UpdateOffer? {
        guard !release.draft, !release.prerelease,
              let version = AppVersion(release.tagName), version > current,
              let asset = release.assets.first(where: { $0.name == assetName }) else { return nil }
        let notes = release.body?.trimmingCharacters(in: .whitespacesAndNewlines)
        return UpdateOffer(version: version, assetURL: asset.url, assetSize: asset.size,
                           notesURL: release.htmlURL, notes: notes?.isEmpty == false ? notes : nil)
    }
}
