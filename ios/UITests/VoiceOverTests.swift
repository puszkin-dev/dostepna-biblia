import XCTest

#if compiler(>=6.4)
@available(iOS 27.0, *)
@MainActor
final class VoiceOverTests: XCTestCase {
    private func returnFromReader(_ app: XCUIApplication) {
        let banner = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            .descendants(matching: .any)["NotificationShortLookView"]
        if banner.exists {
            let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: banner)
            XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 18), .completed)
        }
        let center = CGVector(dx: 0.5, dy: 0.5)
        app.navigationBars.buttons.firstMatch.coordinate(withNormalizedOffset: center).tap()
        XCTAssertFalse(banner.exists, "Powiadomienie zasłoniło przycisk powrotu.")
        app.coordinate(withNormalizedOffset: center).doubleTap()
    }

    /// Odczytujemy pierwszą wypowiedź po otwarciu, bez dotykania treści i bez gestu w prawo.
    private func checkTextFocus(_ app: XCUIApplication, _ voice: XCUIVoiceOverService) throws {
        let text = app.textViews["tekstWyniku"]
        XCTAssertTrue(text.waitForExistence(timeout: 40))
        let content = try XCTUnwrap(text.value as? String)
        let title = try XCTUnwrap(content.split(separator: "\n").first)
        let beginning = String(title.prefix(12))
        let focused = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            (try? voice.currentSpeech().utterance.localizedCaseInsensitiveContains(beginning)) == true
        }, object: nil)
        let outcome = XCTWaiter.wait(for: [focused], timeout: 5)
        let speech = try voice.currentSpeech().utterance
        print("Początek bez gestu: \(speech.prefix(90))")
        XCTAssertEqual(outcome, .completed, "Oczekiwano: \(beginning). Odczytano: \(speech.prefix(100))")
        for label in ["Czytaj na głos", "Posłuchaj", "Wznów czytanie", "Wyłącznik czasowy", "Wstrzymaj czytanie"] {
            XCTAssertFalse(app.buttons[label].exists, label)
        }
    }

    func testWylacznikRegulacjeIWznowienieLiturgii() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(pl)", "-AppleLocale", "pl_PL", "-silnikEleven", "NO"]
        let vo = XCUIDevice.shared.voiceOverService
        let original = vo.isEnabled
        if original { try vo.disable() }
        defer {
            if original && !vo.isEnabled { try? vo.enable() }
            if !original && vo.isEnabled { try? vo.disable() }
        }
        let center = CGVector(dx: 0.5, dy: 0.5)
        app.launch()
        app.buttons["wylacznik"].tap()
        let duration = app.sliders["Wstrzymaj odtwarzanie po"]
        try vo.enable()
        duration.coordinate(withNormalizedOffset: center).tap()
        let selected = try vo.currentSpeech().utterance
        XCTAssertTrue(selected.contains("5 minut") && selected.contains("regulacja"), selected)
        app.swipeDown()
        XCTAssertEqual(duration.value as? String, "5 minut")
        app.swipeUp()
        let ten = try vo.currentSpeech().utterance
        XCTAssertTrue(ten.contains("10 minut"), ten)
        app.swipeUp()
        let next = try vo.currentSpeech().utterance
        XCTAssertTrue(next.contains("15 minut"), next)
        let field = try vo.moveForward().utterance
        XCTAssertTrue(field.contains("Wpisz własną liczbę minut") && field.localizedCaseInsensitiveContains("pole tekstowe"), field)
        let off = try vo.moveForward().utterance
        XCTAssertTrue(off.contains("Odliczanie") && off.localizedCaseInsensitiveContains("przełącznik")
                      && off.localizedCaseInsensitiveContains("wyłączone"), off)
        app.coordinate(withNormalizedOffset: center).doubleTap()
        let on = try vo.currentSpeech().utterance
        XCTAssertEqual(app.switches["Odliczanie"].value as? String, "1")
        print("Wyłącznik VO: \(selected); \(ten); \(next); \(field); \(off); \(on)")
        XCTAssertTrue(on.localizedCaseInsensitiveContains("włączone"), on)
        try vo.disable()
        app.buttons["Zamknij"].tap()
        XCTAssertTrue(app.buttons["wylacznik"].label.contains("do "))
        let wheels = app.pickerWheels.allElementsBoundByIndex
        wheels[2].adjust(toPickerWheelValue: "2026")
        wheels[0].adjust(toPickerWheelValue: "listopad")
        wheels[1].adjust(toPickerWheelValue: "29")
        app.sliders["Część liturgii"].adjust(toNormalizedSliderPosition: 0.6)
        app.buttons["Posłuchaj"].tap()
        let pause = app.buttons["Wstrzymaj czytanie"]
        XCTAssertTrue(pause.waitForExistence(timeout: 35), app.debugDescription)
        pause.tap()
        app.terminate()
        app.launch()
        let last = app.buttons["ostatnieCzytanie"]
        XCTAssertTrue(last.waitForExistence(timeout: 6))
        try vo.enable()
        last.coordinate(withNormalizedOffset: center).tap()
        let speech = try vo.currentSpeech().utterance
        XCTAssertTrue(speech.contains("Wznów ostatnie czytanie") && speech.contains("Psalm"), speech)
        print("Powrót VO: \(speech)")
        app.coordinate(withNormalizedOffset: center).doubleTap()
        XCTAssertTrue(pause.waitForExistence(timeout: 8))
        try vo.disable()
        app.buttons["Zatrzymaj czytanie"].tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertFalse(last.exists)
        XCTAssertEqual(app.sliders["Część liturgii"].value as? String, "Psalm")
        XCTAssertTrue((app.pickerWheels["Wybierz dzień"].value as? String ?? "").hasPrefix("29"))
        XCTAssertTrue((app.pickerWheels["Wybierz miesiąc"].value as? String ?? "").hasPrefix("listopad"))
    }

    func testNehemiaszZeWspolnymWstepem() throws {
        try checkBook("Księga Nehemiasza", last: nil)
    }

    // Osobna próba na żądanie: łącznie ponad 60 stron z serwisu z limitem zapytań.
    #if PELNY_AUDYT_KSIAG
    func testCalaDrugaKrolewska() throws {
        try checkBook("2 Księga Królewska", last: 25)
    }

    func testCalaDrugaKronik() throws {
        try checkBook("2 Księga Kronik", last: 36)
    }
    #endif

    private func checkBook(_ name: String, last: Int?) throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(pl)", "-AppleLocale", "pl_PL", "-silnikEleven", "NO"]
        let voice = XCUIDevice.shared.voiceOverService
        let original = voice.isEnabled
        defer {
            if original && !voice.isEnabled { try? voice.enable() }
            if !original && voice.isEnabled { try? voice.disable() }
        }
        if original { try voice.disable() }
        app.launch()
        app.tabBars.buttons["Czytaj Biblię"].tap()
        let book = app.sliders["Wybierz księgę"]
        let chapter = app.sliders["Wybierz rozdział"]
        // XCUITest nie trafia dokładnie w jedną z 73 pozycji na krótkiej ścieżce.
        let nearby = ["Księga Rut", "1 Księga Samuela", "2 Księga Samuela",
                      "1 Księga Królewska", "2 Księga Królewska", "1 Księga Kronik",
                      "2 Księga Kronik", "Księga Ezdrasza", "Księga Nehemiasza",
                      "Księga Tobiasza", "Księga Judyty", "Księga Estery", "1 Księga Machabejska"]
        let target = try XCTUnwrap(nearby.firstIndex(of: name))
        book.adjust(toNormalizedSliderPosition: CGFloat(target + 2) / 72)
        try voice.enable()
        let center = CGVector(dx: 0.5, dy: 0.5)
        book.coordinate(withNormalizedOffset: center).tap()
        for _ in 0..<5 {
            let current = try XCTUnwrap(book.value as? String)
            let index = try XCTUnwrap(nearby.firstIndex(of: current), current)
            if index == target { break }
            if index < target { app.swipeUp() } else { app.swipeDown() }
        }
        XCTAssertEqual(book.value as? String, name)
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == 'Całość' AND enabled == true"), object: chapter)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 25), .completed, app.debugDescription)
        app.coordinate(withNormalizedOffset: center).doubleTap()
        let whole = try voice.currentSpeech().utterance
        XCTAssertTrue(whole.contains("Całość"), whole)
        app.swipeUp()
        let intro = try voice.currentSpeech().utterance
        XCTAssertEqual(intro, "Wstęp")
        app.swipeUp()
        let first = try voice.currentSpeech().utterance
        XCTAssertEqual(first, "Rozdział 1")
        print("\(name) VO: \(whole); \(intro); \(first)")
        if last != nil {
            app.swipeDown()
            app.swipeDown()
            XCTAssertEqual(chapter.value as? String, "Całość")
        }
        try voice.disable()
        app.buttons["Czytaj"].tap()
        let reader = app.textViews["tekstWyniku"]
        XCTAssertTrue(reader.waitForExistence(timeout: 60), app.debugDescription)
        let text = try XCTUnwrap(reader.value as? String)
        if let last {
            XCTAssertTrue(text.contains("Wspólny wstęp"))
            for number in 1...last {
                XCTAssertTrue(text.contains("\(name) — rozdział \(number)\n"), "Brak rozdziału \(number)")
            }
            print("\(name): odczytano wstęp i \(last) rozdziałów.")
        } else {
            XCTAssertTrue(text.contains("\(name) — rozdział 1"))
            XCTAssertTrue(text.contains("Słowa Nehemiasza"))
        }
        XCTAssertTrue(app.buttons["Przejdź do wersetu"].exists)
    }

    func testCalyListIFokusKsiazki() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(pl)", "-AppleLocale", "pl_PL", "-silnikEleven", "NO"]
        let voice = XCUIDevice.shared.voiceOverService
        let original = voice.isEnabled
        defer {
            if original && !voice.isEnabled { try? voice.enable() }
            if !original && voice.isEnabled { try? voice.disable() }
        }
        if original { try voice.disable() }
        app.launch()
        app.tabBars.buttons["Czytaj Biblię"].tap()
        let book = app.sliders["Wybierz księgę"]
        let chapter = app.sliders["Wybierz rozdział"]
        book.adjust(toNormalizedSliderPosition: 1)
        try voice.enable()
        let center = CGVector(dx: 0.5, dy: 0.5)
        book.coordinate(withNormalizedOffset: center).tap()
        var spoken = try voice.currentSpeech().utterance
        // Fizyczny koniec ścieżki suwaka może wypaść o jedną pozycję wcześniej.
        if spoken.contains("List Judy") {
            app.swipeUp()
            spoken = try voice.currentSpeech().utterance
        }
        XCTAssertTrue(spoken.contains("Apokalipsa"), spoken)
        app.swipeDown()
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == 'Całość' AND enabled == true"), object: chapter)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 25), .completed, app.debugDescription)
        let choice = try voice.currentSpeech().utterance
        XCTAssertTrue(choice.contains("List Judy"), choice)
        app.coordinate(withNormalizedOffset: center).doubleTap()
        let selection = try voice.currentSpeech().utterance
        XCTAssertTrue(selection.contains("Całość") && selection.contains("regulacja"), selection)
        app.swipeUp()
        let intro = try voice.currentSpeech().utterance
        XCTAssertEqual(intro, "Wstęp")
        app.swipeUp()
        let first = try voice.currentSpeech().utterance
        XCTAssertEqual(first, "Rozdział 1")
        XCTAssertEqual(chapter.value as? String, "Rozdział 1")
        app.swipeDown()
        XCTAssertEqual(try voice.currentSpeech().utterance, "Wstęp")
        app.swipeDown()
        XCTAssertEqual(chapter.value as? String, "Całość")
        print("Wybór: \(choice); \(selection); \(intro); \(first)")
        try voice.disable()
        app.buttons["Czytaj"].tap()
        let text = app.textViews["tekstWyniku"]
        XCTAssertTrue(text.waitForExistence(timeout: 30), app.debugDescription)
        let value = try XCTUnwrap(text.value as? String)
        XCTAssertTrue(value.contains("List Judy — wstęp"))
        XCTAssertTrue(value.contains("List Judy — rozdział 1"))
        XCTAssertFalse(app.buttons["Czytaj na głos"].exists)
        XCTAssertFalse(app.buttons["Posłuchaj"].exists)
        app.buttons["Przejdź do wersetu"].tap()
        XCTAssertTrue(app.staticTexts["Rozdział 1, werset 1"].waitForExistence(timeout: 5))
        app.tables.cells.firstMatch.tap()
        XCTAssertTrue(text.exists)
    }

    func testPrawdziwePrzypomnienieOtwieraDzisiejszaLiturgie() throws {
        try sprawdzPrzypomnienie(zamknijAplikacje: true)
    }

    func testPrawdziwePrzypomnienieWracaZInnejKarty() throws {
        try sprawdzPrzypomnienie(zamknijAplikacje: false)
    }

    func testPosluchajPrzyCytacie() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(pl)", "-AppleLocale", "pl_PL", "-silnikEleven", "NO"]
        let vo = XCUIDevice.shared.voiceOverService
        let original = vo.isEnabled
        if original { try vo.disable() }
        defer {
            if original && !vo.isEnabled { try? vo.enable() }
            if !original && vo.isEnabled { try? vo.disable() }
        }
        app.launch()
        app.tabBars.buttons["Losuj cytat"].tap()
        let center = CGVector(dx: 0.5, dy: 0.5)
        try vo.enable()
        app.scrollViews.buttons["Losuj cytat"].coordinate(withNormalizedOffset: center).tap()
        XCTAssertTrue(try vo.currentSpeech().utterance.contains("Losuj cytat"))
        app.coordinate(withNormalizedOffset: center).doubleTap()
        XCTAssertTrue(app.buttons["Posłuchaj"].waitForExistence(timeout: 35))
        let focused = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            (try? vo.currentSpeech().utterance.contains("Posłuchaj")) == true
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [focused], timeout: 5), .completed)
        let action = try vo.currentSpeech().utterance
        XCTAssertTrue(action.localizedCaseInsensitiveContains("przycisk"), action)
        let text = try XCTUnwrap(app.textViews["tekstWyniku"].value as? String)
        let first = try vo.moveForward().utterance
        XCTAssertTrue(first.localizedCaseInsensitiveContains(String(text.prefix(8))), String(first.prefix(100)))
        XCTAssertFalse(app.buttons["Wstrzymaj czytanie"].exists)
        print("Cytat: \(action); \(first.prefix(70))")
    }

    private func sprawdzPrzypomnienie(zamknijAplikacje: Bool) throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(pl)", "-AppleLocale", "pl_PL", "-silnikEleven", "NO"]
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let vo = XCUIDevice.shared.voiceOverService
        let initiallyVO = vo.isEnabled
        if initiallyVO { try vo.disable() }
        addTeardownBlock { @MainActor in
            if initiallyVO && !vo.isEnabled { try? vo.enable() }
            if !initiallyVO && vo.isEnabled { try? vo.disable() }
        }
        app.launch()
        let toggle = app.switches["Codzienne przypomnienie o liturgii"]
        let hour = app.pickerWheels["Godzina"], minute = app.pickerWheels["Minuta"]
        func settings() {
            app.tabBars.buttons["Ustawienia"].tap()
            if !toggle.exists { app.buttons["Przypomnienie o liturgii"].tap() }
        }
        settings()
        func number(_ wheel: XCUIElement) -> String {
            String((wheel.value as? String ?? "").prefix(2))
        }
        let oldHour = number(hour), oldMinute = number(minute)
        let initiallyEnabled = toggle.value as? String == "1"
        addTeardownBlock { @MainActor in
            if vo.isEnabled { try? vo.disable() }
            if app.state != .runningForeground { app.activate() }
            settings()
            if (toggle.value as? String == "1") != initiallyEnabled { toggle.tap() }
            hour.adjust(toPickerWheelValue: oldHour)
            minute.adjust(toPickerWheelValue: oldMinute)
        }
        if !initiallyEnabled {
            toggle.tap()
            let allow = system.alerts.buttons.matching(NSPredicate(format: "label IN %@", ["Pozwalaj", "Zezwalaj", "Zezwól", "Allow"])).firstMatch
            if allow.waitForExistence(timeout: 3) { allow.tap() }
            XCTAssertEqual(toggle.value as? String, "1")
        }
        let calendar = Calendar.current
        let targetDate = try XCTUnwrap(calendar.dateInterval(of: .minute, for: Date().addingTimeInterval(95))?.start)
        let target = calendar.dateComponents([.hour, .minute], from: targetDate)
        let h = try XCTUnwrap(target.hour), m = try XCTUnwrap(target.minute)
        hour.adjust(toPickerWheelValue: String(format: "%02d", h))
        minute.adjust(toPickerWheelValue: String(format: "%02d", m))
        XCTAssertEqual(number(hour), String(format: "%02d", h))
        XCTAssertEqual(number(minute), String(format: "%02d", m))
        let scheduled = String(format: "Codziennie o %02d:%02d.", h, m)
        XCTAssertTrue(app.staticTexts[scheduled].waitForExistence(timeout: 8), scheduled)
        try vo.enable()
        let center = CGVector(dx: 0.5, dy: 0.5)
        hour.coordinate(withNormalizedOffset: center).tap()
        let hourSpeech = try vo.currentSpeech().utterance
        let minuteSpeech = try vo.moveForward().utterance
        XCTAssertTrue(hourSpeech.contains("Godzina"), hourSpeech)
        XCTAssertTrue(minuteSpeech.contains("Minuta"), minuteSpeech)
        try vo.disable()
        // Ekran początkowy prywatnego telefonu może zgasnąć przed banerem.
        // Przechodzimy na niego krótko przed terminem, bez zmieniania autoblokady.
        let leaveAt = targetDate.addingTimeInterval(-15)
        while Date() < leaveAt { RunLoop.current.run(until: min(leaveAt, Date().addingTimeInterval(1))) }
        if zamknijAplikacje {
            app.terminate()
        } else {
            app.tabBars.buttons["Wyszukaj"].tap()
            XCUIDevice.shared.press(.home)
        }
        if !zamknijAplikacje { try vo.enable() }
        let history = system.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS[c] %@ OR label CONTAINS[c] %@", "Liturgia na dziś", "Otwórz dzisiejsze")).firstMatch
        if !history.waitForExistence(timeout: 38) {
            if vo.isEnabled { try vo.disable() }
            let top = system.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.008))
            let bottom = system.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.85))
            top.press(forDuration: 0.1, thenDragTo: bottom)
            if !zamknijAplikacje { try vo.enable() }
        }
        XCTAssertTrue(history.waitForExistence(timeout: 7), "Nie znaleziono przypomnienia Biblii.")
        history.coordinate(withNormalizedOffset: center).tap()
        if !zamknijAplikacje && app.state != .runningForeground {
            system.coordinate(withNormalizedOffset: center).doubleTap()
        }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 12), "Stuknięcie nie otworzyło aplikacji.")
        let heading = app.staticTexts["dataPrzypomnienia"]
        XCTAssertTrue(heading.waitForExistence(timeout: 40), app.debugDescription)
        let expected = heading.label
        let initial = XCTAttachment(screenshot: app.screenshot())
        initial.name = "Przypomnienie — wejście"
        initial.lifetime = .keepAlways
        add(initial)
        if zamknijAplikacje {
            XCTAssertTrue(app.buttons["Posłuchaj"].exists)
            XCTAssertFalse(app.buttons["Wstrzymaj czytanie"].exists)
            return
        }
        // Po zmianie aplikacji currentSpeech bywa samą nazwą programu, mimo daty
        // w panelu mowy. Sprawdzamy punkt startu gestami w obie strony bez dotyku.
        let actual = try vo.currentSpeech().utterance
        print("Zaraz po otwarciu: \(actual.prefix(85))")
        let spoken = try vo.moveForward().utterance
        XCTAssertTrue(spoken.contains("Posłuchaj") && spoken.localizedCaseInsensitiveContains("przycisk"), spoken)
        let dateSpeech = try vo.moveBackward().utterance
        XCTAssertTrue(dateSpeech.localizedCaseInsensitiveContains(expected), dateSpeech)
        XCTAssertTrue(dateSpeech.localizedCaseInsensitiveContains("nagłówek"), dateSpeech)
        XCTAssertTrue(try vo.moveForward().utterance.contains("Posłuchaj"))
        let content = try XCTUnwrap(app.textViews["tekstWyniku"].value as? String)
        let first = try vo.moveForward().utterance
        XCTAssertTrue(first.localizedCaseInsensitiveContains(String(content.prefix(10))), String(first.prefix(100)))
        print("Po przypomnieniu: \(dateSpeech); \(spoken); \(first.prefix(80))")
        XCTAssertFalse(app.buttons["Wstrzymaj czytanie"].exists)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "Liturgia po przypomnieniu"
        shot.lifetime = .keepAlways
        add(shot)
        XCTAssertTrue(try vo.moveBackward().utterance.contains("Posłuchaj"))
        app.coordinate(withNormalizedOffset: center).doubleTap()
        XCTAssertTrue(app.buttons["Wstrzymaj czytanie"].waitForExistence(timeout: 8))
        try vo.disable()
        app.buttons["Zatrzymaj czytanie"].tap()
        XCTAssertTrue(app.buttons["Posłuchaj"].exists)
        XCTAssertFalse(app.buttons["Wyłącznik czasowy"].exists)
    }

    func testJudaszDwieAkcjeIPowrot() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(pl)", "-AppleLocale", "pl_PL", "-silnikEleven", "NO"]
        let vo = XCUIDevice.shared.voiceOverService
        let wasEnabled = vo.isEnabled
        if wasEnabled { try vo.disable() }
        defer {
            if wasEnabled && !vo.isEnabled { try? vo.enable() }
            if !wasEnabled && vo.isEnabled { try? vo.disable() }
        }
        app.launch()
        app.tabBars.buttons["Wyszukaj"].tap()
        let field = app.textFields["Słowa kluczowe"]
        field.tap()
        field.typeText("judasz\n")
        for (index, action, chapter) in [(1, "czytaj", 10), (2, "sluchaj", 26)] {
            let button = app.buttons["wynik-\(index)-\(action)"]
            XCTAssertTrue(button.waitForExistence(timeout: 35), app.debugDescription)
            for _ in 0..<4 where !button.isHittable { app.scrollViews.firstMatch.swipeUp() }
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = "Wyniki judasz \(index)"
            shot.lifetime = .keepAlways
            add(shot)
            try vo.enable()
            let center = CGVector(dx: 0.5, dy: 0.5)
            button.coordinate(withNormalizedOffset: center).tap()
            let spoken = try vo.currentSpeech().utterance
            let name = action == "czytaj" ? "Czytaj cały rozdział" : "Posłuchaj całego rozdziału"
            XCTAssertTrue(spoken.contains(name) && spoken.contains("Mateusza") && spoken.contains("wynik \(index)")
                          && spoken.localizedCaseInsensitiveContains("przycisk"), spoken)
            app.coordinate(withNormalizedOffset: center).doubleTap()
            let text = app.textViews["tekstWyniku"]
            XCTAssertTrue(text.waitForExistence(timeout: 35), app.debugDescription)
            XCTAssertTrue((text.value as? String)?.contains("Mateusza — rozdział \(chapter)") == true)
            if action == "czytaj" {
                try checkTextFocus(app, vo)
                let save = app.navigationBars.buttons["Zapisz do pliku tekstowego"]
                save.coordinate(withNormalizedOffset: center).tap()
                let label = try vo.currentSpeech().utterance
                XCTAssertTrue(label.contains("Zapisz do pliku tekstowego") && label.localizedCaseInsensitiveContains("przycisk"), label)
            } else {
                XCTAssertTrue(app.buttons["Wstrzymaj czytanie"].waitForExistence(timeout: 6))
            }
            returnFromReader(app)
            XCTAssertTrue(button.waitForExistence(timeout: 10))
            let restored = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                (try? vo.currentSpeech().utterance.contains("wynik \(index)")) == true
            }, object: nil)
            let outcome = XCTWaiter.wait(for: [restored], timeout: 6)
            let focus = try vo.currentSpeech().utterance
            XCTAssertEqual(outcome, .completed, focus)
            print("Fokus po powrocie: " + focus)
            try vo.disable()
        }
    }

    private func focusEngine(_ engine: XCUIElement, reader: XCUIVoiceOverService) throws {
        let banner = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            .descendants(matching: .any)["NotificationShortLookView"]
        var spoken = ""
        for _ in 0..<2 {
            if banner.exists {
                let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: banner)
                XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 18), .completed)
            }
            engine.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            spoken = try reader.currentSpeech().utterance
            if spoken.contains("Silnik mowy") { return }
            // Po włączeniu usługi system czasem pozostawia fokus na nagłówku karty.
            for _ in 0..<3 where spoken.localizedCaseInsensitiveContains("nagłówek") {
                spoken = try reader.moveForward().utterance
                if spoken.contains("Silnik mowy") { return }
            }
        }
        XCTFail("Nie udało się rozpocząć na silniku mowy: " + spoken)
    }

    func testPierwszyGestPoZmianieKazdegoSilnika() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(pl)", "-AppleLocale", "pl_PL"]
        let vo = XCUIDevice.shared.voiceOverService
        let wasEnabled = vo.isEnabled
        if wasEnabled { try vo.disable() }
        defer {
            if wasEnabled && !vo.isEnabled { try? vo.enable() }
            if !wasEnabled && vo.isEnabled { try? vo.disable() }
        }
        app.launch()
        app.tabBars.buttons["Ustawienia"].tap()
        let engine = app.sliders["Silnik mowy"]
        XCUIDevice.shared.orientation = .portrait
        let originalEngine = engine.normalizedSliderPosition
        let originalVoice = app.sliders["Głos"]
        let originalPosition = originalVoice.exists ? originalVoice.normalizedSliderPosition : nil
        defer {
            if vo.isEnabled { try? vo.disable() }
            engine.adjust(toNormalizedSliderPosition: originalEngine)
            if let originalPosition, originalVoice.exists {
                originalVoice.adjust(toNormalizedSliderPosition: originalPosition)
            }
        }
        engine.adjust(toNormalizedSliderPosition: 0)
        let frame = app.frame
        let center = CGPoint(x: frame.midX, y: frame.midY)
        let first = try XCTUnwrap(engine.value as? String)
        let cloud = "Eleven Labs — naturalne głosy neuronowe"
        try vo.enable()
        // Ustawiamy wyłącznie początkowy fokus. Właściwe próby nie ponawiają żadnego gestu.
        try focusEngine(engine, reader: vo)

        func switchAndRead(forward: Bool) async throws -> String {
            let done = expectation(description: "Dwa szybkie gesty na iPhonie")
            BibliaFlicki(center, forward) { success in
                XCTAssertTrue(success, "XCTest nie wykonał sekwencji dotknięć.")
                done.fulfill()
            }
            await fulfillment(of: [done], timeout: 15)
            let spoken = try vo.currentSpeech().utterance
            let name = try XCTUnwrap(engine.value as? String)
            let slider = app.sliders["Głos"]
            let single = app.staticTexts["Głos"]
            if slider.exists || single.exists {
                let item = slider.exists ? slider : single
                let value = try XCTUnwrap(item.value as? String)
                XCTAssertTrue(spoken.localizedCaseInsensitiveContains("Głos"), spoken)
                XCTAssertTrue(spoken.localizedCaseInsensitiveContains(value.components(separatedBy: ",").first ?? value), spoken)
                if value.contains("jedyny głos") {
                    XCTAssertTrue(spoken.contains("jedyny głos"), spoken)
                    XCTAssertFalse(spoken.localizedCaseInsensitiveContains("regulacja"), spoken)
                }
            } else {
                XCTAssertEqual(name, cloud)
                XCTAssertTrue(spoken.contains("klucz") && spoken.contains("Eleven Labs") && spoken.localizedCaseInsensitiveContains("przycisk"), spoken)
            }
            XCTAssertFalse(spoken.localizedCaseInsensitiveContains("wygaszony"), spoken)
            XCTAssertFalse(spoken.localizedCaseInsensitiveContains("wyszarzony"), spoken)
            if forward && (name == "SynTalk" || name == cloud) {
                let picture = XCTAttachment(screenshot: app.screenshot())
                picture.name = name == cloud ? "Panel-chmura" : "Panel-jeden-glos"
                picture.lifetime = .keepAlways
                add(picture)
            }
            print("Pierwszy flick: \(name) → \(spoken)")
            let back = try vo.moveBackward().utterance
            XCTAssertTrue(back.contains("Silnik mowy") && back.localizedCaseInsensitiveContains(name), back)
            return name
        }
        var visited = [first]
        while visited.last != cloud {
            let name = try await switchAndRead(forward: true)
            XCTAssertFalse(visited.contains(name), "Suwak utknął na: \(name)")
            visited.append(name)
        }
        for expected in visited.dropLast().reversed() {
            let name = try await switchAndRead(forward: false)
            XCTAssertEqual(name, expected)
        }
    }

    func testPoleKluczaZVoiceOver() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(pl)", "-AppleLocale", "pl_PL", "-silnikEleven", "YES"]
        let vo = XCUIDevice.shared.voiceOverService
        let initial = vo.isEnabled
        if initial { try vo.disable() }
        defer {
            if initial && !vo.isEnabled { try? vo.enable() }
            if !initial && vo.isEnabled { try? vo.disable() }
        }
        app.launch()
        app.tabBars.buttons["Ustawienia"].tap()
        try vo.enable()
        try focusEngine(app.sliders["Silnik mowy"], reader: vo)
        let next = try vo.moveForward().utterance
        let field = app.secureTextFields["Klucz API Eleven Labs"]
        let shortcut = next.localizedCaseInsensitiveContains("klucz") && next.contains("Eleven Labs")
        XCTAssertTrue(shortcut || next.localizedCaseInsensitiveContains("Głos"), next)
        #if targetEnvironment(simulator)
        // Na symulatorze badamy kolejność mowy, a edycję osobno dotykiem.
        // Aktywację dwukrotnym stuknięciem z VoiceOver sprawdza rzeczywisty telefon.
        XCTAssertTrue(try vo.moveForward().utterance.contains("Szybkość mowy"))
        XCTAssertTrue(try vo.moveForward().utterance.contains("Głośność"))
        let key = try vo.moveForward().utterance
        XCTAssertTrue(key.contains("Klucz API Eleven Labs"), key)
        try vo.disable()
        field.tap()
        app.typeText("x")
        XCTAssertFalse((field.value as? String ?? "").isEmpty)
        print("Symulator: \(next) → szybkość, głośność → \(key). Potwierdzono wpisywanie dotykiem.")
        #else
        if !shortcut {
            XCTAssertTrue(try vo.moveForward().utterance.contains("Szybkość mowy"))
            XCTAssertTrue(try vo.moveForward().utterance.contains("Głośność"))
            let key = try vo.moveForward().utterance
            XCTAssertTrue(key.contains("Klucz API Eleven Labs"), key)
        }
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleTap()
        XCTAssertTrue(field.exists)
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        let spoken = try vo.currentSpeech().utterance
        XCTAssertTrue(spoken.contains("Klucz API Eleven Labs"), spoken)
        print("Panel i pole klucza: \(next) → \(spoken)")
        #endif
    }

    func testOdbiorSkonfigurowanejInstalacjiNaZyczenie() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["BIBLIA_ODBIOR_TELEFONU"] == "1",
                          "Wyłącznie na polecenie pozostawienia skonfigurowanego telefonu.")
        continueAfterFailure = false
        let vo = XCUIDevice.shared.voiceOverService
        if vo.isEnabled { try vo.disable() }
        defer { if !vo.isEnabled { try? vo.enable() } }
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(pl)", "-AppleLocale", "pl_PL"]
        app.launch()
        app.tabBars.buttons["Ustawienia"].tap()
        let engine = app.sliders["Silnik mowy"]
        engine.adjust(toNormalizedSliderPosition: 1)
        app.terminate()
        app.launch()
        app.tabBars.buttons["Ustawienia"].tap()
        let name = "Eleven Labs — naturalne głosy neuronowe"
        XCTAssertEqual(engine.value as? String, name)
        XCTAssertTrue(app.buttons["Usuń zapisany klucz"].exists)
        let selected = try XCTUnwrap(app.sliders["Głos"].value as? String)
        try vo.enable()
        try focusEngine(engine, reader: vo)
        let service = try vo.currentSpeech().utterance
        XCTAssertTrue(service.contains(name), service)
        let spoken = try vo.moveForward().utterance
        XCTAssertTrue(spoken.contains(selected), spoken)
        print("Po restarcie: \(service) → \(spoken).")
    }

    func testElevenPoRestarcieZVoiceOver() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(pl)", "-AppleLocale", "pl_PL"]
        let vo = XCUIDevice.shared.voiceOverService
        let previous = vo.isEnabled
        if previous { try vo.disable() }
        defer {
            if previous && !vo.isEnabled { try? vo.enable() }
            if !previous && vo.isEnabled { try? vo.disable() }
        }
        app.launch()
        app.tabBars.buttons["Ustawienia"].tap()
        let resume = app.buttons["wznowOstatniaSesje"]
        try XCTSkipUnless(resume.exists && (resume.value as? String) == "Próba krótkiego czytania ElevenLabs", "Brak przygotowanej sesji odbiorowej.")
        let engine = app.sliders["Silnik mowy"]
        XCTAssertEqual(engine.value as? String, "Eleven Labs — naturalne głosy neuronowe")
        let secret = app.secureTextFields["Klucz API Eleven Labs"]
        XCTAssertTrue(secret.exists)
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = "ElevenLabs-ustawienia"
        image.lifetime = .keepAlways
        add(image)
        try app.performAccessibilityAudit(for: [.contrast, .dynamicType, .textClipped])
        try vo.enable()
        let center = CGVector(dx: 0.5, dy: 0.5)
        func focus(_ item: XCUIElement, _ name: String) throws {
            item.coordinate(withNormalizedOffset: center).tap()
            let spoken = try vo.currentSpeech().utterance
            XCTAssertTrue(spoken.localizedCaseInsensitiveContains(name), spoken)
            print("Fokus VoiceOver: \(spoken)")
        }
        try focus(secret, "Klucz API")
        let slider = app.sliders["Głos"]
        let original = try XCTUnwrap(slider.value as? String)
        try focus(slider, "regulacja")
        app.swipeUp()
        let changed = try XCTUnwrap(slider.value as? String)
        XCTAssertNotEqual(original, changed)
        XCTAssertTrue(try vo.currentSpeech().utterance.contains(changed))
        app.swipeDown()
        XCTAssertEqual(slider.value as? String, original)
        try vo.disable()
        // Przycisk jest pod regulacjami; XCTest przewija do niego przed aktywacją.
        resume.tap()
        let text = app.textViews["tekstWyniku"]
        XCTAssertTrue(text.waitForExistence(timeout: 6))
        XCTAssertTrue((text.value as? String)?.contains("Amen.") == true)
        XCTAssertTrue(app.buttons["Posłuchaj"].waitForExistence(timeout: 12))
        XCTAssertFalse(app.alerts.firstMatch.exists)
        app.tabBars.buttons["Ustawienia"].tap()
        XCTAssertFalse(resume.exists)
    }

    func testSyntezaINazwiskaZVoiceOver() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(pl)", "-AppleLocale", "pl_PL"]
        app.launch()
        let voice = XCUIDevice.shared.voiceOverService
        let wasEnabled = voice.isEnabled
        if !wasEnabled { try voice.enable() }
        defer { if !wasEnabled { try? voice.disable() } }
        let center = CGVector(dx: 0.5, dy: 0.5)
        func focus(_ element: XCUIElement, _ label: String) throws {
            let banner = XCUIApplication(bundleIdentifier: "com.apple.springboard")
                .descendants(matching: .any)["NotificationShortLookView"]
            for _ in 0..<2 {
                if banner.exists {
                    let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: banner)
                    XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 18), .completed)
                }
                element.coordinate(withNormalizedOffset: center).tap()
                let said = try voice.currentSpeech().utterance
                if said.contains(label) {
                    print("VoiceOver potwierdził: " + label)
                    return
                }
            }
            XCTFail("VoiceOver nie potwierdził elementu: " + label)
        }
        func activate() { app.coordinate(withNormalizedOffset: center).doubleTap() }
        try focus(app.tabBars.buttons["Ustawienia"], "Ustawienia")
        activate()
        let engine = app.sliders["Silnik mowy"]
        try focus(engine, "Silnik mowy")
        let engineName = try XCTUnwrap(engine.value as? String)
        if engine.isEnabled {
            app.swipeUp()
            if engine.value as? String != engineName {
                let selected = try XCTUnwrap(engine.value as? String)
                XCTAssertTrue(try voice.currentSpeech().utterance.localizedCaseInsensitiveContains(selected))
                app.swipeDown()
                XCTAssertEqual(engine.value as? String, engineName)
            }
        }
        let speed = app.sliders["Szybkość mowy"]
        try focus(speed, "regulacja")
        let initial = try XCTUnwrap(Int((speed.value as? String ?? "").prefix(while: \.isNumber)))
        if initial == 100 { app.swipeDown() } else { app.swipeUp() }
        let changed = initial == 100 ? initial - 5 : initial + 5
        XCTAssertEqual(speed.value as? String, "\(changed) procent")
        let spoken = try voice.currentSpeech().utterance
        XCTAssertTrue(spoken.contains("\(changed)"), spoken)
        if initial == 100 { app.swipeUp() } else { app.swipeDown() }
        let slider = app.sliders["Głos"]
        try focus(slider, "regulacja")
        let original = try XCTUnwrap(slider.value as? String)
        app.swipeUp()
        let selected = try XCTUnwrap(slider.value as? String)
        XCTAssertNotEqual(selected, original)
        let announcement = try voice.currentSpeech().utterance
        XCTAssertTrue(announcement.localizedCaseInsensitiveContains(selected), announcement)
        app.swipeDown()
        XCTAssertEqual(slider.value as? String, original)
        try focus(app.buttons["Odsłuchaj próbkę"], "Odsłuchaj próbkę")
        activate()
        XCTAssertTrue(app.buttons["Zatrzymaj próbkę"].waitForExistence(timeout: 3))
        try focus(app.sliders["Głośność"], "regulacja")
        var said = ""
        for _ in 0..<10 {
            said = try voice.moveForward().utterance
            if said.contains("Autorzy i źródła") { break }
        }
        XCTAssertTrue(said.contains("Autorzy i źródła"), said)
        activate()
        try focus(app.staticTexts["Pomysłodawca i autor wersji Windows: Grzegorz Przystupa"], "Grzegorz Przystupa")
        XCTAssertTrue(try voice.moveForward().utterance.contains("Mieczysław Bąk"))
        XCTAssertTrue(try voice.moveForward().utterance.localizedCaseInsensitiveContains("GitHub"))
    }

    func testUstawieniaCzytaniaZMowa() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(pl)", "-AppleLocale", "pl_PL"]
        app.launch()
        let voice = XCUIDevice.shared.voiceOverService
        let enabled = voice.isEnabled
        if !enabled { try voice.enable() }
        defer { if !enabled { try? voice.disable() } }
        let center = CGVector(dx: 0.5, dy: 0.5)
        app.buttons["Wielkość tekstu Biblii"].coordinate(withNormalizedOffset: center).tap()
        XCTAssertTrue(try voice.currentSpeech().utterance.contains("Wielkość tekstu Biblii"))
        app.coordinate(withNormalizedOffset: center).doubleTap()
        let slider = app.sliders["Wielkość tekstu Biblii"]
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        slider.coordinate(withNormalizedOffset: center).tap()
        let headerSpeech = try voice.moveBackward().utterance
        XCTAssertTrue(headerSpeech.contains("Wielkość tekstu Biblii") && headerSpeech.localizedCaseInsensitiveContains("nagłówek"), headerSpeech)
        print("Nagłówek: \(headerSpeech)")
        let speech = try voice.moveForward().utterance
        XCTAssertTrue(speech.contains("Wielkość tekstu Biblii") && speech.contains("regulacja"), speech)
        let original = try XCTUnwrap(slider.value as? String)
        let maximum = original == "Bardzo duży"
        if maximum { app.swipeDown() } else { app.swipeUp() }
        let changed = try voice.currentSpeech().utterance
        if maximum { app.swipeUp() } else { app.swipeDown() }
        XCTAssertEqual(slider.value as? String, original)
        print("VoiceOver, ustawienia: \(speech) → \(changed) → \(try voice.currentSpeech().utterance)")
        XCTAssertFalse(changed.isEmpty)
    }

    func testEwangelieNarodzeniaZVoiceOver() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        let voice = XCUIDevice.shared.voiceOverService
        let wasEnabled = voice.isEnabled
        if wasEnabled { try voice.disable() }
        defer {
            if wasEnabled && !voice.isEnabled { try? voice.enable() }
            if !wasEnabled && voice.isEnabled { try? voice.disable() }
        }
        app.launchArguments = ["-AppleLanguages", "(pl)", "-AppleLocale", "pl_PL"]
        app.launch()
        let wheels = app.pickerWheels.allElementsBoundByIndex
        XCTAssertEqual(wheels.count, 3)
        wheels[2].adjust(toPickerWheelValue: "2026")
        wheels[0].adjust(toPickerWheelValue: "grudzień")
        wheels[1].adjust(toPickerWheelValue: "25")
        let slider = app.sliders["Część liturgii"]
        slider.adjust(toNormalizedSliderPosition: 1)
        try voice.enable()
        let center = CGVector(dx: 0.5, dy: 0.5)
        slider.coordinate(withNormalizedOffset: center).tap()
        let choice = try voice.currentSpeech().utterance
        XCTAssertTrue(choice.contains("Ewangelia") && choice.contains("regulacja"), choice)
        app.buttons["Czytaj"].coordinate(withNormalizedOffset: center).tap()
        app.coordinate(withNormalizedOffset: center).doubleTap()
        let field = app.textViews["tekstWyniku"]
        XCTAssertTrue(field.waitForExistence(timeout: 60))
        let value = try XCTUnwrap(field.value as? String)
        for mass in ["MSZA W NOCY", "MSZA O ŚWICIE", "MSZA W DZIEŃ"] { XCTAssertTrue(value.contains(mass), mass) }
        try checkTextFocus(app, voice)
        var utterance = try voice.currentSpeech().utterance
        if utterance.contains("25 grudnia") && !utterance.localizedCaseInsensitiveContains("MSZA W NOCY") {
            utterance = try voice.moveForward().utterance
        }
        XCTAssertTrue(utterance.localizedCaseInsensitiveContains("MSZA W NOCY"), String(utterance.prefix(240)))
        var spokenTitles = [utterance]
        for title in ["MSZA O ŚWICIE", "MSZA W DZIEŃ"] {
            for _ in 0..<24 {
                utterance = try voice.moveForward().utterance
                if utterance.localizedCaseInsensitiveContains(title) { break }
                XCTAssertFalse(utterance.localizedCaseInsensitiveContains("pasek kart"), "Opuszczono tekst przed " + title)
            }
            XCTAssertTrue(utterance.localizedCaseInsensitiveContains(title), "Nie odczytano " + title)
            spokenTitles.append(utterance)
        }
        print("VoiceOver: \(choice); " + spokenTitles.map { String($0.prefix(80)) }.joined(separator: "; "))
    }

    func testPosluchajBezOtwieraniaTekstu() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        // Nadpisanie tylko na czas tego uruchomienia: próba nie zamawia syntezy w chmurze.
        app.launchArguments = ["-AppleLanguages", "(pl)", "-AppleLocale", "pl_PL", "-silnikEleven", "NO"]
        let voice = XCUIDevice.shared.voiceOverService
        let wasEnabled = voice.isEnabled
        if wasEnabled { try voice.disable() }
        defer {
            if wasEnabled && !voice.isEnabled { try? voice.enable() }
            if !wasEnabled && voice.isEnabled { try? voice.disable() }
        }
        app.launch()
        for tab in ["Liturgia", "Czytaj Biblię"] {
            app.tabBars.buttons[tab].tap()
            if tab == "Liturgia" {
                let wheels = app.pickerWheels.allElementsBoundByIndex
                wheels[2].adjust(toPickerWheelValue: "2026")
                wheels[0].adjust(toPickerWheelValue: "grudzień")
                wheels[1].adjust(toPickerWheelValue: "25")
                app.sliders["Część liturgii"].adjust(toNormalizedSliderPosition: 1)
            }
            let listen = app.buttons["Posłuchaj"]
            let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: listen)
            XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 25), .completed)
            if tab == "Czytaj Biblię" { app.sliders["Wybierz rozdział"].adjust(toNormalizedSliderPosition: 1) }
            let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            image.name = "Posłuchaj — " + tab
            image.lifetime = .keepAlways
            add(image)
            try voice.enable()
            let center = CGVector(dx: 0.5, dy: 0.5)
            listen.coordinate(withNormalizedOffset: center).tap()
            let label = try voice.currentSpeech().utterance
            XCTAssertTrue(label.contains("Posłuchaj") && label.localizedCaseInsensitiveContains("przycisk"), label)
            app.coordinate(withNormalizedOffset: center).doubleTap()
            let pause = app.buttons["Wstrzymaj czytanie"]
            XCTAssertTrue(pause.waitForExistence(timeout: 40))
            let text = try XCTUnwrap(app.textViews["tekstWyniku"].value as? String)
            XCTAssertTrue(text.contains(tab == "Liturgia" ? "MSZA W NOCY" : "Rodzaju"))
            let transportFocus = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                let speech = (try? voice.currentSpeech().utterance) ?? ""
                return speech.contains("Zatrzymaj czytanie") || speech.contains("Wstrzymaj czytanie")
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [transportFocus], timeout: 6), .completed)
            let focus = try voice.currentSpeech().utterance
            print("\(tab): \(label); po otwarciu: \(focus.prefix(100))")
            try voice.disable()
            pause.tap()
            app.buttons["Wznów czytanie"].tap()
            XCTAssertTrue(pause.waitForExistence(timeout: 5))
            app.navigationBars.buttons.firstMatch.tap()
            if tab == "Liturgia" {
                app.sliders["Część liturgii"].adjust(toNormalizedSliderPosition: 0.6)
            }
            try voice.enable()
            app.buttons["Czytaj"].coordinate(withNormalizedOffset: center).tap()
            app.coordinate(withNormalizedOffset: center).doubleTap()
            try checkTextFocus(app, voice)
            try voice.disable()
            XCTAssertFalse(pause.exists)
            if tab == "Liturgia" {
                let psalm = try XCTUnwrap(app.textViews["tekstWyniku"].value as? String)
                XCTAssertTrue(psalm.contains("PSALM") && !psalm.contains("EWANGELIA"))
            }
            app.navigationBars.buttons.firstMatch.tap()
            listen.tap()
            XCTAssertTrue(pause.waitForExistence(timeout: 7))
            app.buttons["Zatrzymaj czytanie"].tap()
            XCTAssertTrue(app.buttons["Posłuchaj"].exists)
            app.navigationBars.buttons.firstMatch.tap()
        }
    }

    func testNumeryWersetowGlosIPamiec() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(pl)", "-AppleLocale", "pl_PL", "-silnikEleven", "NO"]
        let voice = XCUIDevice.shared.voiceOverService
        let wasEnabled = voice.isEnabled
        if wasEnabled { try voice.disable() }
        defer {
            if wasEnabled && !voice.isEnabled { try? voice.enable() }
            if !wasEnabled && voice.isEnabled { try? voice.disable() }
        }
        let numbers = app.switches["Odczytuj numery wersetów"]
        func openSettings() {
            app.launch()
            app.tabBars.buttons["Ustawienia"].tap()
            for _ in 0..<6 where !numbers.isHittable { app.scrollViews.firstMatch.swipeUp() }
        }
        openSettings()
        let original = try XCTUnwrap(numbers.value as? String)
        defer {
            if voice.isEnabled { try? voice.disable() }
            if numbers.exists && numbers.value as? String != original { numbers.tap() }
        }
        let center = CGVector(dx: 0.5, dy: 0.5)
        try voice.enable()
        numbers.coordinate(withNormalizedOffset: center).tap()
        let speech = try voice.currentSpeech().utterance
        print("Numery wersetów: " + speech)
        XCTAssertTrue(speech.contains("Odczytuj numery wersetów"), speech)
        app.coordinate(withNormalizedOffset: center).doubleTap()
        let changed = try XCTUnwrap(numbers.value as? String)
        XCTAssertNotEqual(changed, original)
        try voice.disable()
        app.terminate()
        openSettings()
        XCTAssertEqual(numbers.value as? String, changed)
    }

    func testGestyDatyICzytanieZPowrotem() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(pl)", "-AppleLocale", "pl_PL", "-silnikEleven", "NO"]
        app.launch()
        let voice = XCUIDevice.shared.voiceOverService
        let initiallyEnabled = voice.isEnabled
        if !initiallyEnabled { try voice.enable() }
        defer { if !initiallyEnabled { try? voice.disable() } }
        let center = CGVector(dx: 0.5, dy: 0.5)
        for (index, name) in ["Wybierz miesiąc", "Wybierz dzień", "Wybierz rok"].enumerated() {
            let wheel = app.pickerWheels.element(boundBy: index)
            wheel.coordinate(withNormalizedOffset: center).tap()
            let speech = try voice.currentSpeech().utterance
            XCTAssertTrue(speech.contains(name) && speech.contains("regulacja"), speech)
            let initial = try XCTUnwrap(wheel.value as? String)
            // Z ostatniej pozycji zaczynamy w dół, żeby nie gestykulować poza zakresem.
            let atEnd = speech.range(of: #"(\d+) z\s+\1$"#, options: .regularExpression) != nil
            if atEnd { app.swipeDown() } else { app.swipeUp() }
            XCTAssertNotEqual(wheel.value as? String, initial)
            print("Regulacja \(name): \(try voice.currentSpeech().utterance)")
            if atEnd { app.swipeUp() } else { app.swipeDown() }
            XCTAssertEqual(wheel.value as? String, initial)
        }
        app.buttons["Czytaj"].coordinate(withNormalizedOffset: center).tap()
        app.coordinate(withNormalizedOffset: center).doubleTap()
        try checkTextFocus(app, voice)
        returnFromReader(app)
        XCTAssertTrue(app.buttons["Posłuchaj"].waitForExistence(timeout: 5))
        app.buttons["Posłuchaj"].coordinate(withNormalizedOffset: center).tap()
        app.coordinate(withNormalizedOffset: center).doubleTap()
        let pause = app.buttons["Wstrzymaj czytanie"]
        XCTAssertTrue(pause.waitForExistence(timeout: 8))
        pause.coordinate(withNormalizedOffset: center).tap()
        XCTAssertTrue(try voice.currentSpeech().utterance.contains("Wstrzymaj czytanie"))
        XCTAssertTrue(try voice.moveForward().utterance.contains("Czytaj od początku"))
        XCTAssertTrue(pause.exists)
        returnFromReader(app)
        XCTAssertTrue(app.pickerWheels.firstMatch.waitForExistence(timeout: 5))
    }

    func testMowaNaPieciuKartach() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(pl)", "-AppleLocale", "pl_PL"]
        app.launch()
        let voice = XCUIDevice.shared.voiceOverService
        let initiallyEnabled = voice.isEnabled
        if !initiallyEnabled { try voice.enable() }
        defer { if !initiallyEnabled { try? voice.disable() } }
        var transcript: [String] = []
        defer {
            let attachment = XCTAttachment(string: transcript.joined(separator: "\n"))
            attachment.name = "Komunikaty rzeczywistej usługi VoiceOver"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        func record(_ output: String, contains expected: String) {
            transcript.append(output)
            print("VoiceOver: \(output)")
            XCTAssertTrue(output.localizedCaseInsensitiveContains(expected), "Oczekiwano: \(expected); odczytano: \(output)")
        }
        func focus(_ element: XCUIElement, _ name: String) throws {
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            record(try voice.currentSpeech().utterance, contains: name)
        }

        try focus(app.pickerWheels.element(boundBy: 0), "Wybierz miesiąc")
        record(try voice.moveForward().utterance, contains: "Wybierz dzień")
        record(try voice.moveForward().utterance, contains: "Wybierz rok")
        let part = app.sliders["Część liturgii"]
        try focus(part, "Cała liturgia")
        app.swipeUp()
        record(try voice.currentSpeech().utterance, contains: "Pierwsze czytanie")
        app.swipeDown()
        record(try voice.currentSpeech().utterance, contains: "Cała liturgia")
        let tabTitles = ["Liturgia", "Czytaj Biblię", "Losuj cytat", "Wyszukaj", "Ustawienia"]
        for (index, title) in tabTitles.enumerated() {
            let tab = app.tabBars.buttons[title]
            try focus(tab, title)
            let output = (transcript.last ?? "").components(separatedBy: .whitespacesAndNewlines)
                .filter { !$0.isEmpty }.joined(separator: " ")
            XCTAssertTrue(output.contains("\(index + 1) z 5") || output.contains("\(index + 1) of 5"), output)
            if index > 0 {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleTap()
                XCTAssertTrue(tab.isSelected, title)
                let first: XCUIElement
                let value: String
                switch index {
                case 1: first = app.sliders["Co chcesz czytać"]; value = "Cała Biblia"
                case 2: first = app.sliders["Kategoria cytatu"]; value = "Losowo"
                case 3: first = app.textFields["Słowa kluczowe"]; value = "Słowa kluczowe"
                default: first = app.sliders["Głos"]; value = "Głos"
                }
                try focus(first, value)
            }
        }
    }
}
#endif
