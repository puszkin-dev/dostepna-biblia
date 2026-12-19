import XCTest

@MainActor
final class VisualTests: XCTestCase {
    private var app: XCUIApplication!
    override func setUpWithError() throws {
        continueAfterFailure = false
        #if compiler(>=6.4)
        if #available(iOS 27.0, *), XCUIDevice.shared.voiceOverService.isEnabled {
            try XCUIDevice.shared.voiceOverService.disable()
            addTeardownBlock { @MainActor in try XCUIDevice.shared.voiceOverService.enable() }
        }
        #endif
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(pl)", "-AppleLocale", "pl_PL"]
        app.launch()
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testWylacznikPrzyDuzymTekscie() throws {
        let control = app.buttons["wylacznik"]
        reveal(control)
        capture("Liturgia i czas")
        control.tap()
        let duration = app.sliders["Wstrzymaj odtwarzanie po"]
        XCTAssertTrue(duration.waitForExistence(timeout: 5))
        capture("Czas odczytu")
        let custom = app.textFields["Wpisz własną liczbę minut"]
        XCTAssertTrue(custom.exists)
        custom.tap()
        custom.typeText("7")
        capture("Wpisywanie czasu")
        let toggle = app.switches["Odliczanie"]
        toggle.tap()
        capture("Własne minuty")
        let reset = app.buttons["Ustaw od nowa"]
        XCTAssertTrue(reset.exists)
        reset.tap()
        app.swipeUp()
        capture("Zmiana czasu")
        app.buttons["Zamknij"].tap()
        XCTAssertTrue(control.label.contains("do "))
    }

    private func reveal(_ element: XCUIElement) {
        let scroll = app.scrollViews.firstMatch
        for _ in 0..<12 {
            let previous = element.frame
            let frame = scroll.frame
            if frame.contains(previous) || (previous.height > frame.height && frame.contains(previous.centerPoint)) { return }
            let distance = previous.midY - frame.midY
            let speed: XCUIGestureVelocity = abs(distance) > frame.height * 1.4 ? .default : .slow
            if distance < 0 { scroll.swipeDown(velocity: speed) } else { scroll.swipeUp(velocity: speed) }
            if previous == element.frame { break }
        }
    }

    private func openSettings() {
        let banner = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            .descendants(matching: .any)["NotificationShortLookView"]
        if banner.exists {
            let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: banner)
            XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 15), .completed)
        }
        app.buttons["Wielkość tekstu Biblii"].tap()
        XCTAssertTrue(app.sliders["Wielkość tekstu Biblii"].waitForExistence(timeout: 5))
    }

    func testPrzypomnieniePrzyDuzymTekscie() throws {
        app.terminate()
        let previous = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = previous }
        XCUIDevice.shared.appearance = .dark
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.tabBars.buttons["Ustawienia"].tap()
        let entry = app.buttons["Przypomnienie o liturgii"]
        reveal(entry)
        entry.tap()
        let toggle = app.switches["Codzienne przypomnienie o liturgii"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        capture("Przypomnienie — duży tekst")
        let minute = app.sliders["Minuta"]
        let scroll = app.scrollViews.firstMatch
        for _ in 0..<8 where !minute.isHittable {
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: 0.80))
            let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: 0.44))
            start.press(forDuration: 0.08, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        XCTAssertTrue(minute.isHittable)
        capture("Godzina i minuta — duży tekst")
        try app.performAccessibilityAudit(for: [.contrast, .dynamicType, .textClipped])
    }

    private func landscape() {
        XCUIDevice.shared.orientation = .landscapeLeft
        let window = app.windows.firstMatch
        let rotated = expectation(for: NSPredicate { _, _ in window.frame.width > window.frame.height }, evaluatedWith: window)
        wait(for: [rotated], timeout: 8)
    }

    func testElevenDuzeLitery() throws {
        app.terminate()
        let original = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = original }
        XCUIDevice.shared.appearance = .dark
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL", "-silnikEleven", "YES"]
        app.launch()
        app.tabBars.buttons["Ustawienia"].tap()
        XCTAssertEqual(app.sliders["Silnik mowy"].value as? String, "Eleven Labs — naturalne głosy neuronowe")
        capture("Eleven-duze-litery")
        let field = app.secureTextFields["Klucz API Eleven Labs"]
        reveal(field)
        XCTAssertTrue(field.isHittable)
        capture("Eleven-duze-pole")
        try app.performAccessibilityAudit(for: [.contrast, .dynamicType, .textClipped])
    }

    func testNoweOpcjePrzyDuzymTekscie() throws {
        app.terminate()
        let previous = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = previous }
        XCUIDevice.shared.appearance = .dark
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL", "-silnikEleven", "NO"]
        app.launch()
        for tab in ["Liturgia", "Czytaj Biblię"] {
            app.tabBars.buttons[tab].tap()
            let listen = app.buttons["Posłuchaj"]
            reveal(listen)
            XCTAssertTrue(listen.isHittable)
            XCTAssertGreaterThanOrEqual(listen.frame.height, 44)
            capture("Duży tekst — " + tab)
        }
        app.tabBars.buttons["Ustawienia"].tap()
        let numbers = app.switches["Odczytuj numery wersetów"]
        reveal(numbers)
        XCTAssertTrue(numbers.isHittable)
        XCTAssertTrue(app.scrollViews.firstMatch.frame.contains(numbers.frame))
        capture("Duży tekst — numery wersetów")
        try app.performAccessibilityAudit(for: [.contrast, .dynamicType, .textClipped])
    }

    func testWynikiPrzyDuzymTekscie() throws {
        let previous = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = previous }
        app.terminate()
        XCUIDevice.shared.appearance = .dark
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.tabBars.buttons["Wyszukaj"].tap()
        let field = app.textFields["Słowa kluczowe"]
        field.tap()
        field.typeText("judasz\n")
        let read = app.buttons["wynik-1-czytaj"]
        let listen = app.buttons["wynik-1-sluchaj"]
        XCTAssertTrue(read.waitForExistence(timeout: 35), app.debugDescription)
        // Pokaż obie akcje w obszarze między paskami, nie urywaj zrzutu w połowie przycisku.
        let screen = app.windows.firstMatch
        let top = app.navigationBars.firstMatch.frame.maxY
        let bottom = app.tabBars.firstMatch.frame.minY
        let center = (top + bottom) / 2
        for _ in 0..<8 {
            let distance = (read.frame.minY + listen.frame.maxY) / 2 - center
            if abs(distance) < 30 { break }
            let delta = max(-0.3, min(0.3, distance / screen.frame.height))
            let start = screen.coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: 0.55))
            let end = screen.coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: 0.55 - delta))
            start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTAssertGreaterThanOrEqual(read.frame.minY, top)
        XCTAssertLessThanOrEqual(listen.frame.maxY, bottom)
        XCTAssertGreaterThanOrEqual(listen.frame.minY, read.frame.maxY)
        XCTAssertGreaterThanOrEqual(read.frame.height, 44)
        XCTAssertGreaterThanOrEqual(listen.frame.height, 44)
        capture("Duży tekst — akcje trafienia")
        try app.performAccessibilityAudit(for: [.contrast, .dynamicType, .textClipped]) { issue in
            print("Wyniki przy dużym tekście: \(issue.compactDescription); \(issue.element?.debugDescription ?? "brak elementu")")
            return false
        }
    }

    func testEkranyFormularzy() throws {
        capture("01-liturgia")
        openSettings()
        let size = app.sliders["Wielkość tekstu Biblii"]
        XCTAssertTrue(size.exists)
        capture("02-ustawienia")
        app.navigationBars.buttons.firstMatch.tap()
        for (index, tab) in ["Czytaj Biblię", "Losuj cytat", "Wyszukaj"].enumerated() {
            app.tabBars.buttons[tab].tap()
            capture("0\(index + 3)-\(tab)")
        }
        app.scrollViews.buttons["Szukaj"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 6))
        capture("06-pusta-fraza")
        app.alerts.buttons["OK"].tap()
    }

    func testWersetyIZapamietanaCzcionka() throws {
        openSettings()
        let size = app.sliders["Wielkość tekstu Biblii"]
        let original = size.value as? String
        defer {
            app.terminate()
            app.launch()
            openSettings()
            if let original, let i = ["Mniejszy", "Standardowy", "Większy", "Duży", "Bardzo duży"].firstIndex(of: original) {
                size.adjust(toNormalizedSliderPosition: CGFloat(i) / 4)
            }
        }
        size.adjust(toNormalizedSliderPosition: 1)
        XCTAssertEqual(size.value as? String, "Bardzo duży")
        app.terminate()
        app.launch()
        openSettings()
        XCTAssertEqual(size.value as? String, "Bardzo duży")
        capture("07-ustawienia-powiekszone")
        app.buttons["Przywróć domyślny rozmiar"].tap()
        XCTAssertEqual(size.value as? String, "Standardowy")
        size.adjust(toNormalizedSliderPosition: 1)
        app.navigationBars.buttons.firstMatch.tap()
        app.tabBars.buttons["Czytaj Biblię"].tap()
        let chapters = app.sliders["Wybierz rozdział"]
        expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: chapters)
        waitForExpectations(timeout: 30)
        reveal(chapters)
        chapters.adjust(toNormalizedSliderPosition: 1)
        XCTAssertEqual(chapters.value as? String, "Rozdział 50")
        reveal(app.buttons["Czytaj"])
        app.buttons["Czytaj"].tap()
        let reader = app.textViews["tekstWyniku"]
        XCTAssertTrue(reader.waitForExistence(timeout: 35), app.debugDescription)
        capture("08-rozdzial")
        app.buttons["Przejdź do wersetu"].tap()
        XCTAssertTrue(app.tables.cells.firstMatch.waitForExistence(timeout: 8))
        capture("09-wersety")
        app.tables.cells.element(boundBy: 1).tap()
        XCTAssertTrue(reader.exists)
        landscape()
        defer { XCUIDevice.shared.orientation = .portrait }
        capture("10-poziomo")
    }

    func testDuzeLiteryIMalyEkran() throws {
        capture("11-glowny-rozmiar-systemowy")
        if app.sliders["Wybierz miesiąc"].exists {
            XCTAssertEqual(app.pickerWheels.count, 0)
            XCTAssertTrue(app.sliders["Wybierz dzień"].exists)
            XCTAssertTrue(app.sliders["Wybierz rok"].exists)
        }
        openSettings()
        capture("12-ustawienia-rozmiar-systemowy")
        try app.performAccessibilityAudit(for: [.contrast, .dynamicType, .textClipped])
        landscape()
        defer { XCUIDevice.shared.orientation = .portrait }
        capture("13-ustawienia-poziomo")
    }

    func testStronaPomocyZUstawien() throws {
        try sprawdzStrone("Pomoc i kontakt")
    }

    func testPolitykaPrywatnosciZUstawien() throws {
        try sprawdzStrone("Polityka prywatności")
    }

    private func sprawdzStrone(_ title: String) throws {
        app.tabBars.buttons["Ustawienia"].tap()
        let link = app.links[title]
        reveal(link)
        link.tap()
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 12))
        let target = safari.webViews.descendants(matching: .any).matching(NSPredicate(format: "label == %@", title)).firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 20))
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) {
            let voice = XCUIDevice.shared.voiceOverService
            try voice.enable()
            defer { try? voice.disable() }
            target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            XCTAssertTrue(try voice.currentSpeech().utterance.localizedCaseInsensitiveContains(title))
        }
        #endif
    }

    func testNoweUstawieniaIAutorzy() throws {
        app.tabBars.buttons["Ustawienia"].tap()
        capture("14-synteza")
        try app.performAccessibilityAudit(for: [.contrast, .dynamicType, .textClipped])
        let about = app.buttons["Autorzy i źródła"]
        reveal(about)
        about.tap()
        let designer = app.staticTexts["Projektant wersji iOS: Mieczysław Bąk"]
        XCTAssertTrue(designer.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Pomysłodawca i autor wersji Windows: Grzegorz Przystupa"].exists)
        let bundle = Bundle(for: VisualTests.self)
        let version = try XCTUnwrap(bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        let build = try XCTUnwrap(bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String)
        XCTAssertTrue(app.staticTexts["Wersja \(version), kompilacja \(build)"].exists)
        reveal(designer)
        capture("15-autorzy")
        try app.performAccessibilityAudit(for: [.contrast, .dynamicType, .textClipped])
        let link = app.descendants(matching: .any).matching(identifier: "Kod źródłowy oryginalnej wersji Windows na GitHubie").firstMatch
        reveal(link)
        link.tap()
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10) || app.state == .runningBackgroundSuspended)
        let browsers = ["com.apple.mobilesafari", "com.google.chrome.ios", "org.mozilla.ios.Firefox", "com.microsoft.msedge"]
        if let browser = browsers.map({ XCUIApplication(bundleIdentifier: $0) }).first(where: { $0.state == .runningForeground }) {
            let repository = browser.descendants(matching: .any).matching(NSPredicate(
                format: "label CONTAINS[c] %@ OR value CONTAINS[c] %@",
                "puszkin-dev/dostepna-biblia", "puszkin-dev/dostepna-biblia")).firstMatch
            XCTAssertTrue(repository.waitForExistence(timeout: 15), "Przeglądarka nie potwierdziła strony repozytorium.")
        } else {
            XCTFail("Nie potwierdzono otwarcia w systemowej przeglądarce.")
        }
        app.activate()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.tabBars.buttons["Ustawienia"].isSelected)
    }

    func testWygladCzytnikaPodczasMowy() throws {
        app.terminate()
        app.launchArguments += ["-silnikEleven", "NO"]
        app.launch()
        let read = app.buttons["Czytaj"]
        reveal(read)
        read.tap()
        let text = app.textViews["tekstWyniku"]
        XCTAssertTrue(text.waitForExistence(timeout: 35))
        capture("Tekst bez sterowania")
        XCTAssertFalse(app.buttons["Posłuchaj"].exists)
        XCTAssertFalse(app.buttons["Wyłącznik czasowy"].exists)
        let readingTop = text.frame.minY
        try app.performAccessibilityAudit(for: [.contrast, .dynamicType, .textClipped])
        app.navigationBars.buttons.firstMatch.tap()
        let listen = app.buttons["Posłuchaj"]
        listen.tap()
        let pause = app.buttons["Wstrzymaj czytanie"]
        XCTAssertTrue(pause.waitForExistence(timeout: 8))
        capture("16-mowa-w-czytniku")
        XCTAssertLessThan(readingTop, text.frame.minY)
        XCTAssertGreaterThanOrEqual(text.frame.height, 44)
        XCTAssertLessThanOrEqual(pause.frame.maxY, text.frame.minY)
        XCTAssertTrue(app.buttons["Zatrzymaj czytanie"].isHittable)
        try app.performAccessibilityAudit(for: [.contrast, .dynamicType, .textClipped])
        app.buttons["Zatrzymaj czytanie"].tap()
    }

    func testAktualneEkranyPublikacji() throws {
        // Nie pokazujemy na karcie sklepu głosów ani danych prywatnego konta.
        app.terminate()
        app.launchArguments += ["-silnikEleven", "NO"]
        app.launch()
        func screen(_ name: String) {
            let banner = XCUIApplication(bundleIdentifier: "com.apple.springboard")
                .descendants(matching: .any)["NotificationShortLookView"]
            if banner.exists {
                let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: banner)
                XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 20), .completed)
            }
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
        }
        XCTAssertTrue(app.buttons["Posłuchaj"].waitForExistence(timeout: 10))
        screen("01-liturgia")
        app.buttons["wylacznik"].tap()
        XCTAssertTrue(app.sliders["Wstrzymaj odtwarzanie po"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.textFields["Wpisz własną liczbę minut"].exists)
        screen("07-wylacznik")
        app.buttons["Zamknij"].tap()
        app.tabBars.buttons["Czytaj Biblię"].tap()
        let chapters = app.sliders["Wybierz rozdział"]
        expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: chapters)
        waitForExpectations(timeout: 35)
        chapters.adjust(toNormalizedSliderPosition: 1)
        // Na fizycznym iPhonie pierwszy ruch automatu czasem kończy się o krok za wcześnie.
        if chapters.value as? String == "Rozdział 49" {
            chapters.adjust(toNormalizedSliderPosition: 1)
        }
        XCTAssertEqual(chapters.value as? String, "Rozdział 50")
        screen("02-wybor-ksiegi")
        app.buttons["Czytaj"].tap()
        XCTAssertTrue(app.textViews["tekstWyniku"].waitForExistence(timeout: 35))
        XCTAssertFalse(app.buttons["Czytaj na głos"].exists)
        screen("03-czytanie")
        app.buttons["Przejdź do wersetu"].tap()
        XCTAssertTrue(app.tables.cells.firstMatch.waitForExistence(timeout: 5))
        screen("04-wersety")
        app.tabBars.buttons["Ustawienia"].tap()
        XCTAssertTrue(app.buttons["Odsłuchaj próbkę"].waitForExistence(timeout: 5))
        screen("05-ustawienia")
        app.tabBars.buttons["Losuj cytat"].tap()
        XCTAssertTrue(app.scrollViews.buttons["Losuj cytat"].waitForExistence(timeout: 5))
        screen("06-losowanie")
    }
}

private extension CGRect {
    var centerPoint: CGPoint { CGPoint(x: midX, y: midY) }
}
