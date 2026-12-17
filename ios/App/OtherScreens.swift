import UIKit

final class BibleScreen: FormScreen {
    private let scopes = ["Cała Biblia", "Stary Testament", "Nowy Testament"]
    private var scope = 0
    private var books = Book.all
    private var selectedBook = 0
    private var chapters: [Int] = []
    private var selectedChapter = 0
    private var cache: [Book: [Int]] = [:]
    private let scopeSlider = ChoiceSlider("Co chcesz czytać")
    private let bookSlider = BookSlider("Wybierz księgę")
    // Po regulacji VoiceOver odczytuje samą wartość, bez etykiety suwaka.
    private let chapterSlider = ChoiceSlider("Wybierz rozdział") { value in
        Int(value) == nil ? value : "Rozdział \(value)"
    }
    private var chapterTask: Task<Void, Never>?
    private var loader: BookLoader?
    private var focusRequested = false
    private var pendingResume: Reading?
    private var cancel = UIButton()
    private var read = UIButton(), listen = UIButton(), save = UIButton(), retry = UIButton()

    override func configure() {
        addChoice(scopeSlider) { [weak self] i in
            guard let self else { return }
            scope = i
            books = Book.all.filter { i == 0 || $0.newTestament == (i == 2) }
            selectedBook = 0
            loadChapters()
        }
        addChoice(bookSlider) { [weak self] i in
            self?.selectedBook = i
            self?.loadChapters()
        }
        bookSlider.accessibilityHint = "Stuknij dwukrotnie, aby przejść do wyboru rozdziału."
        bookSlider.openChapters = { [weak self] in
            guard let self else { return }
            if chapters.isEmpty && chapterTask == nil { loadChapters() }
            focusRequested = true
            focusChapterIfReady()
        }
        addChoice(chapterSlider) { [weak self] i in
            self?.selectedChapter = i
            self?.clearResult()
            self?.refresh()
        }
        cancel = button("Anuluj pobieranie") { [weak self] in self?.cancelOperation() }
        read = button("Czytaj") { [weak self] in self?.load(.read) }
        listen = button("Posłuchaj") { [weak self] in self?.load(.listen) }
        addSleepTimer()
        save = button("Zapisz do pliku tekstowego") { [weak self] in self?.load(.save) }
        retry = button("Pobierz listę rozdziałów ponownie") { [weak self] in self?.loadChapters() }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if let value = pendingResume {
            pendingResume = nil
            display(value, action: .listen)
            return
        }
        if chapters.isEmpty && chapterTask == nil { loadChapters() }
    }
    override func refresh() {
        scopeSlider.show(scopes, index: scope)
        bookSlider.show(books.map(\.name), index: selectedBook)
        let names = chapters.map { $0 == 0 ? "Wstęp" : String($0) }
        chapterSlider.show(chapters.isEmpty ? [] : ["Całość"] + names, index: selectedChapter)
        cancel.isHidden = !busy
        listen.isEnabled = !chapters.isEmpty
        read.isEnabled = !chapters.isEmpty
        save.isEnabled = !chapters.isEmpty
        retry.isHidden = !chapters.isEmpty || chapterTask != nil
    }

    private func focusChapterIfReady() {
        guard focusRequested, chapterTask == nil else { return }
        focusRequested = false
        guard visible, chapterSlider.isEnabled else { return }
        if UIAccessibility.isVoiceOverRunning {
            guard bookSlider.accessibilityElementIsFocused() else { return }
            UIAccessibility.post(notification: .layoutChanged, argument: chapterSlider)
        } else if bookSlider.isFocused {
            UIFocusSystem.focusSystem(for: self)?.requestFocusUpdate(to: chapterSlider)
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if presentedViewController is SleepTimerScreen { return }
        focusRequested = false
        if busy { cancelOperation() }
    }

    func restore(_ value: Reading, code: String, chapters numbers: [Int], selected: Int?) {
        loadViewIfNeeded()
        guard let index = Book.all.firstIndex(where: { $0.code == code }) else { return }
        scope = 0
        books = Book.all
        selectedBook = index
        cache[books[index]] = numbers
        loadChapters()
        selectedChapter = selected.flatMap { numbers.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
        // Zmiana karty kończy się asynchronicznie. Nie otwieraj czytnika poza oknem.
        pendingResume = value
        refresh()
    }

    private func loadChapters() {
        let book = books[selectedBook]
        focusRequested = false
        loader = nil
        chapterTask?.cancel()
        chapterTask = nil
        clearResult()
        selectedChapter = 0
        chapters = cache[book] ?? []
        refresh()
        guard chapters.isEmpty else { return }
        status.text = "Pobieranie listy rozdziałów…"
        chapterTask = Task {
            do {
                try await Task.sleep(nanoseconds: 300_000_000)
                let source = try await BookLoader.open(book, service: service)
                try Task.checkCancellation()
                loader = source
                cache[book] = source.numbers
                chapters = source.numbers
                status.text = "Wybierz księgę i rozdział."
            } catch {
                guard !Task.isCancelled else { return }
                let message = (error as? ReaderError)?.message ?? "Nie udało się pobrać rozdziałów. Sprawdź połączenie."
                status.text = message
                if visible { UIAccessibility.post(notification: .announcement, argument: message) }
            }
            chapterTask = nil
            refresh()
            focusChapterIfReady()
        }
        retry.isHidden = true
    }
    private func load(_ action: ReadingAction) {
        guard !busy, !chapters.isEmpty, (0...chapters.count).contains(selectedChapter) else { return }
        let chapter = selectedChapter == 0 ? nil : chapters[selectedChapter - 1]
        let source = loader ?? BookLoader(book: books[selectedBook], numbers: chapters, service: service)
        loader = source
        let message = chapter == nil ? "Pobieranie całej księgi…" : "Pobieranie rozdziału…"
        loadReading(action, message: message, reuse: true) { [self] in
            if chapter == nil {
                cancel.isHidden = false
                cancel.isEnabled = true
            }
            return try await source.load(chapter) { status.text = $0 }
        }
    }
}

final class QuoteScreen: FormScreen {
    private var index = 0
    private let category = ChoiceSlider("Kategoria cytatu")
    private var draw = UIButton(), save = UIButton(), back = UIButton()
    private var reopen = UIButton()
    override func configure() {
        addChoice(category) { [weak self] i in
            self?.index = i
            self?.refresh()
        }
        draw = button("Losuj cytat") { [weak self] in self?.load() }
        reopen = button("Otwórz wylosowany cytat") { [weak self] in self?.openReading(.onDemand) }
        save = button("Zapisz do pliku tekstowego") { [weak self] in
            if let self, let reading { export(reading) }
        }
        back = button("Powrót") { [weak self] in
            guard let self else { return }
            clearResult()
            refresh()
            UIAccessibility.post(notification: .layoutChanged, argument: category)
        }
    }
    override func refresh() {
        category.show(BibleService.categories, index: index)
        category.isHidden = reading != nil
        category.caption.isHidden = category.isHidden
        draw.configuration?.title = reading == nil ? "Losuj cytat" : "Losuj ponownie"
        back.isHidden = reading == nil
        reopen.isHidden = reading == nil
        save.isHidden = reading == nil
    }
    private func load() {
        perform("Losowanie cytatu…") { [self] in
            let value = try await service.quote(BibleService.categories[index])
            display(value, action: .offerListening)
        }
    }
}

final class SearchScreen: FormScreen, UITextFieldDelegate {
    private let query = UITextField()
    private var previous = UIButton(), nextButton = UIButton(), save = UIButton()
    private var reopen = UIButton()
    private var phrase = ""
    private var number = 0
    private var page: SearchPage?

    override func configure() {
        let label = UILabel()
        label.font = .preferredFont(forTextStyle: .body)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.text = "Słowa kluczowe"
        label.isAccessibilityElement = false
        label.accessibilityElementsHidden = true
        choices.addArrangedSubview(label)
        query.accessibilityLabel = "Słowa kluczowe"
        query.font = .preferredFont(forTextStyle: .body)
        query.adjustsFontForContentSizeCategory = true
        query.borderStyle = .roundedRect
        query.layer.cornerRadius = 7
        query.layer.borderWidth = 1
        query.layer.borderColor = BookStyle.track.resolvedColor(with: traitCollection).cgColor
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) {
            (screen: SearchScreen, _: UITraitCollection) in
            screen.query.layer.borderColor = BookStyle.track.resolvedColor(with: screen.traitCollection).cgColor
        }
        query.returnKeyType = .search
        query.autocorrectionType = .no
        query.delegate = self
        addControl(query, to: choices)
        button("Szukaj") { [weak self] in self?.firstPage() }
        reopen = button("Otwórz wyniki") { [weak self] in self?.openReading() }
        previous = button("Poprzednia strona") { [weak self] in
            guard let self, let url = page?.previous else { return }
            load(phrase, url, number - 1)
        }
        nextButton = button("Następna strona") { [weak self] in
            guard let self, let url = page?.next else { return }
            load(phrase, url, number + 1)
        }
        save = button("Zapisz do pliku tekstowego") { [weak self] in
            if let self, let reading { export(reading) }
        }
    }
    override func refresh() {
        previous.isEnabled = page?.previous != nil
        nextButton.isEnabled = page?.next != nil
        save.isEnabled = reading != nil
        reopen.isHidden = reading == nil
    }
    func textFieldShouldReturn(_ textField: UITextField) -> Bool { firstPage(); return false }
    override func openReading(_ mode: TextScreen.Mode = .text) {
        guard let page, !page.items.isEmpty else { return }
        let list = SearchResultsScreen()
        list.title = "Wyniki dla: „\(phrase)” — strona \(number)"
        list.hits = page.items
        navigationController?.pushViewController(list, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    private func firstPage() {
        query.resignFirstResponder()
        load((query.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines), nil, 1)
    }
    private func load(_ input: String, _ url: URL?, _ index: Int) {
        perform("Wyszukiwanie w Biblii…") { [self] in
            let results = try await service.search(input, page: url)
            page = results
            phrase = input
            number = index
            clearResult()
            guard !results.items.isEmpty else { throw ReaderError("Brak wyników dla: „\(input)”.") }
            let title = "Wyniki dla: „\(input)” — strona \(index)"
            let text = ([title] + results.items.map(\.text) + [BibleService.source]).joined(separator: "\n\n")
            display(Reading(name: "Wyniki wyszukiwania - strona \(index)", text: text))
        }
    }
}

/// Każde trafienie ma własne akcje; powrót z czytnika zachowuje listę i jej przewinięcie.
final class SearchResultsScreen: FormScreen {
    var hits: [SearchHit] = []
    private var chapterCache: [SearchHit.Chapter: [Reading]] = [:]
    private weak var returnFocus: UIButton?

    override func configure() {
        choices.isHidden = true
        navigationItem.title = "Wyniki"
        for (index, hit) in hits.enumerated() {
            let card = UIStackView()
            card.axis = .vertical
            card.spacing = 10
            card.directionalLayoutMargins = .init(top: 16, leading: 14, bottom: 14, trailing: 14)
            card.isLayoutMarginsRelativeArrangement = true
            card.backgroundColor = BookStyle.surface
            card.layer.cornerRadius = 16
            fields.addArrangedSubview(card)
            heading(hit.title, in: card)
            let excerpt = UILabel()
            excerpt.font = .preferredFont(forTextStyle: .body)
            excerpt.adjustsFontForContentSizeCategory = true
            excerpt.numberOfLines = 0
            excerpt.textColor = BookStyle.ink
            excerpt.text = hit.excerpt
            card.addArrangedSubview(excerpt)
            guard hit.chapter != nil else {
                let info = UILabel()
                info.font = .preferredFont(forTextStyle: .footnote)
                info.adjustsFontForContentSizeCategory = true
                info.numberOfLines = 0
                info.text = "Brak odnośnika do rozdziału."
                card.addArrangedSubview(info)
                continue
            }
            let actions = UIStackView()
            actions.spacing = 8
            actions.axis = .vertical
            card.addArrangedSubview(actions)
            for (name, action) in [("Czytaj cały rozdział", ReadingAction.read), ("Posłuchaj całego rozdziału", .listen)] {
                let control = button(name, in: actions) { [weak self] in self?.open(hit, action: action) }
                control.accessibilityLabel = "\(name), \(hit.title), wynik \(index + 1)"
                control.accessibilityIdentifier = "wynik-\(index + 1)-" + (action == .read ? "czytaj" : "sluchaj")
                control.addAction(UIAction { [weak self, weak control] _ in self?.returnFocus = control }, for: .touchUpInside)
            }
        }
    }

    private func open(_ hit: SearchHit, action: ReadingAction) {
        guard let chapter = hit.chapter else { return }
        clearResult()
        loadReading(action, message: "Pobieranie rozdziału…") { [self] in
            if let cached = chapterCache[chapter] { return try hit.matchingChapter(in: cached) }
            let candidates = try await service.chaptersForSearch(chapter)
            chapterCache[chapter] = candidates
            return try hit.matchingChapter(in: candidates)
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if let returnFocus {
            UIAccessibility.post(notification: .screenChanged, argument: returnFocus)
            self.returnFocus = nil
        }
    }
}
