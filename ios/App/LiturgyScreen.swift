import UIKit

/// Systemowe koło daty. Każda kolumna jest osobną regulacją VoiceOver.
final class CalendarWheels: UIPickerView, UIPickerViewDataSource, UIPickerViewAccessibilityDelegate {
    private(set) var date: ReadingDate
    let years: ClosedRange<Int>
    private let names = ["Wybierz miesiąc", "Wybierz dzień", "Wybierz rok"]
    var changed: (() -> Void)?

    init(today: ReadingDate = ReadingDate()) {
        date = today
        years = 2000...max(2000, today.year + 1)
        super.init(frame: .zero)
        dataSource = self
        delegate = self
        selectRow(date.month - 1, inComponent: 0, animated: false)
        selectRow(date.day - 1, inComponent: 1, animated: false)
        selectRow(date.year - years.lowerBound, inComponent: 2, animated: false)
    }
    required init?(coder: NSCoder) { nil }

    func numberOfComponents(in pickerView: UIPickerView) -> Int { names.count }
    func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int {
        switch component {
        case 0: return 12
        case 1: return date.lastDay
        default: return years.count
        }
    }
    func pickerView(_ pickerView: UIPickerView, titleForRow row: Int, forComponent component: Int) -> String? {
        switch component {
        case 0: return ReadingDate.months[row]
        case 1: return String(row + 1)
        default: return String(years.lowerBound + row)
        }
    }
    func pickerView(_ pickerView: UIPickerView, accessibilityLabelForComponent component: Int) -> String? {
        names[component]
    }
    func pickerView(_ pickerView: UIPickerView, widthForComponent component: Int) -> CGFloat {
        pickerView.bounds.width * [0.45, 0.18, 0.32][component]
    }
    func pickerView(_ pickerView: UIPickerView, didSelectRow row: Int, inComponent component: Int) {
        let oldLimit = date.lastDay
        switch component {
        case 0: date.month = row + 1
        case 1: date.day = row + 1
        default: date.year = years.lowerBound + row
        }
        date.clampDay()
        if oldLimit != date.lastDay {
            reloadComponent(1)
            selectRow(date.day - 1, inComponent: 1, animated: false)
        }
        changed?()
    }

    func adjust(_ component: Int, _ row: Int) {
        selectRow(row, inComponent: component, animated: false)
        pickerView(self, didSelectRow: row, inComponent: component)
    }

    func restore(_ value: ReadingDate) {
        date = value
        reloadComponent(1)
        selectRow(date.month - 1, inComponent: 0, animated: false)
        selectRow(date.day - 1, inComponent: 1, animated: false)
        selectRow(date.year - years.lowerBound, inComponent: 2, animated: false)
    }
}

extension BibleService {
    /// Ostatnia pełna liturgia dzisiejszego dnia; starej nigdy nie podajemy jako dzisiejszej.
    static var cacheURL: URL { URL.cachesDirectory.appendingPathComponent("liturgia-dnia.json") }

    static func cached(for date: ReadingDate, at url: URL = cacheURL) -> Reading? {
        guard let data = try? Data(contentsOf: url),
              let reading = try? JSONDecoder().decode(Reading.self, from: data),
              reading.name == "\(date.iso) - \(Part.all.rawValue)", !reading.text.isEmpty else { return nil }
        return reading
    }

    static func save(_ reading: Reading, date: ReadingDate, at url: URL = cacheURL) {
        guard date == ReadingDate(), reading.name == "\(date.iso) - \(Part.all.rawValue)" else { return }
        try? JSONEncoder().encode(reading).write(to: url, options: .atomic)
    }

    func reminderReading(for date: ReadingDate, at url: URL = Self.cacheURL) async throws -> Reading {
        if let value = Self.cached(for: date, at: url) { return value }
        let value = try await liturgy(date, .all)
        Self.save(value, date: date, at: url)
        return value
    }
}

final class LiturgyScreen: FormScreen {
    private var openOnAppearance = false
    func prepareForReminder() { openOnAppearance = true }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard openOnAppearance else { return }
        openOnAppearance = false
        openReminder()
    }

    private func openReminder() {
        let today = ReadingDate()
        let retry: () -> Void = { [weak self] in self?.openReminder() }
        perform("Otwieranie dzisiejszej liturgii…", retry: retry) { [self] in
            var value = try await service.reminderReading(for: today)
            value.origin = .liturgy(today, .all)
            guard visible else { return }
            let reader = TextScreen(reading: value)
            reader.reminderDate = today
            reader.onSave = { [weak self] in self?.export(value) }
            navigationController?.pushViewController(reader, animated: !UIAccessibility.isReduceMotionEnabled)
        }
    }

    private let wheels = CalendarWheels()
    private let largeDate = ["Wybierz miesiąc", "Wybierz dzień", "Wybierz rok"].map { ChoiceSlider($0) }
    private var part = Part.all
    private let partSlider = ChoiceSlider("Część liturgii")
    private var resumeButton = UIButton()
    private var reopen = UIButton()

    override func configure() {
        resumeButton = button("Wznów ostatnie czytanie") { [weak self] in self?.resumeLastReading() }
        resumeButton.accessibilityIdentifier = "ostatnieCzytanie"
        resumeButton.accessibilityLabel = "Wznów ostatnie czytanie"
        fields.insertArrangedSubview(resumeButton, at: 1)
        wheels.changed = { [weak self] in
            self?.clearResult()
            self?.refresh()
        }
        choices.addArrangedSubview(wheels)
        for (component, slider) in largeDate.enumerated() {
            addChoice(slider) { [weak self] row in self?.wheels.adjust(component, row) }
        }
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) {
            (screen: LiturgyScreen, _: UITraitCollection) in screen.refresh()
        }
        addChoice(partSlider) { [weak self] i in
            self?.part = Part.allCases[i]
            self?.clearResult()
            self?.refresh()
        }
        button("Czytaj") { [weak self] in self?.load(.read) }
        button("Posłuchaj") { [weak self] in self?.load(.listen) }
        addSleepTimer()
        button("Zapisz do pliku tekstowego") { [weak self] in self?.load(.save) }
        reopen = button("Otwórz pobrany tekst") { [weak self] in self?.openReading() }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let saved = ReadingBookmark.load()?.0
        resumeButton.isHidden = saved == nil
        resumeButton.configuration?.subtitle = saved?.title
        resumeButton.subtitleLabel?.numberOfLines = 0
        resumeButton.accessibilityValue = saved?.title
    }

    private func resumeLastReading() {
        guard !busy, let saved = bookmarkForResume() else { return }
        let value = saved.original
        switch value.origin {
        case .bible(let code, let chapters, let selected):
            guard let tabs = tabBarController, let controllers = tabs.viewControllers, controllers.indices.contains(1),
                  let nav = controllers[1] as? UINavigationController,
                  let bible = nav.viewControllers.first as? BibleScreen else { return }
            nav.popToRootViewController(animated: false)
            bible.restore(value, code: code, chapters: chapters, selected: selected)
            tabs.selectedIndex = 1
        case .liturgy(let date, let section):
            wheels.restore(date)
            part = section
            display(value, action: .listen)
            refresh()
        case nil:
            // Starsza sesja Eleven Labs nie przechowywała ustawień formularza.
            let reader = TextScreen(reading: value)
            reader.resumeOnOpen = true
            reader.onSave = { [weak self] in self?.export(value) }
            navigationController?.pushViewController(reader, animated: !UIAccessibility.isReduceMotionEnabled)
        }
    }

    override func refresh() {
        let large = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        wheels.isHidden = large
        for slider in largeDate {
            slider.caption.isHidden = !large
            slider.isHidden = !large
        }
        let date = wheels.date
        largeDate[0].show(ReadingDate.months, index: date.month - 1)
        largeDate[1].show((1...date.lastDay).map(String.init), index: date.day - 1)
        largeDate[2].show(wheels.years.map(String.init), index: date.year - wheels.years.lowerBound)
        partSlider.show(Part.allCases.map(\.rawValue), index: Part.allCases.firstIndex(of: part) ?? 0)
        reopen.isHidden = reading == nil
    }

    private func load(_ action: ReadingAction) {
        let date = wheels.date, selectedPart = part
        loadReading(action, message: "Pobieranie czytań…") { [self] in
            wheels.isUserInteractionEnabled = false
            wheels.accessibilityElementsHidden = true
            defer {
                wheels.isUserInteractionEnabled = true
                wheels.accessibilityElementsHidden = false
            }
            let value = try await service.liturgy(date, selectedPart)
            if selectedPart == .all { BibleService.save(value, date: date) }
            return value
        }
    }
}
