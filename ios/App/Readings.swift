import Foundation
import SwiftSoup

struct ReaderError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

private extension Array where Element == Int {
    /// Zero oznacza opcjonalny wstęp. Rozdziały muszą zaczynać się od 1 i nie mieć luk.
    var isChapterList: Bool {
        let chapters = first == 0 ? dropFirst() : self[...]
        return !chapters.isEmpty && chapters.enumerated().allSatisfy { $0.element == $0.offset + 1 }
    }
}

struct Reading: Equatable, Codable {
    let name: String
    let text: String
    var verses: [Verse] = []

    var textWithoutVerseNumbers: String?
    var origin: Origin?

    enum Origin: Equatable, Codable {
        case bible(code: String, chapters: [Int], selected: Int?)
        case liturgy(ReadingDate, Part)
    }

    var validForPlayback: Bool {
        let length = text.utf16.count
        guard !text.isEmpty, !name.isEmpty, !name.contains("/"),
              verses.allSatisfy({ $0.number > 0 && $0.offset >= 0 && $0.offset <= length - String($0.number).utf16.count }) else {
            return false
        }
        switch origin {
        case .bible(let code, let chapters, let selected):
            return Book.all.contains { $0.code == code } && chapters.isChapterList
                && (selected.map(chapters.contains) ?? true)
        case .liturgy(let date, _):
            return (2000...ReadingDate().year + 1).contains(date.year)
                && (1...12).contains(date.month) && (1...date.lastDay).contains(date.day)
        case nil: return true
        }
    }

    func speechText(readVerseNumbers: Bool) -> String {
        readVerseNumbers ? text : (textWithoutVerseNumbers ?? text)
    }

    struct Verse: Equatable, Codable {
        let number: Int
        let offset: Int
        var chapter: Int?

        var label: String {
            if let chapter { return "Rozdział \(chapter), werset \(number)" }
            return "Werset \(number)"
        }
    }

    func writeTXT(in directory: URL) throws -> URL {
        let filename = name.replacingOccurrences(of: "/", with: "-") + ".txt"
        let url = directory.appendingPathComponent(filename)
        try Data(text.utf8).write(to: url, options: .atomic)
        return url
    }
}

/// Przechowuje w pamięci tylko bieżącą księgę. Po błędzie można dokończyć
/// pobieranie bez ponownego odpytywania źródła o gotowe rozdziały.
@MainActor
final class BookLoader {
    let book: Book
    let numbers: [Int]
    private let service: BibleService
    private var ready: [Int: Reading] = [:]
    private var indexPage: (url: URL, data: Data)?
    private var lastPage: (url: URL, data: Data)?

    /// Strona spisu zawiera także pierwszy rozdział. Nie pobieraj jej ponownie po wstępie.
    static func open(_ book: Book, service: BibleService) async throws -> BookLoader {
        let url = try service.chapterURL(book, 1)
        let data = try await service.fetch(url)
        try Task.checkCancellation()
        let numbers = try await BibleService { _ in data }.chapters(book)
        let loader = BookLoader(book: book, numbers: numbers, service: service)
        loader.indexPage = (url, data)
        return loader
    }

    init(book: Book, numbers: [Int], service: BibleService) {
        self.book = book
        self.numbers = numbers
        self.service = service
    }

    private func chapter(_ number: Int) async throws -> Reading {
        if let value = ready[number] { return value }
        let url = try service.chapterURL(book, number)
        // Dwa kolejne rozdziały lub wstęp i treść listu bywają pod jednym adresem.
        let data: Data
        if let indexPage, indexPage.url == url {
            data = indexPage.data
            self.indexPage = nil
        } else if let lastPage, lastPage.url == url {
            data = lastPage.data
        } else {
            data = try await service.fetch(url)
        }
        try Task.checkCancellation()
        var value = try await BibleService { _ in data }.chapter(book, number)
        try Task.checkCancellation()
        lastPage = (url, data)
        value.origin = .bible(code: book.code, chapters: numbers, selected: number)
        ready[number] = value
        return value
    }

    func load(_ selected: Int?, progress: (String) -> Void) async throws -> Reading {
        guard numbers.isChapterList, let total = numbers.last else {
            throw ReaderError("Brak pełnej listy rozdziałów.")
        }
        if let selected {
            guard numbers.contains(selected) else { throw ReaderError("Brak wybranego rozdziału.") }
            return try await chapter(selected)
        }
        var text = [String](), unnumbered = [String]()
        var verses = [Reading.Verse]()
        var offset = 0
        for number in numbers {
            try Task.checkCancellation()
            let label = number == 0 ? "wstęp" : "rozdział \(number) z \(total)"
            progress("Pobieranie całej księgi: \(label)…")
            let part: Reading
            do { part = try await chapter(number) }
            catch {
                try Task.checkCancellation()
                let detail = (error as? ReaderError)?.message ?? "Sprawdź połączenie z internetem."
                throw ReaderError("Nie udało się pobrać całej księgi (\(label)). \(detail) Ponów tę samą czynność, aby dokończyć pobieranie.")
            }
            verses += part.verses.map { Reading.Verse(number: $0.number, offset: offset + $0.offset, chapter: number) }
            text.append(part.text)
            unnumbered.append(part.speechText(readVerseNumbers: false))
            offset += part.text.utf16.count + 2
        }
        return Reading(name: book.name + " — całość", text: text.joined(separator: "\n\n"), verses: verses,
                       textWithoutVerseNumbers: unnumbered.joined(separator: "\n\n"),
                       origin: .bible(code: book.code, chapters: numbers, selected: nil))
    }
}

struct ReadingDate: Equatable, Codable {
    static let months = ["styczeń", "luty", "marzec", "kwiecień", "maj", "czerwiec",
                         "lipiec", "sierpień", "wrzesień", "październik", "listopad", "grudzień"]
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        return calendar
    }
    var year: Int
    var month: Int
    var day: Int

    init(_ date: Date = Date()) {
        let parts = Self.calendar.dateComponents([.year, .month, .day], from: date)
        year = parts.year ?? 2000
        month = parts.month ?? 1
        day = parts.day ?? 1
    }

    var lastDay: Int {
        let first = DateComponents(calendar: Self.calendar, year: year, month: month, day: 1)
        return first.date.flatMap { Self.calendar.range(of: .day, in: .month, for: $0)?.count } ?? 28
    }
    mutating func clampDay() { day = min(max(day, 1), lastDay) }
    var iso: String { String(format: "%04d-%02d-%02d", year, month, day) }
    var isHolySaturday: Bool {
        guard month == 3 || month == 4 else { return false }
        // Wielkanoc gregoriańska: algorytm Meeusa, Jonesa i Butchera.
        let cycle = year % 19, century = year / 100, withinCentury = year % 100
        let correction = (century - (century + 8) / 25 + 1) / 3
        let moon = (19 * cycle + century - century / 4 - correction + 15) % 30
        let weekday = (32 + 2 * (century % 4) + 2 * (withinCentury / 4) - moon - withinCentury % 4) % 7
        let offset = moon + weekday - 7 * ((cycle + 11 * moon + 22 * weekday) / 451) + 114
        let easterMonth = offset / 31, easterDay = offset % 31 + 1
        if easterDay == 1 { return month == 3 && day == 31 }
        return month == easterMonth && day == easterDay - 1
    }

    var title: String {
        let formatter = DateFormatter()
        formatter.calendar = Self.calendar
        formatter.locale = Locale(identifier: "pl_PL")
        formatter.dateFormat = "EEEE, d MMMM yyyy"
        let date = DateComponents(calendar: Self.calendar, year: year, month: month, day: day).date
        return date.map(formatter.string(from:)) ?? iso
    }
}

enum Part: String, CaseIterable, Codable {
    case all = "Cała liturgia", first = "Pierwsze czytanie", second = "Drugie czytanie"
    case psalm = "Psalm", acclamation = "Aklamacja", gospel = "Ewangelia"
}

struct SearchHit: Equatable {
    struct Chapter: Hashable {
        let book: Book
        let number: Int

        init?(href: String, base: URL) {
            guard let url = URL(string: href, relativeTo: base)?.absoluteURL,
                  url.scheme == "https", url.host == "twojabiblia.pl",
                  url.user == nil, url.password == nil, url.port == nil else { return nil }
            let parts = url.path.split(separator: "/")
            guard parts.count == 3, parts[0] == "czytaj",
                  let book = Book.all.first(where: { $0.code == parts[1] }),
                  parts[2].allSatisfy({ $0.isASCII && $0.isNumber }),
                  let number = Int(parts[2]) else { return nil }
            self.book = book
            self.number = number
        }
    }
    let title: String
    let excerpt: String
    let chapter: Chapter?
    var text: String { title + "\n" + excerpt }

    func matchingChapter(in candidates: [Reading]) throws -> Reading {
        if candidates.count == 1, let only = candidates.first { return only }
        func words(_ text: String) -> String {
            text.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
        }
        let phrase = words(excerpt)
        if !phrase.isEmpty, let found = candidates.first(where: { words($0.speechText(readVerseNumbers: false)).contains(phrase) }) {
            return found
        }
        throw ReaderError("Nie udało się przypisać fragmentu do rozdziału. Tekst trafienia pozostaje na liście.")
    }
}

struct SearchPage {
    let items: [SearchHit]
    let previous: URL?
    let next: URL?
}

struct BibleService {
    typealias Fetch = (URL) async throws -> Data
    let fetch: Fetch
    static let source = "Źródło: TwojaBiblia.pl. Biblia Tysiąclecia, wydanie V."
    static let categories = ["Losowo", "Zagrzewające do życia i pracy", "Kiedy jest mi smutno",
                             "Na dobry dzień", "Kiedy brak mi sił"]

    init(fetch: @escaping Fetch = BibleService.download) { self.fetch = fetch }

    static func download(_ url: URL) async throws -> Data {
        guard url.scheme == "https", let host = url.host, ["twojabiblia.pl", "liturgia.wiara.pl"].contains(host) else {
            throw ReaderError("Niepoprawny adres źródła.")
        }
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        for attempt in 0...1 {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse,
              http.url?.scheme == "https", http.url?.host == host else {
                throw ReaderError("Niepoprawna odpowiedź serwisu \(host).")
            }
            if (200..<300).contains(http.statusCode) { return data }
            if http.statusCode == 429 {
                if attempt == 0, let value = http.value(forHTTPHeaderField: "Retry-After"),
                   let seconds = Int(value), (1...5).contains(seconds) {
                    try await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000)
                    continue
                }
                if let value = http.value(forHTTPHeaderField: "Retry-After"), let seconds = Int(value), seconds > 5 {
                    let retry = Date().addingTimeInterval(TimeInterval(min(seconds, 86_400)))
                    let time = retry.formatted(.dateTime.locale(Locale(identifier: "pl_PL")).hour().minute().second())
                    throw ReaderError("Serwis \(host) ogranicza liczbę pobrań. Spróbuj ponownie po \(time).")
                }
                throw ReaderError("Serwis \(host) chwilowo ogranicza liczbę pobrań. Spróbuj ponownie za chwilę.")
            }
            throw ReaderError("Serwis \(host) zwrócił błąd \(http.statusCode). Spróbuj ponownie.")
        }
        throw ReaderError("Serwis jest chwilowo niedostępny.")
    }

    private func address(_ path: String, _ query: [URLQueryItem] = []) throws -> URL {
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = "twojabiblia.pl"
        parts.percentEncodedPath = path
        if !query.isEmpty {
            parts.queryItems = query
            parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        guard let url = parts.url else { throw ReaderError("Niepoprawny adres źródła.") }
        return url
    }

    private func document(_ url: URL) async throws -> Document {
        let data = try await fetch(url)
        guard let html = String(data: data, encoding: .utf8) else {
            throw ReaderError("Nie udało się odczytać kodowania strony.")
        }
        return try SwiftSoup.parse(html, url.absoluteString)
    }

    private func plain(_ node: Element) throws -> String {
        var html = try node.html()
        func replace(_ pattern: String, _ value: String) {
            html = html.replacingOccurrences(of: pattern, with: value, options: .regularExpression)
        }
        replace(#"(?is)<!--.*?-->|<(script|style)\b[^>]*>.*?</\1\s*>"#, "")
        replace(#"\s+"#, " ")
        replace(#"(?i)<br\b[^>]*>"#, "\n")
        replace(#"(?i)</(?:p|div|li|h[1-6])\s*>"#, "\n\n")
        replace("<[^>]*>", "")
        html = try Entities.unescape(html).replacingOccurrences(of: "\u{a0}", with: " ")
        replace(#"[ \t]*\n[ \t]*"#, "\n")
        replace(#"\n{3,}"#, "\n\n")
        return html.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func liturgy(_ date: ReadingDate, _ part: Part) async throws -> Reading {
        var paragraphs = [date.title]
        let name = "\(date.iso) - \(part.rawValue)"
        let published = try await publishedLiturgy(date)
        if date.isHolySaturday {
            let note = "W Wielką Sobotę Kościół trwa przy grobie Pana i w ciągu dnia nie sprawuje Mszy Świętej. Po zapadnięciu zmroku rozpoczyna się Wigilia Paschalna, która należy już do Niedzieli Zmartwychwstania Pańskiego."
            paragraphs.append(note + (published == nil
                ? " TwojaBiblia.pl nie udostępnia na tę datę czytań Wigilii Paschalnej."
                : " Poniżej znajdziesz czytania Wigilii Paschalnej."))
        }
        if let published {
            if date.month == 12 && date.day == 25 {
                paragraphs += try await christmasReadings(date, published: published, part: part)
            } else {
                paragraphs += [try Self.select(published, part), Self.source]
            }
        } else if !date.isHolySaturday {
            throw ReaderError("TwojaBiblia.pl nie udostępnia czytań dla tej daty.")
        }
        return Reading(name: name, text: paragraphs.joined(separator: "\n\n"), origin: .liturgy(date, part))
    }

    private func publishedLiturgy(_ date: ReadingDate) async throws -> String? {
        let calendarURL = try address("/wp-json/post-calendar/v1/month", [
            URLQueryItem(name: "year", value: String(date.year)), URLQueryItem(name: "month", value: String(date.month))])
        let data = try await fetch(calendarURL)
        let calendar = try JSONSerialization.jsonObject(with: data)
        if let empty = calendar as? [Any], empty.isEmpty { return nil }
        guard let days = calendar as? [String: Any] else { throw ReaderError("Niepoprawny kalendarz czytań.") }
        guard let entry = days[String(date.day)] else { return nil }
        guard let fields = entry as? [String: Any], let link = fields["url"] as? String,
              let url = URL(string: link), url.scheme == "https", url.host == "twojabiblia.pl",
              url.path.hasPrefix("/czytanie/" + date.iso.replacingOccurrences(of: "-", with: "/") + "/") else {
            throw ReaderError("Adres czytań nie zgadza się z wybraną datą.")
        }
        let page = try await document(url)
        let justified = try page.select("div[style]").filter {
            try $0.attr("style").lowercased().filter { !$0.isWhitespace }.contains("text-align:justify")
        }
        for node in justified + (try page.select("div[itemprop=text]").array()) {
            let text = try plain(node)
            guard text.localizedCaseInsensitiveContains("psalm"), text.localizedCaseInsensitiveContains("ewangelia") else { continue }
            let notice = #"(?im)(?:^W wigilię [^\n]*?Msza Święta wigilijna tej uroczystości\.[ \t\n]*)?Jeśli chcesz zapoznać się z[^\n]*?kliknij[ \t]+TUTAJ\.?[ \t]*\n*"#
            return text.replacingOccurrences(of: notice, with: "", options: .regularExpression)
        }
        throw ReaderError("Strona zmieniła układ lub nie zawiera pełnego tekstu czytań.")
    }

    private func christmasReadings(_ date: ReadingDate, published: String, part: Part) async throws -> [String] {
        let titles = ["Msza o świcie", "Msza w dzień"]
        var text = published
        var added: [String] = [], missing: [String] = []
        guard let indexURL = URL(string: "https://liturgia.wiara.pl/kalendarz/67b53.Czytania-mszalne/" + date.iso) else {
            throw ReaderError("Niepoprawny adres lekcjonarza.")
        }
        let lines = published.components(separatedBy: .newlines)
        let needed = titles.filter { title in
            !lines.contains { $0.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare(title) == .orderedSame }
        }
        if needed.isEmpty { return [try Self.select(text, part, labelMass: true), Self.source] }
        let index: Document
        do {
            index = try await document(indexURL)
        } catch {
            try Task.checkCancellation()
            return [try Self.select(text, part, labelMass: true), Self.missingMasses(needed), Self.source]
        }
        for title in needed {
            do {
                let reading = try await christmasMass(title, index: index, base: indexURL)
                let section = title.uppercased() + "\n\n" + reading
                if title == titles[0], let day = text.range(of: #"(?im)^MSZA W DZIEŃ[ \t]*$"#, options: .regularExpression) {
                    text.insert(contentsOf: section + "\n\n", at: day.lowerBound)
                } else {
                    text += "\n\n" + section
                }
                added.append(title)
            } catch {
                try Task.checkCancellation()
                missing.append(title)
            }
        }
        var result = [try Self.select(text, part, labelMass: true)]
        if !missing.isEmpty {
            result.append(Self.missingMasses(missing))
        }
        result.append(Self.source)
        if !added.isEmpty {
            result.append("Źródło dodatkowych czytań (" + added.joined(separator: ", ") + "): liturgia.wiara.pl, lekcjonarz z 2015 roku.")
        }
        return result
    }

    private static func missingMasses(_ titles: [String]) -> String {
        "Nie udało się pobrać: " + titles.joined(separator: ", ") + ". Pokazano dostępne czytania."
    }

    private func christmasMass(_ title: String, index: Document, base: URL) async throws -> String {
        let invalid = ReaderError("Serwis liturgia.wiara.pl nie udostępnił pełnych czytań: " + title + ".")
        let links = try index.select("a[href]")
        guard let link = try links.first(where: {
            try $0.text().components(separatedBy: "-").last?.trimmingCharacters(in: .whitespacesAndNewlines)
                .caseInsensitiveCompare(title) == .orderedSame
        }), let url = try URL(string: link.attr("href"), relativeTo: base)?.absoluteURL,
              url.scheme == "https", url.host == base.host,
              url.deletingLastPathComponent().path == base.path, Int(url.lastPathComponent) != nil,
              let anchor = url.fragment, anchor.range(of: #"^Par[0-9]+$"#, options: .regularExpression) != nil else { throw invalid }
        let page = try await document(url)
        guard let mark = try page.select("a[name=\(anchor)]").first(),
              let block = mark.parents().first(where: { $0.hasClass("txt__rich-area") }) else { throw invalid }
        try mark.remove()
        for heading in try block.select("p.block-title") {
            guard let verse = try heading.nextElementSibling(), verse.hasClass("bible-verse") else { continue }
            try heading.text(heading.text() + " (" + verse.text() + ")")
            try verse.remove()
        }
        let text = try plain(block)
        guard text.localizedCaseInsensitiveContains("psalm"), text.localizedCaseInsensitiveContains("ewangelia") else { throw invalid }
        return text
    }

    static func select(_ text: String, _ part: Part, labelMass: Bool = false) throws -> String {
        guard part != .all else { return text }
        // Grupy 1–5 odpowiadają wybieranym częściom; szósta przechowuje cały tytuł Mszy.
        let pattern = #"(?im)^(?:(PIERWSZE CZYTANIE|I CZYTANIE)|(DRUGIE CZYTANIE|II CZYTANIE)|"#
            + #"((?:\d+[ \t]+)?(?:PSALM RESPONSORYJNY|PSALM))|(ŚPIEW PRZED EWANGELIĄ|AKLAMACJA)|(EWANGELIA)|"#
            + #"(?:TRZECIE|CZWARTE|PIĄTE|SZÓSTE|SIÓDME|ÓSME) CZYTANIE)"#
            + #"(?=[ \t]*(?:\(|\r?$|[–:])|[ \t]+(?:W CZASIE|DŁUŻSZA|KRÓTSZA|WERSJA)\b)|"#
            + #"^(MSZA(?=[ \t(–:]|$)(?-i:[^\n\p{Ll}]*)|MSZA[ \t]*(?:\(|[–:]|W CZASIE\b)[^\n]*)(?=\r?$)"#
        let regex = try NSRegularExpression(pattern: pattern)
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        let group = Part.allCases.firstIndex(of: part) ?? 0
        var sections: [String] = []
        let includeMassTitles = labelMass || matches.filter { $0.range(at: 6).location != NSNotFound }.count > 1
        var mass: String?
        for (i, match) in matches.enumerated() {
            if match.range(at: 6).location != NSNotFound {
                mass = ns.substring(with: match.range).trimmingCharacters(in: .whitespacesAndNewlines)
                continue
            }
            guard match.range(at: group).location != NSNotFound else { continue }
            if includeMassTitles, let title = mass {
                sections.append(title)
                mass = nil
            }
            let end = i + 1 < matches.count ? matches[i + 1].range.location : ns.length
            sections.append(ns.substring(with: NSRange(location: match.range.location, length: end - match.range.location))
                .trimmingCharacters(in: .whitespacesAndNewlines))
        }
        guard !sections.isEmpty else { throw ReaderError("Wybrana część liturgii nie jest dostępna dla tej daty.") }
        return sections.joined(separator: "\n\n")
    }

    func chapters(_ book: Book) async throws -> [Int] {
        let page = try await document(chapterURL(book, 1))
        var numbers = try page.select(".chapter-selector a").compactMap { try Int($0.text()) }
        if numbers == [0], Self.singleChapterBooks.contains(book.code) { numbers.append(1) }
        if numbers.first == 1, Self.sharedIntros[book.code] != nil { numbers.insert(0, at: 0) }
        if let next = Self.continuations[book.code], let index = numbers.firstIndex(of: next - 1),
           !numbers.contains(next) {
            numbers.insert(next, at: index + 1)
        }
        guard numbers.isChapterList else {
            throw ReaderError("Nie udało się odczytać pełnej listy rozdziałów.")
        }
        return numbers
    }

    private static let singleChapterBooks = ["Ab", "Flm", "Jud", "2-J", "3-J"]
    // Źródło publikuje wspólne wprowadzenie tylko przy pierwszej księdze danej grupy.
    private static let sharedIntros: [String: (source: String, description: String)] = [
        "2-Sm": ("1-Sm", "Ksiąg Samuela"),
        "2-Krl": ("1-Krl", "Ksiąg Królewskich"),
        "2-Krn": ("1-Krn", "Ksiąg Kronik"),
        "Ne": ("Ezd", "Ksiąg Ezdrasza i Nehemiasza"),
        "2-J": ("1-J", "Listów św. Jana"),
        "3-J": ("1-J", "Listów św. Jana")
    ]
    // Tylko potwierdzone połączenia. Nie uzupełniamy nieznanych luk w spisie.
    private static let continuations = ["Rdz": 50, "2-Sm": 16, "Jer": 43]

    func chaptersForSearch(_ ref: SearchHit.Chapter) async throws -> [Reading] {
        let code = ref.book.code
        if ref.number == 0 && ["2-J", "3-J"].contains(code) {
            // Ich wspólny wstęp pochodzi z innej strony (1-J); ten odnośnik wskazuje list.
            return [try await chapter(ref.book, 1)]
        }
        let candidates: [Int]
        if ref.number == 0 && Self.singleChapterBooks.contains(code) { candidates = [0, 1] }
        else if let next = Self.continuations[code], ref.number == next - 1 { candidates = [next - 1, next] }
        else { return [try await chapter(ref.book, ref.number)] }

        // Dwa logiczne rozdziały pod jednym adresem. Pobierz stronę tylko raz.
        let data = try await fetch(address("/czytaj/\(code)/\(ref.number)/"))
        let local = BibleService { _ in data }
        var readings: [Reading] = []
        for number in candidates {
            do { readings.append(try await local.chapter(ref.book, number)) }
            catch let error as ReaderError where error.message == Self.noChapter { continue }
        }
        guard !readings.isEmpty else { throw ReaderError(Self.noChapter) }
        return readings
    }

    private static let noChapter = "TwojaBiblia.pl nie udostępnia tekstu tego rozdziału."

    func chapterURL(_ book: Book, _ number: Int) throws -> URL {
        let code = number == 0 ? Self.sharedIntros[book.code]?.source ?? book.code : book.code
        let index: Int
        if Self.singleChapterBooks.contains(code) { index = 0 }
        else if Self.continuations[code] == number { index = number - 1 }
        else { index = number }
        return try address("/czytaj/\(code)/\(index)/")
    }

    func chapter(_ book: Book, _ number: Int) async throws -> Reading {
        let url = try chapterURL(book, number)
        let shared = number == 0 ? Self.sharedIntros[book.code] : nil
        let code = shared?.source ?? book.code
        let combined = Self.singleChapterBooks.contains(code)
        let index = url.lastPathComponent
        let page = try await document(url)
        try page.select(".footnote-trigger").remove()
        var paragraphs: [String] = []
        var titles = 0
        let start = ["2-J", "3-J"].contains(code) ? 1 : 2
        let continuation = Self.continuations[code].flatMap { index == String($0 - 1) ? $0 : nil }
        var afterBoundary = false
        for node in try page.select("p[data-chapter=\(index)]") {
            if node.hasClass("A5-KSIEGATYTUL") {
                titles += 1
                if combined && (number == 0 ? titles == start : titles > start) { break }
                continue
            }
            if combined && number > 0 && titles < start { continue }
            if let continuation {
                if !afterBoundary, node.hasClass("inicjal2znaki") {
                    let marks = try node.select("span.num")
                    let digits = try marks.map { try $0.text() }
                    // Osobny inicjał (Rdz 50) lub numer przed pierwszym wersetem (2 Sm 16, Jr 43).
                    if digits == String(continuation).map(String.init),
                       try node.text().filter({ !$0.isWhitespace }) == String(continuation) {
                        afterBoundary = true
                        continue
                    }
                    if digits.starts(with: [String(continuation), "1"]) {
                        afterBoundary = true
                        try marks.first()?.remove()
                    }
                }
                if afterBoundary != (number == continuation) { continue }
            }
            guard !node.hasClass("initial") else { continue }
            if node.hasClass("inicjal2znaki"), try node.text().allSatisfy({ $0.isNumber || $0.isWhitespace }) { continue }
            if number > 0 {
                for mark in try node.select("span.num") {
                    let value = try mark.text()
                    if let verse = Int(value), verse > 0 {
                        try mark.text("\u{E000}" + value + "\u{E001}")
                    }
                }
            }
            var text = try plain(node)
            // W Lamentacjach źródło skleja nazwę litery z numerem, np. „Bet2”.
            if code == "Lm", number > 0,
               node.hasClass("A4tekstBIBLALAMENTACJE2") || node.hasClass("A4tekstBIBLALAMENTACJE") {
                text = text.replacingOccurrences(of: #"^(\p{L}+)([0-9]+)(?=\s)"#,
                    with: "$1 \u{E000}$2\u{E001}", options: .regularExpression)
            }
            // Ostatni werset Rdz 50 jest zwykłym tekstem sformatowanym jak wstęp.
            if code == "Rdz", number == 50, node.hasClass("A4WSTEPtekst"), text.hasPrefix("26 ") {
                text = "\u{E000}26\u{E001}" + text.dropFirst(2)
            }
            if !text.isEmpty { paragraphs.append(text) }
        }
        guard !paragraphs.isEmpty else { throw ReaderError(Self.noChapter) }
        let title = book.name + (number == 0 ? " — wstęp" : " — rozdział \(number)")
        if let shared { paragraphs.insert("Wspólny wstęp do \(shared.description).", at: 0) }
        let marked = ([title] + paragraphs + [Self.source + "\n" + url.absoluteString]).joined(separator: "\n\n") as NSString
        let markers = try NSRegularExpression(pattern: "\u{E000}([0-9]+)\u{E001}")
        let clean = NSMutableString(capacity: marked.length)
        var verses: [Reading.Verse] = []
        var position = 0
        for match in markers.matches(in: marked as String, range: NSRange(location: 0, length: marked.length)) {
            clean.append(marked.substring(with: NSRange(location: position, length: match.range.location - position)))
            let digits = marked.substring(with: match.range(at: 1))
            if let value = Int(digits), value > (verses.last?.number ?? 0) {
                verses.append(.init(number: value, offset: clean.length))
            }
            clean.append(digits)
            position = NSMaxRange(match.range)
        }
        clean.append(marked.substring(from: position))
        let withoutNumbers = verses.isEmpty ? nil : markers.stringByReplacingMatches(
            in: marked as String, range: NSRange(location: 0, length: marked.length), withTemplate: "")
        return Reading(name: title, text: clean as String, verses: verses, textWithoutVerseNumbers: withoutNumbers)
    }

    func quote(_ category: String) async throws -> Reading {
        let key = Data((category == Self.categories[0] ? "0" : category).utf8).base64EncodedString()
        let component = key.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        let data = try await fetch(address("/wp-json/tbapi/v1/get_quote/" + component))
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              String(describing: json["status"] ?? "") == "200", let body = json["body_response"] as? [String: Any] else {
            throw ReaderError("Nie udało się wylosować cytatu.")
        }
        func field(_ name: String) throws -> String {
            guard let html = body[name] as? String else { throw ReaderError("Niepełny cytat.") }
            let text = try SwiftSoup.parseBodyFragment(html).text()
            guard !text.isEmpty else { throw ReaderError("Puste pole cytatu.") }
            return text
        }
        let text = try field("book") + " — " + field("siglum") + "\n\n" + field("content")
        return Reading(name: "Cytat biblijny - \(ReadingDate().iso)", text: text + "\n\nBiblia Tysiąclecia, wydanie V.")
    }

    func search(_ query: String, page link: URL? = nil) async throws -> SearchPage {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ReaderError("Wpisz słowo lub frazę do wyszukania.") }
        let url = try link ?? address("/", [URLQueryItem(name: "s", value: query)])
        let page = try await document(url)
        guard try page.select("h1,h2,h3,h4,h5,h6").contains(where: { try $0.text().lowercased() == "wyniki wyszukiwania" }) else {
            throw ReaderError("Nie udało się odczytać strony wyników TwojaBiblia.pl.")
        }
        let items = try page.select("a.search-item").map { node -> SearchHit in
            guard let title = try node.select("strong").first(), let body = try node.select("div").first() else {
                throw ReaderError("Strona zmieniła układ wyników wyszukiwania.")
            }
            return try SearchHit(title: plain(title), excerpt: plain(body),
                                 chapter: SearchHit.Chapter(href: node.attr("href"), base: url))
        }
        func pageLink(_ direction: String) throws -> URL? {
            guard let path = try page.select("a.page-numbers." + direction).first()?.attr("href"),
                  let value = URL(string: path, relativeTo: url)?.absoluteURL,
                  value.scheme == "https", value.host == "twojabiblia.pl", value.path.hasPrefix("/szukaj/") else { return nil }
            return value
        }
        return try SearchPage(items: items, previous: pageLink("prev"), next: pageLink("next"))
    }
}
