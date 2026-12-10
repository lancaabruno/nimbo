import Foundation
import Testing
@testable import NimboCore

@Suite("Assinatura das atualizações")
struct CodeSignatureTests {
    /// Requisito das releases do Nimbo, assinadas com o certificado "Nimbo Signing".
    private let nimboRequirement = #"identifier "com.lancaabruno.nimbo" and certificate leaf = H"bad9947ff0bf36ee44fb7a79c0c75f76dbce2d06""#
    private let calculator = URL(fileURLWithPath: "/System/Applications/Calculator.app")
    private let textEdit = URL(fileURLWithPath: "/System/Applications/TextEdit.app")

    /// Um app com o identificador do Nimbo assinado ad hoc: o que qualquer um consegue publicar.
    private func impostor(in folder: URL) throws -> URL {
        let app = folder.appending(path: "Nimbo.app")
        let macOS = app.appending(path: "Contents/MacOS")
        try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"), to: macOS.appending(path: "Nimbo"))
        let info: [String: Any] = ["CFBundleIdentifier": "com.lancaabruno.nimbo", "CFBundleExecutable": "Nimbo",
                                   "CFBundlePackageType": "APPL", "CFBundleShortVersionString": "9.9.9"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: app.appending(path: "Contents/Info.plist"))
        let codesign = Process()
        codesign.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        codesign.arguments = ["--force", "--sign", "-", app.path]
        codesign.standardError = FileHandle.nullDevice
        try codesign.run()
        codesign.waitUntilExit()
        try #require(codesign.terminationStatus == 0)
        return app
    }

    private func temporaryFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "nimbo-signature-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @Test("Um app assinado satisfaz o próprio requisito, e outro app não")
    func ownRequirement() throws {
        let requirement = try #require(CodeSignature.designatedRequirement(of: calculator))
        #expect(requirement.contains("com.apple.calculator"))
        #expect(CodeSignature.isValid(calculator, satisfying: requirement))
        #expect(!CodeSignature.isValid(textEdit, satisfying: requirement))
    }

    @Test("Mesmo identificador com assinatura ad hoc não passa por uma release do Nimbo")
    func rejectsImpostor() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try impostor(in: folder)
        // A conferência antiga (assinatura íntegra e identificador certo) aceitava este app.
        #expect(Bundle(url: app)?.bundleIdentifier == "com.lancaabruno.nimbo")
        #expect(CodeSignature.isValid(app))
        #expect(CodeSignature.isAdHoc(app))
        #expect(!CodeSignature.isValid(app, satisfying: nimboRequirement))
        // Uma cópia ad hoc também não serve de referência para conferir atualizações.
        #expect(CodeSignature.designatedRequirement(of: app) == nil)
    }

    @Test("Um bundle alterado depois de assinado é recusado")
    func rejectsTampering() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try impostor(in: folder)
        #expect(CodeSignature.isValid(app))
        let plist = app.appending(path: "Contents/Info.plist")
        try (Data(contentsOf: plist) + Data("\n".utf8)).write(to: plist)
        #expect(!CodeSignature.isValid(app))
    }

    @Test("Sem assinatura ou com requisito ilegível, nada é aceito")
    func rejectsUnsignedAndGarbage() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(CodeSignature.designatedRequirement(of: folder) == nil)
        #expect(!CodeSignature.isValid(folder))
        #expect(!CodeSignature.isValid(calculator, satisfying: "isto não é um requisito"))
        #expect(!CodeSignature.isAdHoc(calculator))
    }
}
