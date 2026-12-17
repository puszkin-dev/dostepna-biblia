import AVFoundation
import XCTest

@MainActor
final class InterfaceTests: XCTestCase {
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
        app.launchArguments = ["-AppleLanguages", "(pl)", "-AppleLocale", "pl_PL", "-silnikEleven", "NO"]
        app.launch()
    }

    private func selectTab(_ name: String) {
        app.tabBars.buttons[name].tap()
    }

    private func capture(_ name: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    func testOdmierzonaMinutaIPowrotPoRestarcie() throws {
        selectTab("Czytaj Biblię")
        let book = app.sliders["Wybierz księgę"]
        book.adjust(toNormalizedSliderPosition: 71.0 / 72.0)
        let name = try XCTUnwrap(book.value as? String)
        XCTAssertTrue(name.contains("List"), name)
        let listen = app.buttons["Posłuchaj"]
        expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: listen)
        waitForExpectations(timeout: 25)
        XCTAssertEqual(app.sliders["Wybierz rozdział"].value as? String, "Całość")
        capture("Księga")
        listen.tap()
        let pause = app.buttons["Wstrzymaj czytanie"]
        XCTAssertTrue(pause.waitForExistence(timeout: 45), app.debugDescription)
        capture("Lektura")
        app.buttons["Wyłącznik czasowy"].tap()
        let minutes = app.textFields["Wpisz własną liczbę minut"]
        minutes.tap()
        minutes.typeText("1")
        XCTAssertEqual(minutes.value as? String, "1")
        let enable = app.switches["Odliczanie"]
        XCTAssertEqual(enable.value as? String, "0")
        enable.tap()
        let start = Date()
        XCTAssertTrue(app.buttons["Ustaw od nowa"].waitForExistence(timeout: 5))
        capture("Wyłącznik")
        app.buttons["Zamknij"].tap()
        XCTAssertTrue(pause.waitForExistence(timeout: 5))
        let resume = app.buttons["Wznów czytanie"]
        XCTAssertTrue(resume.waitForExistence(timeout: 72))
        let elapsed = Date().timeIntervalSince(start)
        print("Pauza po \(elapsed) s.")
        XCTAssertTrue((55...69).contains(elapsed))
        app.terminate()
        app.launch()
        let last = app.buttons["ostatnieCzytanie"]
        XCTAssertTrue(last.waitForExistence(timeout: 6))
        XCTAssertEqual(last.value as? String, name + " — całość")
        XCTAssertFalse(pause.exists)
        capture("Wznowienie")
        last.tap()
        XCTAssertTrue(pause.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.tabBars.buttons["Czytaj Biblię"].isSelected)
        app.buttons["Zatrzymaj czytanie"].tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertEqual(book.value as? String, name)
        XCTAssertEqual(app.sliders["Wybierz rozdział"].value as? String, "Całość")
        selectTab("Liturgia")
        XCTAssertFalse(last.exists)
    }

    func testWyborCzasuNaObuKartach() throws {
        let timer = app.buttons["wylacznik"]
        timer.tap()
        let slider = app.sliders["Wstrzymaj odtwarzanie po"]
        XCTAssertEqual(slider.value as? String, "5 minut")
        let field = app.textFields["Wpisz własną liczbę minut"]
        XCTAssertTrue(field.isHittable)
        capture("Czas domyślny")
        try app.performAccessibilityAudit()
        let enable = app.switches["Odliczanie"]
        field.tap()
        field.typeText("7")
        XCTAssertEqual(slider.value as? String, "Wpisano: 7 minut")
        enable.tap()
        XCTAssertTrue(app.buttons["Ustaw od nowa"].waitForExistence(timeout: 5))
        capture("Odliczanie siedmiu minut")
        try app.performAccessibilityAudit()
        app.buttons["Zamknij"].tap()
        let previous = timer.label
        XCTAssertTrue(previous.hasPrefix("Wyłącznik czasowy do "), previous)
        selectTab("Czytaj Biblię")
        XCTAssertEqual(timer.label, previous)
        timer.tap()
        XCTAssertEqual(field.value as? String, "7")
        slider.adjust(toNormalizedSliderPosition: 1)
        XCTAssertEqual(slider.value as? String, "120 minut")
        XCTAssertNotEqual(field.value as? String, "7")
        app.buttons["Zamknij"].tap()
        XCTAssertEqual(timer.label, previous)
        timer.tap()
        XCTAssertEqual(field.value as? String, "7")
        slider.adjust(toNormalizedSliderPosition: 1)
        app.buttons["Ustaw od nowa"].tap()
        app.buttons["Zamknij"].tap()
        XCTAssertNotEqual(timer.label, previous)
        timer.tap()
        XCTAssertEqual(slider.value as? String, "120 minut")
        enable.tap()
        app.buttons["Zamknij"].tap()
        XCTAssertEqual(timer.label, "Wyłącznik czasowy")
    }

    #if targetEnvironment(simulator)
    func testOdmowaPrzypomnieniaNieBlokujeAplikacji() throws {
        let appearance = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = appearance }
        XCUIDevice.shared.appearance = .light
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        selectTab("Ustawienia")
        app.buttons["Przypomnienie o liturgii"].tap()
        let toggle = app.switches["Codzienne przypomnienie o liturgii"]
        XCTAssertEqual(app.pickerWheels.allElementsBoundByIndex.map(\.label), ["Godzina", "Minuta"])
        XCTAssertLessThanOrEqual(toggle.frame.maxX, app.windows.firstMatch.frame.maxX - 18)
        XCTAssertEqual(toggle.value as? String, "0")
        toggle.tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let deny = springboard.alerts.buttons.matching(NSPredicate(format: "label IN %@",
            ["Nie pozwalaj", "Nie zezwalaj", "Don’t Allow", "Don't Allow"])).firstMatch
        if deny.waitForExistence(timeout: 4) { deny.tap() }
        XCTAssertTrue(app.buttons["Otwórz ustawienia powiadomień"].waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "0")
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Przypomnienie — brak zgody"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        selectTab("Liturgia")
        XCTAssertTrue(app.buttons["Czytaj"].exists)
    }
    #endif

    private func result() throws -> XCUIElement {
        let field = app.textViews["tekstWyniku"]
        XCTAssertTrue(field.waitForExistence(timeout: 40), app.debugDescription)
        return field
    }

    func testPiecKartIRegulacje() throws {
        XCTAssertEqual(app.tabBars.buttons.count, 5)
        let wheels = app.pickerWheels.allElementsBoundByIndex
        XCTAssertEqual(wheels.map(\.label), ["Wybierz miesiąc", "Wybierz dzień", "Wybierz rok"])
        wheels[0].adjust(toPickerWheelValue: "styczeń")
        wheels[1].adjust(toPickerWheelValue: "31")
        wheels[2].adjust(toPickerWheelValue: "2024")
        wheels[0].adjust(toPickerWheelValue: "luty")
        XCTAssertTrue((wheels[1].value as? String ?? "").hasPrefix("29"))
        wheels[2].adjust(toPickerWheelValue: "2025")
        XCTAssertTrue((wheels[1].value as? String ?? "").hasPrefix("28"))
        for tab in ["Czytaj Biblię", "Losuj cytat", "Wyszukaj", "Ustawienia", "Liturgia"] {
            selectTab(tab)
            XCTAssertTrue(app.tabBars.buttons[tab].isSelected)
            try app.performAccessibilityAudit { issue in
                print("Audyt \(tab): \(issue.compactDescription) — \(issue.element?.debugDescription ?? "bez elementu")")
                return false
            }
        }
    }

    private func checkSilentReading() {
        for name in ["Czytaj na głos", "Posłuchaj", "Wznów czytanie", "Wstrzymaj czytanie",
                     "Czytaj od początku", "Zatrzymaj czytanie", "Wyłącznik czasowy"] {
            XCTAssertFalse(app.buttons[name].exists, name)
        }
        XCTAssertTrue(app.navigationBars.buttons["Zapisz do pliku tekstowego"].exists)
    }

    private func checkPlayback() {
        let pause = app.buttons["Wstrzymaj czytanie"]
        XCTAssertTrue(pause.waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["Wyłącznik czasowy"].exists)
        pause.tap()
        app.buttons["Wznów czytanie"].tap()
        app.buttons["Czytaj od początku"].tap()
        app.buttons["Zatrzymaj czytanie"].tap()
        XCTAssertTrue(app.buttons["Posłuchaj"].exists)
    }

    func testMowaPsalmu() throws {
        let part = app.sliders["Część liturgii"]
        part.adjust(toNormalizedSliderPosition: 0.6)
        XCTAssertEqual(part.value as? String, "Psalm")
        app.buttons["Posłuchaj"].tap()
        _ = try result()
        checkPlayback()
    }

    func testCzytanieWTleIPowrotDoKarty() throws {
        app.buttons["Posłuchaj"].tap()
        _ = try result()
        let pause = app.buttons["Wstrzymaj czytanie"]
        XCTAssertTrue(pause.waitForExistence(timeout: 8))
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 8))
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertTrue(springboard.wait(for: .runningForeground, timeout: 8))
        app.activate()
        XCTAssertTrue(pause.waitForExistence(timeout: 5))
        pause.tap()
        XCTAssertTrue(app.buttons["Wznów czytanie"].exists)
        selectTab("Ustawienia")
        XCTAssertTrue(app.buttons["Odsłuchaj próbkę"].exists)
        selectTab("Liturgia")
        XCTAssertTrue(app.buttons["Wznów czytanie"].exists)
        app.buttons["Zatrzymaj czytanie"].tap()
        XCTAssertTrue(app.buttons["Posłuchaj"].exists)
    }

    func testPauzaZCentrumSterowania() throws {
        app.buttons["Posłuchaj"].tap()
        _ = try result()
        XCTAssertTrue(app.buttons["Wstrzymaj czytanie"].waitForExistence(timeout: 8))
        defer { app.terminate() }
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.002))
        start.press(forDuration: 0.12, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.72)))
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let center = XCUIApplication(bundleIdentifier: "com.apple.ControlCenter")
        let names = NSPredicate(format: "label IN %@ OR identifier ==[c] %@ OR identifier CONTAINS[c] %@",
                                ["Pauza", "Wstrzymaj", "Wstrzymaj odtwarzanie", "Pause"], "Pause", "playpause")
        let systemPause = system.descendants(matching: .any).matching(names).firstMatch
        let centerPause = center.descendants(matching: .any).matching(names).firstMatch
        // Centrum może otworzyć ostatnio używaną stronę zamiast Ulubionych.
        for _ in 0..<3 {
            if systemPause.waitForExistence(timeout: 2) || centerPause.exists { break }
            let media = system.descendants(matching: .any).matching(NSPredicate(format:
                "identifier CONTAINS[c] %@ OR label CONTAINS[c] %@", "NowPlaying", "Teraz odtwarzane")).firstMatch
            if media.exists { media.press(forDuration: 0.8); break }
            let page = system.coordinate(withNormalizedOffset: CGVector(dx: 0.76, dy: 0.46))
            page.press(forDuration: 0.05, thenDragTo: system.coordinate(withNormalizedOffset: CGVector(dx: 0.76, dy: 0.87)))
        }
        if !systemPause.exists && !centerPause.exists {
            // Wyspa odtwarzania to drugi systemowy punkt sterowania na obsługiwanych iPhone’ach.
            XCUIDevice.shared.press(.home)
            let island = system.descendants(matching: .any).matching(NSPredicate(format:
                "identifier CONTAINS[c] %@ OR label CONTAINS[c] %@", "DynamicIsland", "dostępna biblia,")).firstMatch
            if island.waitForExistence(timeout: 2) { island.press(forDuration: 1) }
        }
        if systemPause.exists { systemPause.tap() }
        else if centerPause.waitForExistence(timeout: 3) { centerPause.tap() }
        else {
            throw XCTSkip("W bieżącym układzie Centrum sterowania XCTest nie znalazł kontrolki odtwarzania.")
        }
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.buttons["Wznów czytanie"].waitForExistence(timeout: 5))
        app.buttons["Zatrzymaj czytanie"].tap()
    }

    func testPrzerwaniePrzezDrugaSesjeAudio() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("Próbę arbitrażu dwóch procesów audio wykonujemy na fizycznym iPhonie.")
        #else
        app.buttons["Posłuchaj"].tap()
        _ = try result()
        XCTAssertTrue(app.buttons["Wstrzymaj czytanie"].waitForExistence(timeout: 8))
        // Osobny proces testujący staje się drugim odtwarzaczem. Nie wykonuje połączenia telefonicznego.
        let runner = XCUIApplication(bundleIdentifier: try XCTUnwrap(Bundle.main.bundleIdentifier))
        runner.activate()
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default)
        try session.setActive(true)
        defer { try? session.setActive(false, options: .notifyOthersOnDeactivation) }
        let engine = AVAudioEngine(), player = AVAudioPlayerNode()
        engine.attach(player)
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44100))
        buffer.frameLength = buffer.frameCapacity
        let samples = try XCTUnwrap(buffer.floatChannelData?[0])
        for index in 0..<Int(buffer.frameLength) {
            samples[index] = 0.015 * sin(2 * .pi * 220 * Float(index) / 44100)
        }
        engine.connect(player, to: engine.mainMixerNode, format: format)
        try engine.start()
        defer { engine.stop() }
        let played = expectation(description: "Drugi proces odtworzył dźwięk")
        player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { _ in played.fulfill() }
        player.play()
        wait(for: [played], timeout: 5)
        app.activate()
        XCTAssertTrue(app.buttons["Wznów czytanie"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["Wstrzymaj czytanie"].exists)
        app.buttons["Zatrzymaj czytanie"].tap()
        #endif
    }

    func testUstawieniaSyntezyITrwalosc() throws {
        selectTab("Ustawienia")
        let rate = app.sliders["Szybkość mowy"], volume = app.sliders["Głośność"]
        app.buttons["Przywróć domyślną syntezę"].tap()
        defer { app.buttons["Przywróć domyślną syntezę"].tap() }
        XCTAssertEqual(rate.value as? String, "50 procent")
        rate.adjust(toNormalizedSliderPosition: 0.7)
        volume.adjust(toNormalizedSliderPosition: 0.6)
        let chosenRate = try XCTUnwrap(rate.value as? String)
        let chosenVolume = try XCTUnwrap(volume.value as? String)
        XCTAssertNotEqual(chosenRate, "50 procent")
        XCTAssertNotEqual(chosenVolume, "100 procent")
        let engine = app.sliders["Silnik mowy"]
        if engine.isEnabled {
            // Ta próba sprawdza głosy iPhone’a bez konta usługi internetowej.
            for percent in stride(from: 100, through: 0, by: -5) {
                engine.adjust(toNormalizedSliderPosition: CGFloat(percent) / 100)
                if (engine.value as? String) != "Eleven Labs — naturalne głosy neuronowe" { break }
            }
        }
        let chosenEngine = try XCTUnwrap(engine.value as? String)
        let slider = app.sliders["Głos"]
        if slider.exists { slider.adjust(toNormalizedSliderPosition: 1) }
        let voice = slider.exists ? slider : app.staticTexts["Głos"]
        let chosen = try XCTUnwrap(voice.value as? String)
        XCTAssertNotEqual(chosen, "Automatyczny")
        app.terminate()
        app.launch()
        selectTab("Ustawienia")
        XCTAssertEqual(rate.value as? String, chosenRate)
        XCTAssertEqual(volume.value as? String, chosenVolume)
        XCTAssertEqual(voice.value as? String, chosen)
        XCTAssertEqual(engine.value as? String, chosenEngine)
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) {
            let reader = XCUIDevice.shared.voiceOverService
            try reader.enable()
            defer { try? reader.disable() }
            voice.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            let spoken = try reader.currentSpeech().utterance
            XCTAssertTrue(spoken.localizedCaseInsensitiveContains(chosen), spoken)
            XCTAssertFalse(spoken.localizedCaseInsensitiveContains("wygaszony"), spoken)
            print("Zapisany wybór: \(chosenEngine); VoiceOver: \(spoken)")
        }
        #endif
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Polskie głosy w ustawieniach"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.buttons["Odsłuchaj próbkę"].tap()
        XCTAssertTrue(app.buttons["Zatrzymaj próbkę"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Odsłuchaj próbkę"].waitForExistence(timeout: 35))
    }

    func testCzytanieIZapisLiturgii() throws {
        app.buttons["Czytaj"].tap()
        let field = try result()
        XCTAssertTrue((field.value as? String ?? "").contains("Źródło: TwojaBiblia.pl"))
        checkSilentReading()
        app.navigationBars.buttons["Zapisz do pliku tekstowego"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "DOCSaveButton").firstMatch.waitForExistence(timeout: 5)
            || app.buttons["Zachowaj"].exists || app.buttons["Zapisz"].exists || app.buttons["Save"].exists, app.debugDescription)
    }

    func testBiblia() throws {
        selectTab("Czytaj Biblię")
        let read = app.buttons["Czytaj"]
        expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: read)
        waitForExpectations(timeout: 35)
        let chapters = app.sliders["Wybierz rozdział"]
        XCTAssertEqual(chapters.value as? String, "Całość")
        chapters.adjust(toNormalizedSliderPosition: 1)
        XCTAssertEqual(chapters.value as? String, "Rozdział 50")
        read.tap()
        let field = try result()
        XCTAssertTrue((field.value as? String ?? "").contains("Księga Rodzaju — rozdział 50"))
        checkSilentReading()
        XCTAssertTrue(app.buttons["Przejdź do wersetu"].exists)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Posłuchaj"].tap()
        _ = try result()
        checkPlayback()
    }

    func testLosowanieIPowrot() throws {
        selectTab("Losuj cytat")
        app.scrollViews.buttons["Losuj cytat"].tap()
        _ = try result()
        let listen = app.buttons["Posłuchaj"]
        XCTAssertTrue(listen.isHittable)
        XCTAssertFalse(app.buttons["Wyłącznik czasowy"].exists)
        capture("Cytat — bez automatycznego startu")
        listen.tap()
        XCTAssertTrue(app.buttons["Wstrzymaj czytanie"].waitForExistence(timeout: 5))
        app.buttons["Zatrzymaj czytanie"].tap()
        XCTAssertTrue(listen.exists)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Otwórz wylosowany cytat"].tap()
        XCTAssertTrue(listen.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Wstrzymaj czytanie"].exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["Losuj ponownie"].exists)
        app.buttons["Powrót"].tap()
        XCTAssertTrue(app.sliders["Kategoria cytatu"].exists)
    }

    func testWyszukiwanie() throws {
        selectTab("Wyszukaj")
        let field = app.textFields["Słowa kluczowe"]
        field.tap()
        field.typeText("chleb\n")
        XCTAssertTrue(app.staticTexts["Wyniki dla: „chleb” — strona 1"].waitForExistence(timeout: 40))
        XCTAssertTrue(app.buttons["wynik-1-czytaj"].exists)
        XCTAssertTrue(app.buttons["wynik-1-sluchaj"].exists)
        XCTAssertFalse(app.buttons["Czytaj wszystkie wyniki"].exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["Zapisz do pliku tekstowego"].isEnabled)
        app.buttons["Następna strona"].tap()
        XCTAssertTrue(app.staticTexts["Wyniki dla: „chleb” — strona 2"].waitForExistence(timeout: 40))
        XCTAssertTrue(app.buttons["wynik-1-sluchaj"].exists)
        XCTAssertFalse(app.buttons["Czytaj wszystkie wyniki"].exists)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Zapisz do pliku tekstowego"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["DOCSaveButton"].firstMatch.waitForExistence(timeout: 5)
            || app.buttons["Zachowaj"].exists || app.buttons["Zapisz"].exists || app.buttons["Save"].exists)
    }
}
