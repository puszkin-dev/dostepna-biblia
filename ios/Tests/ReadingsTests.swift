import XCTest
import UserNotifications
import UIKit
@testable import DostepnaBiblia

final class ReadingsTests: XCTestCase {
    @MainActor func testTekstBezOdtwarzaczaICytatNaZadanie() throws {
        let value = Reading(name: "Psalm", text: "Psalm\n\nTreść psalmu")
        for mode in [TextScreen.Mode.text, .onDemand] {
            let reader = TextScreen(reading: value, mode: mode)
            reader.loadViewIfNeeded()
            reader.beginAppearanceTransition(true, animated: false)
            reader.endAppearanceTransition()
            reader.view.layoutIfNeeded()
            let text = try XCTUnwrap(reader.view.subviews.compactMap { $0 as? UITextView }.first)
            XCTAssertEqual(text.text, value.text)
            let player = reader.view.subviews.compactMap { $0 as? UIStackView }.first
            if mode == .text {
                XCTAssertNil(player)
                XCTAssertEqual(text.frame.minY, reader.view.safeAreaLayoutGuide.layoutFrame.minY, accuracy: 1)
            } else {
                let actions = try XCTUnwrap(player).arrangedSubviews.filter { !$0.isHidden }
                XCTAssertEqual(actions.compactMap(\.accessibilityLabel), ["Posłuchaj"])
            }
            XCTAssertEqual(SpeechReader.shared.state, .idle)
            reader.beginAppearanceTransition(false, animated: false)
            reader.endAppearanceTransition()
        }
    }

    @MainActor func testWczorajszePrzypomnienieZInnejKartyOtwieraDzisiaj() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0.delegate as? BibleScene }.first)
        let tabs = try XCTUnwrap(scene.window?.rootViewController as? BibleTabs)
        let previousTab = tabs.selectedIndex
        let navigation = try XCTUnwrap(tabs.viewControllers?.first as? UINavigationController)
        let previousStack = navigation.viewControllers
        let today = ReadingDate()
        let url = BibleService.cacheURL
        let original = try? Data(contentsOf: url)
        defer {
            if let original { try? original.write(to: url, options: .atomic) }
            else { try? FileManager.default.removeItem(at: url) }
            navigation.setViewControllers(previousStack, animated: false)
            tabs.selectedIndex = previousTab
        }
        let reading = Reading(name: "\(today.iso) - Cała liturgia", text: today.title + "\n\nPsalm i Ewangelia")
        try JSONEncoder().encode(reading).write(to: url, options: .atomic)
        tabs.selectedIndex = 3
        // Przypomnienie przychodzi już na karcie Wyszukaj, nie w środku animacji jej otwarcia.
        let search = try XCTUnwrap(tabs.selectedViewController)
        for _ in 0..<50 where search.viewIfLoaded?.window == nil || navigation.viewIfLoaded?.window != nil || tabs.transitionCoordinator != nil {
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTAssertNotNil(search.viewIfLoaded?.window)
        XCTAssertNil(navigation.viewIfLoaded?.window)
        let yesterday = try XCTUnwrap(ReadingDate.calendar.date(byAdding: .day, value: -1, to: Date()))
        scene.openDailyLiturgy(deliveredAt: yesterday)
        for _ in 0..<50 where !(navigation.topViewController is TextScreen) || navigation.transitionCoordinator != nil {
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTAssertEqual(tabs.selectedIndex, 0)
        let reader = try XCTUnwrap(navigation.topViewController as? TextScreen)
        reader.loadViewIfNeeded()
        let elements = try XCTUnwrap(reader.view.accessibilityElements as? [UIView])
        XCTAssertEqual(elements.count, 3)
        let heading = try XCTUnwrap(elements.first as? UILabel)
        XCTAssertTrue(heading.accessibilityTraits.contains(.header))
        XCTAssertEqual(heading.text, today.title)
        let player = try XCTUnwrap(elements.dropFirst().first as? UIStackView)
        XCTAssertEqual(player.arrangedSubviews.filter { !$0.isHidden }.compactMap(\.accessibilityLabel), ["Posłuchaj"])
        let text = try XCTUnwrap(elements.last as? UITextView)
        XCTAssertEqual(text.text, "Psalm i Ewangelia")
        XCTAssertEqual(SpeechReader.shared.state, .idle)
        scene.openDailyLiturgy(deliveredAt: yesterday)
        XCTAssertTrue(reader === navigation.topViewController)
    }

    @MainActor func testSystemZastepujeIAnulujeWpisPoUdzieleniuZgody() async throws {
        let center = UNUserNotificationCenter.current()
        let authorization = await center.notificationSettings().authorizationStatus
        try XCTSkipUnless(authorization == .authorized, "Ta próba nie prosi o zgodę za użytkownika.")
        let reminder = LiturgyReminder.shared
        let previous = await reminder.state(), previousMinute = reminder.preferredMinute
        addTeardownBlock { @MainActor in
            reminder.cancel()
            try await reminder.changeTime(to: previousMinute)
            if previous.enabled { try await reminder.enable() }
        }
        try await reminder.enable()
        for value in [13 * 60 + 15, 21 * 60 + 45] {
            try await reminder.changeTime(to: value)
            let requests = await center.pendingNotificationRequests().filter { $0.identifier == LiturgyReminder.identifier }
            XCTAssertEqual(requests.count, 1)
            let trigger = try XCTUnwrap(requests.first?.trigger as? UNCalendarNotificationTrigger)
            XCTAssertEqual(trigger.dateComponents.hour, value / 60)
            XCTAssertEqual(trigger.dateComponents.minute, value % 60)
        }
        reminder.cancel()
        let state = await reminder.state()
        XCTAssertFalse(state.enabled)
    }

    @MainActor func testJednoLokalnePrzypomnienieNaKazdaGodzine() throws {
        for value in [0, 7 * 60 + 30, 12 * 60, 1439] {
            let request = try LiturgyReminder.request(for: value)
            let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
            XCTAssertEqual(request.identifier, LiturgyReminder.identifier)
            XCTAssertTrue(trigger.repeats)
            XCTAssertEqual(trigger.dateComponents, DateComponents(hour: value / 60, minute: value % 60))
            XCTAssertNotNil(trigger.nextTriggerDate())
            XCTAssertEqual(request.content.title, "Liturgia na dziś")
        }
        XCTAssertThrowsError(try LiturgyReminder.request(for: -1))
        XCTAssertThrowsError(try LiturgyReminder.request(for: 1440))
    }

    @MainActor func testPrzypomnienieNiePokazujeWczorajAniSamegoPsalmu() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let now = Date()
        let today = ReadingDate(now)
        let yesterday = ReadingDate(try XCTUnwrap(ReadingDate.calendar.date(byAdding: .day, value: -1, to: now)))
        XCTAssertNil(BibleService.cached(for: today, at: url))
        for (day, part) in [(yesterday, Part.all), (today, .psalm), (today, .all)] {
            let value = Reading(name: "\(day.iso) - \(part.rawValue)", text: "Czytania")
            try JSONEncoder().encode(value).write(to: url)
            XCTAssertEqual(BibleService.cached(for: today, at: url), day == today && part == .all ? value : nil)
        }
        try Data([0xff]).write(to: url)
        XCTAssertNil(BibleService.cached(for: today, at: url))
    }

    @MainActor func testSpoznioneSluchaniePoZmianieKartyLubWyboru() async {
        final class Form: FormScreen {
            var finished: (() -> Void)?
            override func refresh() { finished?() }
        }
        for scenario in ["bez zmiany", "inna karta", "inny rozdział"] {
            let form = Form()
            let done = expectation(description: scenario)
            form.finished = { done.fulfill() }
            form.loadReading(.listen, message: "Pobieranie") {
                Reading(name: "Rozdział", text: "Tekst")
            }
            // Odpowiedź pobrania przyjdzie dopiero po oddaniu głównego wątku.
            if scenario == "inna karta" { form.viewWillDisappear(false) }
            if scenario == "inny rozdział" { form.clearResult() }
            await fulfillment(of: [done], timeout: 3)
            XCTAssertEqual(form.reading?.name, scenario == "bez zmiany" ? "Rozdział" : nil)
        }
    }

    @MainActor func testUplywCzasuWTrakciePobierania() async throws {
        final class Form: FormScreen {
            var finished: (() -> Void)?
            var opened: TextScreen.Mode?
            override func openReading(_ mode: TextScreen.Mode) { opened = mode }
            override func refresh() { finished?() }
        }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let form = Form()
        window.rootViewController = UINavigationController(rootViewController: form)
        window.isHidden = false
        window.layoutIfNeeded()
        XCTAssertNotNil(form.view.window)
        let timer = SleepTimer.shared
        defer { window.isHidden = true; timer.set(nil) }
        let done = expectation(description: "Wygaśnięcie podczas pobrania")
        form.finished = { done.fulfill() }
        timer.set(1)
        form.loadReading(.listen, message: "Pobieranie") {
            timer.expireIfNeeded(now: .now.advanced(by: .seconds(61)))
            return Reading(name: "Psalm", text: "Tekst")
        }
        await fulfillment(of: [done], timeout: 3)
        XCTAssertEqual(form.reading?.name, "Psalm")
        XCTAssertEqual(form.opened, .onDemand)
        XCTAssertNil(timer.minutes)
    }

    @MainActor func testWyborCzasuPodczasPobierania() async throws {
        final class Form: FormScreen {
            var opened: TextScreen.Mode?
            override func configure() { addSleepTimer() }
            override func openReading(_ mode: TextScreen.Mode) { opened = mode }
        }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let form = Form()
        window.rootViewController = UINavigationController(rootViewController: form)
        window.isHidden = false
        let timer = SleepTimer.shared
        defer { window.isHidden = true; timer.set(nil) }
        let sheet = SleepTimerScreen()
        window.layoutIfNeeded()
        XCTAssertNotNil(form.view.window)
        let button = try XCTUnwrap(form.fields.arrangedSubviews.first { $0.accessibilityIdentifier == "wylacznik" } as? UIButton)
        form.loadReading(.listen, message: "Pobieranie") {
            Reading(name: "Psalm", text: "Tekst")
        }
        XCTAssertTrue(button.isEnabled)
        form.present(sheet, animated: false)
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertTrue(form.busy)
        XCTAssertNil(form.opened)
        timer.set(1)
        timer.expireIfNeeded(now: .now.advanced(by: .seconds(61)))
        sheet.dismiss(animated: false)
        for _ in 0..<30 where form.busy { try await Task.sleep(nanoseconds: 100_000_000) }
        XCTAssertFalse(form.busy)
        XCTAssertEqual(form.opened, .onDemand)
    }

    func testPlikTXT() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let value = Reading(name: "Rozdział 1/2", text: "Miłość\n\nŹródło: TwojaBiblia.pl")
        let file = try value.writeTXT(in: directory)
        XCTAssertEqual(file.lastPathComponent, "Rozdział 1-2.txt")
        XCTAssertEqual(try Data(contentsOf: file), Data(value.text.utf8))
        XCTAssertThrowsError(try value.writeTXT(in: file))
    }

    func testBrakSieciPonowienieIPotemOdczytBezSieci() async throws {
        let day = ReadingDate()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let offline = BibleService { _ in throw URLError(.notConnectedToInternet) }
        do {
            _ = try await offline.reminderReading(for: day, at: url)
            XCTFail("Brak sieci i zapisu musi pozwolić użytkownikowi ponowić próbę.")
        } catch { XCTAssertEqual((error as? URLError)?.code, .notConnectedToInternet) }
        let online = BibleService { address in
            if address.path.contains("wp-json") {
                let path = day.iso.replacingOccurrences(of: "-", with: "/")
                return try JSONSerialization.data(withJSONObject: [String(day.day): ["url": "https://twojabiblia.pl/czytanie/\(path)/tekst/"]])
            }
            return Data("<div itemprop='text'><p>PSALM</p><p>Psalm</p><p>EWANGELIA</p><p>Słowo</p></div>".utf8)
        }
        let value = try await online.reminderReading(for: day, at: url)
        let fromDisk = try await offline.reminderReading(for: day, at: url)
        XCTAssertEqual(fromDisk, value)
        XCTAssertTrue(fromDisk.text.hasPrefix(day.title))
    }

    @MainActor func testSuwakBezMenu() {
        let field = ChoiceSlider("Część liturgii")
        let parts = Part.allCases.map(\.rawValue)
        var selections: [Int] = []
        field.onSelect = { selections.append($0) }
        field.show(parts, index: 0)
        field.accessibilityDecrement()
        field.accessibilityIncrement()
        XCTAssertEqual(field.accessibilityValue, "Pierwsze czytanie")
        field.accessibilityDecrement()
        XCTAssertEqual(selections, [1, 0])
        field.show(parts, index: parts.count - 1)
        field.accessibilityIncrement()
        XCTAssertEqual(field.accessibilityValue, "Ewangelia")
        field.show([], index: 4)
        XCTAssertFalse(field.isEnabled)
        XCTAssertEqual(field.accessibilityValue, "Brak")
    }
    func testKalendarz() {
        var date = ReadingDate()
        date.year = 2024
        date.month = 2
        date.day = 31
        date.clampDay()
        XCTAssertEqual(date.iso, "2024-02-29")
        date.year = 2025
        date.clampDay()
        XCTAssertEqual(date.day, 28)
        date.month = 12
        XCTAssertEqual(date.lastDay, 31)
    }

    func testCzesci() throws {
        let text = "I CZYTANIE (Rdz)\nTreść\nPSALM\nRefren\nMSZA W CZASIE DNIA\nPSALM RESPONSORYJNY\nDrugi refren\nEWANGELIA\nTekst"
        XCTAssertEqual(try BibleService.select(text, .all), text)
        XCTAssertEqual(try BibleService.select(text, .psalm), "PSALM\nRefren\n\nPSALM RESPONSORYJNY\nDrugi refren")
        XCTAssertThrowsError(try BibleService.select(text, .second))
    }

    func testBrakCzytanWielkiejSoboty() async throws {
        for (year, month, day) in [(2025, 4, 19), (2026, 4, 4), (2027, 3, 27), (2029, 3, 31)] {
            var date = ReadingDate()
            date.year = year
            date.month = month
            date.day = day
            XCTAssertTrue(date.isHolySaturday)
            let note = try await BibleService { _ in Data("{}".utf8) }.liturgy(date, .all)
            XCTAssertTrue(note.text.contains("nie udostępnia na tę datę"))
            date.day -= 1
            XCTAssertFalse(date.isHolySaturday)
        }
    }

    func testZachowaniePasterkiIAtrybucja() async throws {
        var date = ReadingDate()
        date.year = 2026
        date.month = 12
        date.day = 25
        for complete in [false, true] {
            let service = BibleService { url in
                if url.host == "liturgia.wiara.pl" {
                    XCTAssertFalse(complete, "Nie pobieraj ponownie Mszy obecnych w źródle.")
                    throw URLError(.notConnectedToInternet)
                }
                if url.path.contains("wp-json") {
                    return Data(#"{"25":{"url":"https://twojabiblia.pl/czytanie/2026/12/25/test/"}}"#.utf8)
                }
                let masses = complete ? ["MSZA W NOCY", "MSZA O ŚWICIE", "MSZA W DZIEŃ"] : ["MSZA W NOCY"]
                let blocks = masses.map { "<p>\($0)</p><p>PSALM</p><p>Refren</p><p>EWANGELIA</p><p>Słowo</p>" }
                return Data(("<div itemprop='text'>" + blocks.joined() + "</div>").utf8)
            }
            let result = try await service.liturgy(date, .all)
            XCTAssertTrue(result.text.contains("MSZA W NOCY"))
            XCTAssertFalse(result.text.contains("Źródło dodatkowych"))
            XCTAssertEqual(result.text.contains("Nie udało się pobrać"), !complete)
        }
    }

    func testBrakJednejMszyNieKasujePozostalych() async throws {
        var date = ReadingDate()
        date.year = 2026
        date.month = 12
        date.day = 25
        let service = BibleService { url in
            let html: String
            switch url.host {
            case "twojabiblia.pl" where url.path.contains("wp-json"):
                html = #"{"25":{"url":"https://twojabiblia.pl/czytanie/2026/12/25/test/"}}"#
            case "twojabiblia.pl":
                html = "<div itemprop='text'><p>MSZA W NOCY (PASTERKA)</p><p>PSALM</p><p>EWANGELIA (Łk)</p><p>Noc</p></div>"
            case "liturgia.wiara.pl" where url.fragment == nil:
                html = """
                <a href="https://example.org/9#Par9">Lekcjonarz - Msza o świcie</a>
                <a href="/kalendarz/67b53.Czytania-mszalne/2026-12-25/8#Par11">Lekcjonarz - Msza w dzień</a>
                """
            case "liturgia.wiara.pl" where url.fragment == "Par11":
                html = """
                <div class="txt__rich-area"><p><a name="Par11">Tytuł</a></p><p>PSALM</p>
                <p class="block-title">EWANGELIA</p><p class="bible-verse">J 1</p><p>Dzień</p></div>
                """
            default:
                XCTFail("Nieoczekiwane żądanie: \(url)")
                throw URLError(.badURL)
            }
            return Data(html.utf8)
        }
        let result = try await service.liturgy(date, .gospel)
        XCTAssertTrue(result.text.contains("MSZA W DZIEŃ\n\nEWANGELIA (J 1)"))
        XCTAssertTrue(result.text.contains("MSZA W NOCY (PASTERKA)"))
        XCTAssertTrue(result.text.contains("Nie udało się pobrać: Msza o świcie."))
        XCTAssertTrue(result.text.contains("Źródło dodatkowych czytań (Msza w dzień)"))
    }

    func testTekstLektoraNieZmieniaRozdzialu() async throws {
        let html = """
        <p data-chapter="1"><span class="num">1</span> Było 40 dni.</p>
        <p data-chapter="1"><span class="num">2</span> Również 12 osób.</p>
        """
        let reading = try await BibleService { _ in Data(html.utf8) }.chapter(Book.all[0], 1)
        let spoken = reading.speechText(readVerseNumbers: false)
        XCTAssertTrue(reading.text.contains("1 Było 40 dni."))
        XCTAssertTrue(reading.text.contains("2 Również 12 osób."))
        XCTAssertFalse(spoken.contains("1 Było") || spoken.contains("2 Również"))
        XCTAssertTrue(spoken.contains("40 dni.") && spoken.contains("12 osób."))
        XCTAssertEqual(reading.speechText(readVerseNumbers: true), reading.text)
        XCTAssertEqual(reading.verses.map(\.number), [1, 2])
        let saved = ReadingBookmark(id: UUID(), title: reading.name, parts: [spoken], voice: "głos", model: ElevenNetwork.model, chapter: reading)
        let restored = try JSONDecoder().decode(ReadingBookmark.self, from: JSONEncoder().encode(saved))
        XCTAssertEqual(restored.chapter, reading)
        let older = #"{"id":"87F759C2-B46A-4CD6-B945-458A89EC0E9F","title":"Psalm","parts":["40 dni"],"voice":"głos","model":"eleven_v4"}"#
        XCTAssertNil(try JSONDecoder().decode(ReadingBookmark.self, from: Data(older.utf8)).chapter)
        let liturgy = Reading(name: "Psalm", text: "1 PSALM\n40 dni")
        XCTAssertEqual(liturgy.speechText(readVerseNumbers: false), liturgy.text)
    }

    func testWznowienieStarejListyNiePrzesylaFrazy() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let session = directory.appendingPathComponent("sesja.json")
        for title in ["Psalm", "Wyniki wyszukiwania - strona 1", "Wyniki wyszukiwania - strona 12", "Mt 26"] {
            let book = ReadingBookmark(id: UUID(), title: title, parts: ["Tekst"], voice: "głos", model: ElevenNetwork.model)
            try JSONEncoder().encode(book).write(to: session)
            let restored = ReadingBookmark.load(from: directory)?.0.title
            XCTAssertEqual(restored, ["Psalm", "Mt 26"].contains(title) ? title : nil)
        }
    }

    func testKatalog() {
        XCTAssertEqual(Book.all.count, 73)
        XCTAssertEqual(Set(Book.all.map(\.code)).count, 73)
        XCTAssertEqual(Book.all.filter(\.newTestament).count, 27)
    }

    func testRozdzialyIWstep() async throws {
        let book = try XCTUnwrap(Book.all.first { $0.code == "Jud" })
        let html = """
        <div class="chapter-selector"><a>0</a></div>
        <p data-chapter="0" class="A5-KSIEGATYTUL">Tytuł</p><p data-chapter="0">Wstęp</p>
        <p data-chapter="0" class="A5-KSIEGATYTUL">Tytuł</p><p data-chapter="0">Werset<span class="footnote-trigger"><span>szum</span></span>.</p>
        """
        let service = BibleService { _ in Data(html.utf8) }
        let numbers = try await service.chapters(book)
        XCTAssertEqual(numbers, [0, 1])
        let intro = try await service.chapter(book, 0)
        let body = try await service.chapter(book, 1)
        XCTAssertFalse(intro.text.contains("Werset"))
        XCTAssertTrue(body.text.contains("Werset."))
        XCTAssertFalse(body.text.contains("szum"))
    }

    @MainActor func testListaOdJedynkiCalyTekstIPowrot() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        for (code, last, intro) in [("Ne", 13, "Ezd"), ("2-Krl", 25, "1-Krl"), ("2-Krn", 36, "1-Krn"), ("Rt", 4, "")] {
            let book = try XCTUnwrap(Book.all.first { $0.code == code })
            let contents = (1...last).map { "<a>\($0)</a>" }.joined()
            var requests: [Int] = []
            let service = BibleService { url in
                let n = try XCTUnwrap(Int(url.lastPathComponent))
                requests.append(n)
                XCTAssertEqual(url.deletingLastPathComponent().lastPathComponent, n == 0 ? intro : code)
                return Data("""
                <div class="chapter-selector">\(contents)</div>
                <p data-chapter="\(n)"><span class="num">1</span> Tekst \(code) \(n).</p>
                """.utf8)
            }
            let loader = try await BookLoader.open(book, service: service)
            let numbers = loader.numbers
            XCTAssertEqual(numbers, Array((intro.isEmpty ? 1 : 0)...last))
            let first = try await loader.load(1) { _ in }
            XCTAssertTrue(first.validForPlayback)
            var messages: [String] = []
            let whole = try await loader.load(nil) { messages.append($0) }
            XCTAssertEqual(requests, [1] + numbers.filter { $0 != 1 })
            XCTAssertTrue(messages.last?.contains("rozdział \(last) z \(last)") == true)
            XCTAssertEqual(whole.verses.compactMap(\.chapter), Array(1...last))
            XCTAssertEqual(whole.text.contains("Wspólny wstęp"), !intro.isEmpty)
            XCTAssertTrue(whole.text.contains(first.text))
            XCTAssertTrue(whole.text.contains("Tekst \(code) \(last)."))
            let saved = ReadingBookmark(id: UUID(), title: whole.name, parts: [whole.text], voice: "próba",
                                        model: ReadingBookmark.localModel, chapter: whole)
            try JSONEncoder().encode(saved).write(to: directory.appendingPathComponent("sesja.json"))
            XCTAssertEqual(ReadingBookmark.load(from: directory)?.0.original, whole)
            let screen = BibleScreen()
            screen.restore(first, code: code, chapters: numbers, selected: 1)
            let slider = try XCTUnwrap(screen.choices.arrangedSubviews.compactMap { $0 as? UISlider }.last)
            XCTAssertEqual(slider.accessibilityValue, "Rozdział 1")
            slider.accessibilityDecrement()
            if !intro.isEmpty {
                XCTAssertEqual(slider.accessibilityValue, "Wstęp")
                slider.accessibilityDecrement()
            }
            XCTAssertEqual(slider.accessibilityValue, "Całość")
            var invalid = whole
            invalid.origin = .bible(code: code, chapters: numbers, selected: intro.isEmpty ? 0 : last + 1)
            XCTAssertFalse(invalid.validForPlayback)
        }
    }

    func testOznaczeniaWersetowLamentacji() async throws {
        let book = try XCTUnwrap(Book.all.first { $0.code == "Lm" })
        let html = """
        <p data-chapter="1"><span class="num">1</span> Zwykła liczba 30.</p>
        <p data-chapter="1" class="A4tekstBIBLALAMENTACJE2">Bet2  Drugi werset.</p>
        <p data-chapter="1" class="A4tekstBIBLALAMENTACJE">Lamed12  Dwunasty werset.</p>
        """
        let reading = try await BibleService { _ in Data(html.utf8) }.chapter(book, 1)
        XCTAssertEqual(reading.verses.map(\.number), [1, 2, 12])
        XCTAssertEqual(reading.excerpt(try XCTUnwrap(reading.verses.last)), "Dwunasty werset.")
        let spoken = reading.speechText(readVerseNumbers: false)
        XCTAssertFalse(spoken.contains("12"))
        XCTAssertTrue(spoken.contains("Lamed"))
        XCTAssertTrue(spoken.contains("30"))
    }

    @MainActor func testCalyListJedenAdresIDwaFragmenty() async throws {
        let book = try XCTUnwrap(Book.all.first { $0.code == "Jud" })
        let html = """
        <p data-chapter="0" class="A5-KSIEGATYTUL">List</p><p data-chapter="0">Wstęp do listu.</p>
        <p data-chapter="0" class="A5-KSIEGATYTUL">List</p><p data-chapter="0"><span class="num">1</span> Tekst.</p>
        """
        var calls = 0
        let service = BibleService { url in
            calls += 1
            XCTAssertEqual(url.lastPathComponent, "0")
            return Data(html.utf8)
        }
        let loader = BookLoader(book: book, numbers: [0, 1], service: service)
        let result = try await loader.load(nil) { _ in }
        XCTAssertEqual(result.name, "List Judy — całość")
        XCTAssertTrue(result.text.contains("Wstęp do listu."))
        XCTAssertTrue(result.text.contains("Tekst."))
        XCTAssertEqual(result.verses.first?.chapter, 1)
        let intro = try await loader.load(0) { _ in }
        XCTAssertFalse(intro.text.contains("Tekst."))
        XCTAssertEqual(calls, 1)
    }

    @MainActor func testKsiegaPonowienieWersetyIZapis() async throws {
        var requests: [String] = []
        let service = BibleService { url in
            let id = url.lastPathComponent
            requests.append(id)
            if requests == ["0", "1", "2"] { throw URLError(.notConnectedToInternet) }
            return Data("<p data-chapter='\(id)'><span class='num'>1</span> Łódź 40 dni \(id).</p>".utf8)
        }
        let book = try XCTUnwrap(Book.all.first)
        let loader = BookLoader(book: book, numbers: [0, 1, 2], service: service)
        do {
            _ = try await loader.load(nil) { _ in }
            XCTFail("Nie wolno oddać części księgi jako całości.")
        } catch let error as ReaderError { XCTAssertTrue(error.message.contains("rozdział 2 z 2")) }
        var messages = [String]()
        let result = try await loader.load(nil) { messages.append($0) }
        XCTAssertEqual(messages.count, 3)
        XCTAssertEqual(requests, ["0", "1", "2", "2"])
        XCTAssertEqual(result.verses.map(\.label), ["Rozdział 1, werset 1", "Rozdział 2, werset 1"])
        let second = try XCTUnwrap(result.verses.last)
        XCTAssertEqual(result.excerpt(second), "Łódź 40 dni 2.")
        XCTAssertTrue(result.speechText(readVerseNumbers: false).contains("Łódź 40 dni 2."))
        XCTAssertFalse(result.speechText(readVerseNumbers: false).contains("1 Łódź 40 dni 2."))
        let file = try result.writeTXT(in: FileManager.default.temporaryDirectory)
        defer { try? FileManager.default.removeItem(at: file) }
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), result.text)
        XCTAssertEqual(result.text.components(separatedBy: BibleService.source).count, 4)
    }

    @MainActor func testNiepelnaKsiegaIAnulowanie() async throws {
        let book = try XCTUnwrap(Book.all.first)
        let service = BibleService { _ in XCTFail("Nie należy pobierać."); return Data() }
        for numbers in [[], [0], [0, 2], [0, 1, 1], [1, 3], [1, 1], [2, 3], [-1, 0, 1]] {
            let loader = BookLoader(book: book, numbers: numbers, service: service)
            do { _ = try await loader.load(nil) { _ in }; XCTFail("Przyjęto wadliwą listę.") }
            catch { XCTAssertTrue(error is ReaderError) }
        }
        let loader = BookLoader(book: book, numbers: [0, 1], service: service)
        let task = Task { try await loader.load(nil) { _ in } }
        task.cancel()
        do { _ = try await task.value; XCTFail("Zignorowano anulowanie.") }
        catch { XCTAssertTrue(error is CancellationError) }
    }

    @MainActor func testWierszeWersetowMiedzyRozdzialami() throws {
        let verses = [Reading.Verse(number: 1, offset: 0, chapter: 1),
                      Reading.Verse(number: 1, offset: 8, chapter: 2)]
        let value = Reading(name: "List", text: "1 Łódź.\n1 Jesień.", verses: verses)
        let list = VerseList(reading: value)
        for (row, label) in ["Łódź.", "Jesień."].enumerated() {
            let cell = list.tableView(list.tableView, cellForRowAt: IndexPath(row: row, section: 0))
            let content = try XCTUnwrap(cell.contentConfiguration as? UIListContentConfiguration)
            XCTAssertEqual(content.text, "Rozdział \(row + 1), werset 1")
            XCTAssertEqual(content.secondaryText, label)
        }
        XCTAssertEqual(value.excerpt(.init(number: 12, offset: 7)), "")
        XCTAssertEqual(value.excerpt(.init(number: 1, offset: Int.max)), "")
    }

    @MainActor func testNumerRozdzialuPrzedPierwszymWersetem() async throws {
        let book = try XCTUnwrap(Book.all.first { $0.code == "2-Sm" })
        let numbers = Array(1...24)
        let contents = numbers.filter { $0 != 16 }.map { "<a>\($0)</a>" }.joined()
        let html = """
        <div class="chapter-selector">\(contents)</div>
        <p data-chapter="15"><span class="num">37</span> Zakończenie.</p>
        <p data-chapter="15" class="initial"></p>
        <p data-chapter="15" class="inicjal2znaki"><span class="num">16</span>
        <span class="num">1</span> Początek drugiej części. <span class="num">2</span> Dalej.</p>
        """
        var requests: [String] = []
        let service = BibleService { url in
            requests.append(url.lastPathComponent)
            return Data(html.utf8)
        }
        let chapters = try await service.chapters(book)
        XCTAssertEqual(chapters, [0] + numbers)
        let loader = BookLoader(book: book, numbers: chapters, service: service)
        let first = try await loader.load(15) { _ in }
        let second = try await loader.load(16) { _ in }
        XCTAssertEqual(requests, ["1", "15"])
        XCTAssertEqual(first.verses.map(\.number), [37])
        XCTAssertFalse(first.text.contains("Początek"))
        XCTAssertEqual(second.verses.map(\.number), [1, 2])
        XCTAssertFalse(second.text.contains("Zakończenie"))
        XCTAssertTrue(second.speechText(readVerseNumbers: false).contains("Początek drugiej części."))
        let base = try XCTUnwrap(URL(string: "https://twojabiblia.pl/"))
        let ref = try XCTUnwrap(SearchHit.Chapter(href: "/czytaj/2-Sm/15/", base: base))
        let hit = SearchHit(title: "2 Sm", excerpt: "Początek drugiej części.", chapter: ref)
        let candidates = try await service.chaptersForSearch(ref)
        XCTAssertEqual(try hit.matchingChapter(in: candidates).text, second.text)
        XCTAssertEqual(requests, ["1", "15", "15"])
    }

    func testLukaJeremiaszaINieznaneBraki() async throws {
        let book = try XCTUnwrap(Book.all.first { $0.code == "Jer" })
        let numbers = Array(0...52)
        func service(skipping missing: Set<Int>) -> BibleService {
            let list = numbers.filter { !missing.contains($0) }.map { "<a>\($0)</a>" }.joined()
            return BibleService { _ in
                Data("""
                <div class="chapter-selector">\(list)</div>
                <p data-chapter="42"><span class="num">22</span> Zakończenie.</p>
                <p data-chapter="42" class="inicjal2znaki"><span class="num">43</span>
                <span class="num">1</span> Nowy rozdział.</p>
                """.utf8)
            }
        }
        let source = service(skipping: [43])
        let chapters = try await source.chapters(book)
        XCTAssertEqual(chapters, numbers)
        let reading = try await source.chapter(book, 43)
        XCTAssertTrue(reading.text.contains("Nowy rozdział."))
        XCTAssertTrue(reading.text.contains("/Jer/42/"))
        XCTAssertEqual(reading.verses.map(\.number), [1])
        for missing in [[10], [42, 43], [43, 46]] {
            do {
                _ = try await service(skipping: Set(missing)).chapters(book)
                XCTFail("Nieznana luka nie może przejść jako kompletna księga.")
            } catch { XCTAssertTrue(error is ReaderError) }
        }
    }

    func testOstatniRozdzialRodzaju() async throws {
        let book = try XCTUnwrap(Book.all.first)
        let html = """
        <p data-chapter="49">Przed granicą</p>
        <p data-chapter="49" class="inicjal2znaki"><span class="num">5</span><span class="num">0</span></p>
        <p data-chapter="49">Za granicą</p>
        <p data-chapter="49" class="A4WSTEPtekst">26  Ostatni werset. Liczba 110.</p>
        """
        let service = BibleService { _ in Data(html.utf8) }
        let first = try await service.chapter(book, 49), second = try await service.chapter(book, 50)
        XCTAssertFalse(first.text.contains("Za granicą"))
        XCTAssertFalse(second.text.contains("Przed granicą"))
        XCTAssertTrue(second.text.contains("Za granicą"))
        XCTAssertEqual(second.verses.map(\.number), [26])
        XCTAssertTrue(second.speechText(readVerseNumbers: false).contains("Liczba 110."))
        XCTAssertFalse(second.speechText(readVerseNumbers: false).contains("26"))
        let base = try XCTUnwrap(URL(string: "https://twojabiblia.pl/"))
        let ref = try XCTUnwrap(SearchHit.Chapter(href: "/czytaj/Rdz/49", base: base))
        let candidates = try await service.chaptersForSearch(ref)
        let hit = SearchHit(title: "Rodzaju", excerpt: "Za granicą…", chapter: ref)
        XCTAssertEqual(try hit.matchingChapter(in: candidates).name, second.name)
        let missing = SearchHit(title: "Rodzaju", excerpt: "Obcy fragment", chapter: ref)
        XCTAssertThrowsError(try missing.matchingChapter(in: candidates))
    }

    func testBrakiIDaneBledne() async {
        for json in ["[]", "{}", #"{"1":{"url":"https://example.org/czytanie/"}}"#] {
            var date = ReadingDate()
            date.day = 1
            do {
                _ = try await BibleService { _ in Data(json.utf8) }.liturgy(date, .all)
                XCTFail("Zaakceptowano błędny kalendarz.")
            } catch { XCTAssertTrue(error is ReaderError) }
        }
    }
    func testPaginacja() async throws {
        let html = """
        <h2>Wyniki wyszukiwania</h2><a class="search-item"><strong>Odsyłacz</strong><div>Chleb &amp; woda</div></a>
        <a class="next page-numbers" href="/szukaj/2/">Dalej</a><a class="prev page-numbers" href="https://example.org/szukaj/1/">Wstecz</a>
        """
        let service = BibleService { url in
            XCTAssertEqual(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first?.value, "łaska + chleb")
            return Data(html.utf8)
        }
        let page = try await service.search("łaska + chleb")
        XCTAssertEqual(page.items.map(\.text), ["Odsyłacz\nChleb & woda"])
        XCTAssertNil(page.items.first?.chapter)
        XCTAssertNil(page.previous)
        XCTAssertEqual(page.next?.host, "twojabiblia.pl")
    }
    func testOdsylaczeKazdegoTrafienia() async throws {
        let links = ["/czytaj/Mt/10?h=judasz", "https://twojabiblia.pl/czytaj/Mt/26/",
                     "/czytaj/Mt/26/", "/czytaj/1-Kor/0/", "https://example.org/czytaj/J/4",
                     "/czytaj/NieZnam/2", "/czytaj/Mt/-1", "/czytaj/Mt/1/dalej"]
        let html = "<h2>Wyniki wyszukiwania</h2>" + links.enumerated().map { index, link in
            "<a class='search-item' href='\(link)'><strong>Tytuł</strong><div>Trafienie \(index)</div></a>"
        }.joined()
        let items = try await BibleService { _ in Data(html.utf8) }.search("judasz").items
        XCTAssertEqual(items.count, links.count)
        XCTAssertEqual(items.compactMap { $0.chapter?.number }, [10, 26, 26, 0])
        XCTAssertEqual(items.compactMap { $0.chapter?.book.code }, ["Mt", "Mt", "Mt", "1-Kor"])
        XCTAssertNotEqual(items[1].excerpt, items[2].excerpt)
        XCTAssertTrue(items.suffix(4).allSatisfy { $0.chapter == nil })
    }

    func testCytat() async throws {
        let service = BibleService { url in
            XCTAssertTrue(url.absoluteString.hasSuffix("/MA%3D%3D"))
            return Data(#"{"status":"200","body_response":{"book":"Księga","siglum":"<a>Ps 1</a>","content":"Słowo"}}"#.utf8)
        }
        let reading = try await service.quote("Losowo")
        XCTAssertTrue(reading.text.contains("Księga — Ps 1\n\nSłowo"))
    }
}
