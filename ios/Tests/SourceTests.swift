import XCTest
@testable import DostepnaBiblia

/// Próby integracyjne z żywym źródłem; wymagają internetu i dostępnego kalendarza.
final class SourceTests: XCTestCase {
    /// Odtwarzanie kontrolne pobranych wcześniej odpowiedzi bez kolejnych 73 żądań.
    /// Pliki KOD-NUMER.html pozostają w pamięci podręcznej testera, poza paczką aplikacji.
    @MainActor func testPrzykladyKsiagZPamieciPodrecznej() async throws {
        let directory = URL.cachesDirectory.appendingPathComponent("ProbyKsiag", isDirectory: true)
        try XCTSkipUnless(FileManager.default.fileExists(atPath: directory.path),
                          "Brak lokalnych próbek w Library/Caches/ProbyKsiag.")
        let service = BibleService { url in
            let code = url.deletingLastPathComponent().lastPathComponent
            return try Data(contentsOf: directory.appendingPathComponent("\(code)-\(url.lastPathComponent).html"))
        }
        let boundaries = ["Rdz": (49, 33, 26), "2-Sm": (15, 37, 23), "Jer": (42, 22, 13)]
        var checked = 0
        for book in Book.all {
            do {
                let loader = try await BookLoader.open(book, service: service)
                let chapters = loader.numbers
                let first = try await loader.load(1) { _ in }
                XCTAssertTrue(first.validForPlayback, book.code)
                XCTAssertFalse(first.verses.isEmpty, book.code)
                XCTAssertTrue(first.text.contains(book.name + " — rozdział 1"), book.code)
                if book.code == "Lm" { XCTAssertEqual(first.verses.map(\.number), Array(1...22)) }
                if ["Ne", "2-Sm", "2-Krl", "2-Krn"].contains(book.code) {
                    let intro = try await loader.load(0) { _ in }
                    XCTAssertTrue(intro.text.contains("Wspólny wstęp do"))
                    XCTAssertGreaterThan(intro.text.count, 500)
                }
                if let (number, end, nextEnd) = boundaries[book.code] {
                    let before = try await loader.load(number) { _ in }
                    let after = try await loader.load(number + 1) { _ in }
                    XCTAssertEqual(before.verses.last?.number, end, book.code)
                    XCTAssertEqual(after.verses.map(\.number), Array(1...nextEnd), book.code)
                    let start = try XCTUnwrap(after.verses.first)
                    let sample = String(after.excerpt(start).prefix(25))
                    XCTAssertFalse(sample.isEmpty)
                    XCTAssertFalse(before.text.contains(sample), book.code)
                }
                print("Próba księgi \(book.code): pozycji \(chapters.count), wersetów w rozdziale 1: \(first.verses.count).")
                checked += 1
            } catch {
                XCTFail("\(book.code): \(error.localizedDescription)")
            }
        }
        XCTAssertEqual(checked, 73)
    }

    @MainActor func testRozdzialyBezOsobnegoWstepu() async throws {
        let service = BibleService()
        for (code, last) in [("2-Krl", 25), ("2-Krn", 36), ("Ne", 13)] {
            let book = try XCTUnwrap(Book.all.first { $0.code == code })
            let loader = try await BookLoader.open(book, service: service)
            XCTAssertEqual(loader.numbers, Array(0...last))
            let intro = try await loader.load(0) { _ in }
            XCTAssertTrue(intro.text.contains("Wspólny wstęp"), book.code)
            let first = try await loader.load(1) { _ in }
            XCTAssertTrue(first.validForPlayback)
            let result = try await loader.load(last) { _ in }
            XCTAssertTrue(result.validForPlayback)
            XCTAssertFalse(result.verses.isEmpty)
            print("Koniec księgi: \(result.name), \(result.verses.count) wersetów.")
            if code == "Ne" {
                let whole = try await loader.load(nil) { _ in }
                XCTAssertTrue(whole.text.hasPrefix(intro.text))
                XCTAssertTrue(whole.text.hasSuffix(result.text))
                XCTAssertEqual(Set(whole.verses.compactMap(\.chapter)), Set(1...last))
                XCTAssertTrue(whole.validForPlayback)
                print("Nehemiasz: całość z wprowadzeniem i 13 rozdziałami.")
            }
        }
    }

    @MainActor func testCalaKsiegaRuty() async throws {
        let service = BibleService()
        let book = try XCTUnwrap(Book.all.first { $0.code == "Rt" })
        let loader = try await BookLoader.open(book, service: service)
        let chapters = loader.numbers
        XCTAssertEqual(chapters, [0, 1, 2, 3, 4])
        let value = try await loader.load(nil) { _ in }
        XCTAssertEqual(value.name, "Księga Rut — całość")
        XCTAssertEqual(value.verses.filter { $0.number == 1 }.compactMap(\.chapter), [1, 2, 3, 4])
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = try value.writeTXT(in: directory)
        let saved = try String(contentsOf: file, encoding: .utf8)
        XCTAssertEqual(saved, value.text)
        for number in chapters {
            XCTAssertTrue(saved.contains("/Rt/\(number)/"))
            let part = try await loader.load(number) { _ in }
            XCTAssertTrue(saved.contains(part.text))
            XCTAssertTrue(value.speechText(readVerseNumbers: false).contains(part.speechText(readVerseNumbers: false)))
        }
    }

    func testWszystkieCzesciLiturgii() async throws {
        var date = ReadingDate()
        date.year = 2026
        date.month = 11
        date.day = 29
        let whole = try await BibleService().liturgy(date, .all)
        for part in Part.allCases where part != .all {
            let section = try BibleService.select(whole.text, part)
            XCTAssertFalse(section.isEmpty, part.rawValue)
        }
    }

    func testSwietaNaZywychDanych() async throws {
        var date = ReadingDate()
        date.year = 2026
        let service = BibleService()
        for (month, day, part, wanted, unwanted) in [
            (12, 25, Part.gospel, ["MSZA W NOCY", "MSZA O ŚWICIE", "MSZA W DZIEŃ", "liturgia.wiara.pl"], ["kliknij TUTAJ", "PIERWSZE CZYTANIE"]),
            (12, 25, .all, ["MSZA W NOCY", "MSZA O ŚWICIE", "MSZA W DZIEŃ"], ["kliknij TUTAJ", "W wigilię uroczystości"]),
            (6, 24, .all, ["EWANGELIA"], ["kliknij TUTAJ"]),
            (8, 15, .all, ["EWANGELIA"], ["kliknij TUTAJ"]),
            (4, 4, .second, ["W Wielką Sobotę", "DRUGIE CZYTANIE"], ["TRZECIE CZYTANIE", "PSALM RESPONSORYJNY"]),
            (4, 4, .psalm, ["1 PSALM", "2 PSALM"], ["ÓSME CZYTANIE", "EWANGELIA"]),
            (6, 29, .all, ["Mszy wotywnej"], ["kliknij TUTAJ"]),
            (5, 24, .all, ["EWANGELIA"], ["kliknij TUTAJ"])
        ] {
            date.month = month
            date.day = day
            let result = try await service.liturgy(date, part)
            for needle in wanted { XCTAssertTrue(result.text.contains(needle), "\(date.iso): brak \(needle)") }
            for needle in unwanted { XCTAssertFalse(result.text.contains(needle), "\(date.iso): \(needle)") }
            if part == .gospel {
                let headings = result.text.components(separatedBy: .newlines).filter { $0.hasPrefix("EWANGELIA") }
                XCTAssertEqual(headings.count, 4, headings.joined(separator: "; "))
                for reference in ["Łk 2, 1-14", "Łk 2, 15-20", "J 1, 1-18", "J 1, 1-5. 9-14"] {
                    XCTAssertTrue(headings.contains { $0.contains(reference) }, headings.joined(separator: "; "))
                }
            }
        }
    }

    func testWstepJanaIOstatniRozdzialRodzaju() async throws {
        let service = BibleService()
        let john = try XCTUnwrap(Book.all.first { $0.code == "3-J" })
        let intro = try await service.chapter(john, 0)
        XCTAssertTrue(intro.text.contains("Wspólny wstęp"))
        let genesis = try XCTUnwrap(Book.all.first)
        let final = try await service.chapter(genesis, 50)
        XCTAssertTrue(final.text.contains("/Rdz/49/"))
        XCTAssertEqual(final.verses.prefix(7).map(\.number), Array(1...7))
        XCTAssertGreaterThan(final.text.count, 1000)
    }

    func testKategorieCytatow() async throws {
        let service = BibleService()
        for category in BibleService.categories {
            let quote = try await service.quote(category)
            XCTAssertTrue(quote.text.contains(" — "), category)
        }
    }

    func testStronyIPustaFraza() async throws {
        let service = BibleService()
        let page = try await service.search("chleb")
        XCTAssertFalse(page.items.isEmpty)
        let next = try XCTUnwrap(page.next)
        let second = try await service.search("chleb", page: next)
        XCTAssertNotEqual(page.items, second.items)
        XCTAssertNotNil(second.previous)
        let empty = try await service.search("nieistniejaceslowobibliatest")
        XCTAssertTrue(empty.items.isEmpty)
    }
}
