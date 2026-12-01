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
    private let bookSlider = ChoiceSlider("Wybierz księgę")
    private let chapterSlider = ChoiceSlider("Wybierz rozdział")
    private var chapterTask: Task<Void, Never>?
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
        addChoice(chapterSlider) { [weak self] i in
            self?.selectedChapter = i
            self?.clearResult()
            self?.refresh()
        }
        read = button("Czytaj") { [weak self] in self?.load(.read) }
        listen = button("Posłuchaj") { [weak self] in self?.load(.listen) }
        save = button("Zapisz do TXT") { [weak self] in self?.load(.save) }
        retry = button("Pobierz listę rozdziałów ponownie") { [weak self] in self?.loadChapters() }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if chapters.isEmpty && chapterTask == nil { loadChapters() }
    }
    override func refresh() {
        scopeSlider.show(scopes, index: scope)
        bookSlider.show(books.map(\.name), index: selectedBook)
        chapterSlider.show(chapters.map { $0 == 0 ? "0 — Wstęp" : String($0) }, index: selectedChapter)
        listen.isEnabled = !chapters.isEmpty
        read.isEnabled = !chapters.isEmpty
        save.isEnabled = !chapters.isEmpty
        retry.isHidden = !chapters.isEmpty || chapterTask != nil
    }

    private func loadChapters() {
        let book = books[selectedBook]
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
                let numbers = try await service.chapters(book)
                try Task.checkCancellation()
                cache[book] = numbers
                chapters = numbers
                status.text = "Wybierz księgę i rozdział."
            } catch {
                guard !Task.isCancelled else { return }
                let message = (error as? ReaderError)?.message ?? "Nie udało się pobrać rozdziałów. Sprawdź połączenie."
                status.text = message
                if visible { UIAccessibility.post(notification: .announcement, argument: message) }
            }
            chapterTask = nil
            refresh()
        }
        retry.isHidden = true
    }
    private func load(_ action: ReadingAction) {
        guard chapters.indices.contains(selectedChapter) else { return }
        let book = books[selectedBook], chapter = chapters[selectedChapter]
        loadReading(action, message: "Pobieranie rozdziału…") { [self] in
            try await service.chapter(book, chapter)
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
        reopen = button("Otwórz wylosowany cytat") { [weak self] in self?.openReading() }
        save = button("Zapisz do TXT") { [weak self] in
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
            display(value)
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
        save = button("Zapisz do TXT") { [weak self] in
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
    override func openReading(listen: Bool = false) {
        guard let page, let reading else { return }
        let list = SearchResultsScreen()
        list.title = "Wyniki dla: „\(phrase)” — strona \(number)"
        list.hits = page.items
        list.summary = reading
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
    var summary: Reading?
    private var chapterCache: [SearchHit.Chapter: [Reading]] = [:]
    private weak var returnFocus: UIButton?

    override func configure() {
        choices.isHidden = true
        navigationItem.title = "Wyniki"
        let allResults = UIBarButtonItem(image: UIImage(systemName: "doc.plaintext"), style: .plain,
                                         target: self, action: #selector(openSummary))
        allResults.accessibilityLabel = "Czytaj wszystkie wyniki"
        navigationItem.rightBarButtonItem = allResults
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

    @objc private func openSummary() {
        guard let summary else { return }
        returnFocus = nil
        display(summary)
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
