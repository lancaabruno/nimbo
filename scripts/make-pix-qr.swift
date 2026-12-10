// Gera o QR Code do Pix do site (site/assets/pix-qr.svg) e imprime o código "copia e cola".
//
// Uso, com o código "copia e cola" que o app do banco gera (Pix → Receber → QR Code sem valor):
//   swift scripts/make-pix-qr.swift --code '00020126…6304ABCD'
// ou montando o código a partir da chave (de preferência uma chave aleatória):
//   swift scripts/make-pix-qr.swift --key 123e4567-e89b-12d3-a456-426614174000 --name 'NOME' --city 'CIDADE'
//
// O QR é desenhado pelo Core Image e conferido lendo-o de volta antes de gravar.
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("pix-qr: \(message)\n".utf8))
    exit(1)
}

var options: [String: String] = [:]
var arguments = CommandLine.arguments.dropFirst()
while let flag = arguments.popFirst() {
    guard flag.hasPrefix("--"), let value = arguments.popFirst() else { fail("argumento inválido: \(flag)") }
    options[String(flag.dropFirst(2))] = value
}
let output = URL(fileURLWithPath: options["out"] ?? "site/assets/pix-qr.svg")

// MARK: - Código Pix (BR Code, padrão EMV do Banco Central)

/// CRC16-CCITT (polinômio 0x1021, início 0xFFFF), em 4 dígitos hexadecimais maiúsculos.
func crc16(_ text: String) -> String {
    var crc: UInt16 = 0xFFFF
    for byte in text.utf8 {
        crc ^= UInt16(byte) << 8
        for _ in 0..<8 { crc = crc & 0x8000 != 0 ? (crc << 1) ^ 0x1021 : crc << 1 }
    }
    return String(format: "%04X", crc)
}

func field(_ id: String, _ value: String) -> String {
    let length = value.utf8.count
    guard length <= 99 else { fail("campo \(id) longo demais") }
    return id + String(format: "%02d", length) + value
}

/// Nome e cidade sem acentos e em maiúsculas, como os bancos esperam, nos limites do padrão.
func plain(_ text: String, max: Int) -> String {
    let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
        .uppercased().filter { $0.isASCII }
    return String(folded.prefix(max))
}

let code: String
if let given = options["code"] {
    code = given.trimmingCharacters(in: .whitespacesAndNewlines)
} else if let key = options["key"], let name = options["name"], let city = options["city"] {
    let account = field("00", "br.gov.bcb.pix") + field("01", key)
    let body = field("00", "01") + field("26", account) + field("52", "0000") + field("53", "986")
        + field("58", "BR") + field("59", plain(name, max: 25)) + field("60", plain(city, max: 15))
        + field("62", field("05", "***")) + "6304"
    code = body + crc16(body)
} else {
    fail("informe --code, ou --key com --name e --city")
}

// O código termina no CRC de tudo o que vem antes ("6304" incluído).
guard code.hasPrefix("000201"), code.count > 8 else { fail("o código não parece um Pix copia e cola") }
let expected = crc16(String(code.dropLast(4)))
guard code.suffix(4).uppercased() == expected else { fail("CRC não confere (esperado \(expected)): copie o código inteiro") }

// MARK: - QR Code

let filter = CIFilter.qrCodeGenerator()
filter.message = Data(code.utf8)
filter.correctionLevel = "M"
guard let image = filter.outputImage,
      let bitmap = CIContext().createCGImage(image, from: image.extent) else { fail("não consegui gerar o QR") }

// Confere: lê o QR ampliado de volta e compara com o código.
let enlarged = image.transformed(by: CGAffineTransform(scaleX: 12, y: 12))
let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
let decoded = detector?.features(in: enlarged).compactMap { ($0 as? CIQRCodeFeature)?.messageString }.first
guard decoded == code else { fail("o QR gerado não leu de volta igual ao código") }

// Um módulo por pixel, de cima para baixo.
let width = bitmap.width, height = bitmap.height
var pixels = [UInt8](repeating: 255, count: width * height)
pixels.withUnsafeMutableBytes { buffer in
    let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                            bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                            bitmapInfo: CGImageAlphaInfo.none.rawValue)
    context?.draw(bitmap, in: CGRect(x: 0, y: 0, width: width, height: height))
}
// Cada sequência de módulos escuros numa linha vira um retângulo só.
var path = ""
for y in 0..<height {
    var x = 0
    while x < width {
        guard pixels[y * width + x] < 128 else { x += 1; continue }
        let start = x
        while x < width, pixels[y * width + x] < 128 { x += 1 }
        path += "M\(start) \(y)h\(x - start)v1h-\(x - start)z"
    }
}
let margin = 3  // mais 1 do Core Image: os 4 módulos de margem do padrão
let side = width + margin * 2
let svg = """
<svg xmlns="http://www.w3.org/2000/svg" viewBox="\(-margin) \(-margin) \(side) \(side)" shape-rendering="crispEdges">\
<rect x="\(-margin)" y="\(-margin)" width="\(side)" height="\(side)" fill="#fff"/><path fill="#000" d="\(path)"/></svg>

"""
do { try svg.write(to: output, atomically: true, encoding: .utf8) } catch { fail("não consegui gravar \(output.path)") }
print(code)
