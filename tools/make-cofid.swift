// Makes the app's UK food table from the CoFID spreadsheet (ENG-T4, E46).
//
//   swift tools/make-cofid.swift <CoFID 2021 .xlsx> [output .json]
//
// Download the spreadsheet from
// https://www.gov.uk/government/publications/composition-of-foods-integrated-dataset-cofid
// ("McCance and Widdowson's Composition of Foods Integrated Dataset 2021", Excel). The output goes to
// EZFeedCore/Sources/EZFeedRules/CoFID/cofid-2021.json unless a path is given. macOS only (it uses
// /usr/bin/unzip). After a new CoFID edition: run this again, then the eval's 3 hand-worked dishes.
//
// Values are per 100 g of food. "Tr" (trace) becomes 0. "N" (present but not measured) and a blank
// cell become null: unknown, never zero (N3, N9). Any other cell text stops the script, so a new
// edition cannot be misread without notice.

import CryptoKit
import Foundation

struct Column {
    let key: String
    let sheet: String
    let code: String
}

// The nutrients the app keeps, matched by the code in each sheet's second row (not by column letter).
let columns: [Column] = [
    .init(key: "energyKcal", sheet: "1.3 Proximates", code: "KCALS"),
    .init(key: "proteinG", sheet: "1.3 Proximates", code: "PROT"),
    .init(key: "fatG", sheet: "1.3 Proximates", code: "FAT"),
    .init(key: "saturatesG", sheet: "1.3 Proximates", code: "SATFOD"),
    .init(key: "carbohydrateG", sheet: "1.3 Proximates", code: "CHO"),
    .init(key: "sugarsG", sheet: "1.3 Proximates", code: "TOTSUG"),
    .init(key: "fibreAOACG", sheet: "1.3 Proximates", code: "AOACFIB"),
    .init(key: "fibreNSPG", sheet: "1.3 Proximates", code: "ENGFIB"),
    .init(key: "sodiumMg", sheet: "1.4 Inorganics", code: "NA"),
    .init(key: "potassiumMg", sheet: "1.4 Inorganics", code: "K"),
    .init(key: "calciumMg", sheet: "1.4 Inorganics", code: "CA"),
    .init(key: "magnesiumMg", sheet: "1.4 Inorganics", code: "MG"),
    .init(key: "phosphorusMg", sheet: "1.4 Inorganics", code: "P"),
    .init(key: "ironMg", sheet: "1.4 Inorganics", code: "FE"),
    .init(key: "copperMg", sheet: "1.4 Inorganics", code: "CU"),
    .init(key: "zincMg", sheet: "1.4 Inorganics", code: "ZN"),
    .init(key: "seleniumUg", sheet: "1.4 Inorganics", code: "SE"),
    .init(key: "iodineUg", sheet: "1.4 Inorganics", code: "I"),
    .init(key: "retinolUg", sheet: "1.5 Vitamins", code: "RET"),
    .init(key: "vitaminAUg", sheet: "1.5 Vitamins", code: "RETEQU"),
    .init(key: "vitaminDUg", sheet: "1.5 Vitamins", code: "VITD"),
    .init(key: "vitaminEMg", sheet: "1.5 Vitamins", code: "VITE"),
    .init(key: "thiaminMg", sheet: "1.5 Vitamins", code: "THIA"),
    .init(key: "riboflavinMg", sheet: "1.5 Vitamins", code: "RIBO"),
    .init(key: "niacinMg", sheet: "1.5 Vitamins", code: "NIACEQU"),
    .init(key: "vitaminB6Mg", sheet: "1.5 Vitamins", code: "VITB6"),
    .init(key: "vitaminB12Ug", sheet: "1.5 Vitamins", code: "VITB12"),
    .init(key: "folateUg", sheet: "1.5 Vitamins", code: "FOLT"),
    .init(key: "vitaminCMg", sheet: "1.5 Vitamins", code: "VITC"),
    // N16: total n-3 polyunsaturated fat per 100 g of food.
    .init(key: "omega3G", sheet: "1.3 Proximates", code: "TOTn3PFOD"),
]

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("MAKE_COFID_FAILED: \(message)\n".utf8))
    exit(1)
}

// MARK: - Reading the .xlsx (a zip of XML files)

func entry(_ name: String, in xlsx: String) -> Data {
    let unzip = Process()
    unzip.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
    unzip.arguments = ["-p", xlsx, name]
    let pipe = Pipe()
    unzip.standardOutput = pipe
    do { try unzip.run() } catch { fail("cannot run unzip: \(error)") }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    unzip.waitUntilExit()
    guard unzip.terminationStatus == 0, !data.isEmpty else { fail("\(name) is missing from \(xlsx)") }
    return data
}

/// Collects the text of every <si> (shared strings) or the attributes of chosen elements.
final class SimpleXML: NSObject, XMLParserDelegate {
    var strings: [String] = []
    var elements: [(name: String, attributes: [String: String])] = []
    private var watched: Set<String>
    private var inSI = false
    private var inT = false
    private var current = ""

    init(watching: Set<String>) { watched = watching }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
                attributes: [String: String] = [:]) {
        if watched.contains(name) { elements.append((name, attributes)) }
        if name == "si" { inSI = true; current = "" }
        if name == "t" && inSI { inT = true }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inT { current += string }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        if name == "t" { inT = false }
        if name == "si" { inSI = false; strings.append(current) }
    }
}

/// Reads one sheet into rows of column letter -> cell text.
final class SheetReader: NSObject, XMLParserDelegate {
    let shared: [String]
    var rows: [[String: String]] = []
    private var row: [String: String] = [:]
    private var column = ""
    private var type = ""
    private var text = ""
    private var inValue = false

    init(shared: [String]) { self.shared = shared }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
                attributes: [String: String] = [:]) {
        switch name {
        case "row": row = [:]
        case "c":
            column = String((attributes["r"] ?? "").prefix { $0.isLetter })
            type = attributes["t"] ?? ""
            text = ""
        case "v", "t": inValue = true
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inValue { text += string }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        switch name {
        case "v", "t": inValue = false
        case "c":
            if type == "s", let index = Int(text), shared.indices.contains(index) {
                row[column] = shared[index]
            } else {
                row[column] = text
            }
        case "row": rows.append(row)
        default: break
        }
    }
}

func parse(_ data: Data, with delegate: XMLParserDelegate) {
    let parser = XMLParser(data: data)
    parser.delegate = delegate
    guard parser.parse() else { fail("XML error: \(parser.parserError.map { "\($0)" } ?? "unknown")") }
}

// MARK: - Main

let arguments = CommandLine.arguments
guard arguments.count >= 2 else {
    fail("no spreadsheet given. fix: swift tools/make-cofid.swift <CoFID 2021 .xlsx> [output .json]")
}
let xlsx = arguments[1]
let output = arguments.count >= 3 ? arguments[2] : "EZFeedCore/Sources/EZFeedRules/CoFID/cofid-2021.json"
guard let source = FileManager.default.contents(atPath: xlsx) else { fail("cannot read \(xlsx)") }
let sourceHash = SHA256.hash(data: source).map { String(format: "%02x", $0) }.joined()

let sharedReader = SimpleXML(watching: [])
parse(entry("xl/sharedStrings.xml", in: xlsx), with: sharedReader)

let workbook = SimpleXML(watching: ["sheet"])
parse(entry("xl/workbook.xml", in: xlsx), with: workbook)
let relations = SimpleXML(watching: ["Relationship"])
parse(entry("xl/_rels/workbook.xml.rels", in: xlsx), with: relations)
var targets: [String: String] = [:]
for relation in relations.elements {
    if let id = relation.attributes["Id"], let target = relation.attributes["Target"] { targets[id] = target }
}
var sheetPaths: [String: String] = [:]
for sheet in workbook.elements {
    if let name = sheet.attributes["name"], let id = sheet.attributes["r:id"], let target = targets[id] {
        sheetPaths[name] = target.hasPrefix("/") ? String(target.dropFirst()) : "xl/" + target
    }
}

struct Sheet {
    let rows: [[String: String]]   // food rows only
    let columnForCode: [String: String]
}

var sheets: [String: Sheet] = [:]
for name in Set(columns.map(\.sheet)) {
    guard let path = sheetPaths[name] else { fail("sheet \"\(name)\" is missing") }
    let reader = SheetReader(shared: sharedReader.strings)
    parse(entry(path, in: xlsx), with: reader)
    guard reader.rows.count > 3 else { fail("sheet \"\(name)\" has no foods") }
    var columnForCode: [String: String] = [:]
    for (letter, code) in reader.rows[1] where !code.isEmpty { columnForCode[code] = letter }
    // Rows 1-3 are headings; a food row has a food code in column A.
    let foods = reader.rows.dropFirst(3).filter { !($0["A"] ?? "").isEmpty }
    sheets[name] = Sheet(rows: Array(foods), columnForCode: columnForCode)
}

let first = sheets["1.3 Proximates"]!
for (name, sheet) in sheets where sheet.rows.map({ $0["A"] }) != first.rows.map({ $0["A"] }) {
    fail("sheet \"\(name)\" does not list the same foods in the same order as 1.3 Proximates")
}

func value(_ cell: String?, food: String, key: String) -> String {
    let text = (cell ?? "").trimmingCharacters(in: .whitespaces)
    if text.isEmpty || text == "N" { return "null" }
    if text == "Tr" { return "0" }
    guard let number = Double(text), number.isFinite, number >= 0 else {
        fail("food \(food), \(key): unexpected cell \"\(text)\"")
    }
    if number == number.rounded(), abs(number) < 1e12 { return String(Int(number)) }
    return "\(number)"
}

func jsonString(_ text: String) -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .withoutEscapingSlashes
    return String(decoding: try! encoder.encode(text), as: UTF8.self)
}

var seen: [String: Int] = [:]
var lines: [String] = []
for (index, food) in first.rows.enumerated() {
    let code = food["A"]!
    // CoFID 2021 uses code 13-669 twice; a repeated code gets "#2", "#3"... so every ID is unique.
    seen[code, default: 0] += 1
    let id = seen[code]! == 1 ? code : "\(code)#\(seen[code]!)"
    guard let name = food["B"], !name.isEmpty else { fail("food \(code) has no name") }
    var fields = [jsonString(id), jsonString(name), jsonString(food["D"] ?? "")]
    for column in columns {
        let sheet = sheets[column.sheet]!
        guard let letter = sheet.columnForCode[column.code] else {
            fail("sheet \"\(column.sheet)\" has no \(column.code) column")
        }
        fields.append(value(sheet.rows[index][letter], food: code, key: column.key))
    }
    lines.append("[" + fields.joined(separator: ",") + "]")
}

let header = """
{
"edition": "CoFID 2021",
"licence": "Contains public sector information licensed under the Open Government Licence v3.0. Source: McCance and Widdowson's Composition of Foods Integrated Dataset 2021, Public Health England.",
"source": "https://www.gov.uk/government/publications/composition-of-foods-integrated-dataset-cofid",
"sourceSHA256": "\(sourceHash)",
"perGrams": 100,
"fields": ["id", "name", "group", \(columns.map { jsonString($0.key) }.joined(separator: ", "))],
"foods": [

"""
let text = header + lines.joined(separator: ",\n") + "\n]\n}\n"
do {
    try FileManager.default.createDirectory(
        at: URL(fileURLWithPath: output).deletingLastPathComponent(), withIntermediateDirectories: true)
    try text.write(toFile: output, atomically: true, encoding: .utf8)
} catch {
    fail("cannot write \(output): \(error)")
}
print("make-cofid: \(lines.count) foods, \(columns.count) nutrients -> \(output) (\(text.utf8.count / 1024) KB)")
