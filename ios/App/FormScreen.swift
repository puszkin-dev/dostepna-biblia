import UIKit
import UniformTypeIdentifiers

enum ReadingAction { case read, listen, offerListening, save }

/// Wspólne zachowanie kart: pobieranie, ogłaszanie stanu i zapis przez systemową aplikację Pliki.
class FormScreen: UIViewController, UIDocumentPickerDelegate {
    let service = BibleService()
    let fields = UIStackView()
    let choices = UIStackView()
    let status = UILabel()
    private let activity = UIActivityIndicatorView(style: .medium)
    private var controls: [UIControl] = []
    private var listeningRequest = UUID()
    private var operationTask: Task<Void, Never>?
    var busy: Bool { operationTask != nil }
    func cancelOperation() { operationTask?.cancel() }
    private var temporaryDirectory: URL?
    private(set) var reading: Reading?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = BookStyle.paper
        view.tintColor = BookStyle.accent
        let scroll = UIScrollView()
        scroll.keyboardDismissMode = .interactive
        scroll.translatesAutoresizingMaskIntoConstraints = false
        fields.translatesAutoresizingMaskIntoConstraints = false
        fields.axis = .vertical
        fields.spacing = 12
        view.addSubview(scroll)
        scroll.addSubview(fields)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: 0),
            fields.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 20),
            fields.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -20),
            fields.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 18),
            fields.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -20),
            fields.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -40)
        ])
        status.font = .preferredFont(forTextStyle: .body)
        status.adjustsFontForContentSizeCategory = true
        status.numberOfLines = 0
        let heading = UILabel()
        heading.font = BookStyle.serif(size: 35, style: .largeTitle, traits: traitCollection, heading: true)
        heading.textColor = BookStyle.ink
        heading.adjustsFontForContentSizeCategory = true
        heading.numberOfLines = 0
        heading.text = title
        heading.accessibilityTraits.insert(.header)
        let header = UIStackView(arrangedSubviews: [heading])
        header.alignment = .center
        header.spacing = 8
        if !(self is ReadingSettings || self is SettingsScreen || self is AboutScreen || self is ReminderSettings || self is SleepTimerScreen) {
            var icon = UIButton.Configuration.gray()
            icon.image = UIImage(systemName: "textformat.size")
            icon.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 21, weight: .medium)
            icon.contentInsets = .zero
            icon.cornerStyle = .capsule
            icon.baseForegroundColor = BookStyle.accent
            let settings = UIButton(configuration: icon, primaryAction: UIAction { [weak self] _ in self?.openSettings() })
            settings.accessibilityLabel = ReadingSize.settingName
            settings.widthAnchor.constraint(equalToConstant: 48).isActive = true
            settings.heightAnchor.constraint(equalToConstant: 48).isActive = true
            header.addArrangedSubview(settings)
        }
        if !(self is ReminderSettings) {
            fields.addArrangedSubview(header)
            fields.setCustomSpacing(20, after: header)
        }
        choices.axis = .vertical
        choices.spacing = 6
        choices.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16)
        choices.isLayoutMarginsRelativeArrangement = true
        choices.backgroundColor = BookStyle.surface
        choices.layer.cornerRadius = 18
        choices.layer.cornerCurve = .continuous
        fields.addArrangedSubview(choices)
        status.textColor = BookStyle.ink
        configure()
        activity.hidesWhenStopped = true
        activity.isAccessibilityElement = false
        let feedback = UIStackView(arrangedSubviews: [activity, status])
        feedback.spacing = 10
        feedback.alignment = .center
        fields.addArrangedSubview(feedback)
        refresh()
    }

    func configure() {}
    func refresh() {}
    func bookmarkForResume() -> ReadingBookmark? {
        guard let (saved, _) = ReadingBookmark.load() else { return nil }
        guard saved.uses(SpeechPreferences()) else {
            let alert = UIAlertController(title: "Wznów ostatnie czytanie",
                message: "Wybierz w ustawieniach poprzedni silnik i głos, aby wznowić to czytanie.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            present(alert, animated: !UIAccessibility.isReduceMotionEnabled)
            return nil
        }
        return saved
    }
    func heading(_ text: String, in stack: UIStackView) {
        let label = UILabel()
        label.text = text
        label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: .headline)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = BookStyle.ink
        label.accessibilityTraits.insert(.header)
        stack.addArrangedSubview(label)
    }

    @objc func openSettings() {
        let settings = ReadingSettings()
        settings.title = ReadingSize.settingName
        navigationController?.pushViewController(settings, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let showsBack = self is ReadingSettings || self is AboutScreen || self is SearchResultsScreen || self is ReminderSettings
        navigationController?.setNavigationBarHidden(!showsBack, animated: animated)
    }

    func addControl(_ control: UIControl, to stack: UIStackView? = nil) {
        controls.append(control)
        (stack ?? fields).addArrangedSubview(control)
        let minimumHeight = control.heightAnchor.constraint(greaterThanOrEqualToConstant: 48)
        // Ukryty element stosu musi móc zwinąć się do zera.
        minimumHeight.priority = UILayoutPriority(999)
        minimumHeight.isActive = true
    }

    @discardableResult
    func button(_ title: String, in stack: UIStackView? = nil, action: @escaping () -> Void) -> UIButton {
        let primary = ["Czytaj", "Losuj cytat", "Szukaj"].contains(title)
        var appearance = primary ? UIButton.Configuration.filled() : UIButton.Configuration.tinted()
        appearance.baseBackgroundColor = BookStyle.accent
        appearance.baseForegroundColor = primary ? BookStyle.onAccent : BookStyle.accent
        appearance.titleLineBreakMode = .byWordWrapping
        let symbols = ["Czytaj": "book", "Posłuchaj": "speaker.wave.2", "Losuj cytat": "quote.bubble", "Szukaj": "magnifyingglass",
                       "Wyłącznik czasowy": "timer", "Wznów ostatnie czytanie": "play.circle",
                       "Zapisz do pliku tekstowego": "square.and.arrow.down"]
        appearance.title = title
        appearance.cornerStyle = .medium
        let button = UIButton(configuration: appearance, primaryAction: UIAction { _ in action() })
        if let symbol = symbols[title] {
            func updateIcon(_ button: UIButton) {
                let large = button.traitCollection.preferredContentSizeCategory.isAccessibilityCategory
                button.configuration?.image = large ? nil : UIImage(systemName: symbol)
                button.configuration?.imagePadding = large ? 0 : 8
            }
            updateIcon(button)
            button.registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) {
                (button: UIButton, _: UITraitCollection) in updateIcon(button)
            }
        }
        button.titleLabel?.numberOfLines = 0
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        addControl(button, to: stack)
        return button
    }

    func addSwitch(_ toggle: UISwitch, label text: String, changed: @escaping () -> Void) {
        let label = UILabel()
        label.text = text
        label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: .body)
        label.adjustsFontForContentSizeCategory = true
        label.isAccessibilityElement = false
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        toggle.setContentHuggingPriority(.required, for: .horizontal)
        toggle.setContentCompressionResistancePriority(.required, for: .horizontal)
        toggle.accessibilityLabel = label.text
        toggle.addAction(UIAction { _ in changed() }, for: .valueChanged)
        let row = UIStackView(arrangedSubviews: [label, toggle])
        func arrangeRow(_ traits: UITraitCollection) {
            let large = traits.preferredContentSizeCategory.isAccessibilityCategory
            row.axis = large ? .vertical : .horizontal
            row.alignment = large ? .leading : .center
        }
        arrangeRow(traitCollection)
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (screen: FormScreen, _: UITraitCollection) in
            arrangeRow(screen.traitCollection)
        }
        row.spacing = 12
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        choices.addArrangedSubview(row)
    }

    func addChoice(_ slider: ChoiceSlider, select: @escaping (Int) -> Void) {
        choices.addArrangedSubview(slider.caption)
        addControl(slider, to: choices)
        slider.onSelect = select
    }

    func addSleepTimer() {
        let control = button("Wyłącznik czasowy") { [weak self] in self?.showSleepTimer() }
        control.accessibilityIdentifier = "wylacznik"
        sleepTimerButton = control
        NotificationCenter.default.addObserver(self, selector: #selector(updateSleepButton), name: SleepTimer.changed, object: nil)
        updateSleepButton()
    }

    private weak var sleepTimerButton: UIButton?
    @objc private func updateSleepButton() {
        sleepTimerButton?.configuration?.title = SleepTimer.shared.label
    }

    var visible: Bool {
        isViewLoaded && view.window != nil && navigationController?.topViewController === self
    }

    func perform(_ message: String, retry: (() -> Void)? = nil, operation: @escaping () async throws -> Void) {
        guard !busy else { return }
        activity.startAnimating()
        for control in controls where control !== sleepTimerButton { control.isEnabled = false }
        status.text = message
        if visible { UIAccessibility.post(notification: .announcement, argument: message) }
        operationTask = Task {
            do { try await operation() }
            catch is CancellationError { status.text = "Anulowano pobieranie." }
            catch {
                let message = (error as? ReaderError)?.message ?? "Nie udało się pobrać tekstu. Sprawdź połączenie z internetem i spróbuj ponownie."
                status.text = message
                await waitForSleepTimer()
                if visible && !Task.isCancelled {
                    let alert = UIAlertController(title: "dostępna biblia", message: message, preferredStyle: .alert)
                    if let retry {
                        alert.addAction(UIAlertAction(title: "Spróbuj ponownie", style: .default) { _ in retry() })
                        alert.addAction(UIAlertAction(title: "Anuluj", style: .cancel))
                    } else { alert.addAction(UIAlertAction(title: "OK", style: .default)) }
                    present(alert, animated: true)
                }
            }
            operationTask = nil
            activity.stopAnimating()
            controls.forEach { $0.isEnabled = true }
            refresh()
        }
    }

    private func waitForSleepTimer() async {
        if let sheet = presentedViewController as? SleepTimerScreen {
            await sheet.waitForDismissal()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if presentedViewController is SleepTimerScreen { return }
        listeningRequest = UUID()
    }

    func clearResult() {
        listeningRequest = UUID()
        reading = nil
        status.text = nil
    }

    func loadReading(_ action: ReadingAction, message: String, reuse: Bool = false,
                     fetch: @escaping () async throws -> Reading) {
        if action != .read || reuse, let reading {
            display(reading, action: action)
            return
        }
        let request = listeningRequest
        let timer = SleepTimer.shared
        timer.expireIfNeeded()
        let expirations = timer.expirations
        perform(message) { [self] in
            let value = try await fetch()
            await waitForSleepTimer()
            try Task.checkCancellation()
            // Spóźniona odpowiedź nie może włączyć mowy po zmianie karty lub wyboru.
            guard action == .save || request == listeningRequest else { return }
            timer.expireIfNeeded()
            // Wyłącznik blokuje automatyczny start, nie późniejszą decyzję o słuchaniu.
            display(value, action: action == .listen && timer.expirations != expirations ? .offerListening : action)
        }
    }

    func display(_ value: Reading, action: ReadingAction = .read) {
        reading = value
        status.text = value.name
        guard visible else { return }
        switch action {
        case .save: export(value)
        case .read: openReading()
        case .offerListening: openReading(.onDemand)
        case .listen:
            guard view.window?.windowScene?.activationState == .foregroundActive else { return }
            openReading(.listen)
        }
    }

    func openReading(_ mode: TextScreen.Mode = .text) {
        guard let reading else { return }
        let reader = TextScreen(reading: reading, mode: mode)
        reader.onSave = { [weak self] in self?.export(reading) }
        navigationController?.pushViewController(reader, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    func export(_ value: Reading) {
        let presenter = navigationController?.topViewController ?? self
        guard presenter.viewIfLoaded?.window != nil, presenter.presentedViewController == nil else { return }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = try value.writeTXT(in: directory)
            temporaryDirectory = directory
            let picker = UIDocumentPickerViewController(forExporting: [url], asCopy: true)
            picker.delegate = self
            presenter.present(picker, animated: true)
        } catch {
            try? FileManager.default.removeItem(at: directory)
            let alert = UIAlertController(title: "Błąd zapisu", message: "Nie udało się przygotować pliku TXT.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            presenter.present(alert, animated: true)
        }
    }

    private func endExport() {
        if let temporaryDirectory { try? FileManager.default.removeItem(at: temporaryDirectory) }
        temporaryDirectory = nil
    }
    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { endExport() }
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        endExport()
        if let url = urls.first {
            let message = "Zapisano \(url.lastPathComponent)"
            status.text = message
            UIAccessibility.post(notification: .announcement, argument: message)
        }
    }
}

final class TextScreen: UIViewController {
    enum Mode: Equatable {
        case text, listen, onDemand, reminder(ReadingDate)
    }

    private let mode: Mode
    private let reading: Reading
    private var speechText: String { reading.speechText(readVerseNumbers: SpeechPreferences().readVerseNumbers) }
    private let textView = UITextView()
    private var reminderDate: ReadingDate? {
        if case .reminder(let date) = mode { return date }
        return nil
    }
    private let dateHeading = UILabel()
    private var resumable = false
    private var firstOpen = true
    private var requestedPlayback = false
    private var destination: Reading.Verse?
    private let playback = UIStackView()
    private let play = UIButton(type: .system)
    private let rewind = UIButton(type: .system)
    private let halt = UIButton(type: .system)
    private let sleepButton = UIButton(type: .system)
    private let expirationsAtOpening = SleepTimer.shared.expirations
    private var transportWidths: [NSLayoutConstraint] = []
    var onSave: (() -> Void)?

    init(reading: Reading, mode: Mode) {
        self.reading = reading
        self.mode = mode
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Tekst"
        let saveItem = UIBarButtonItem(image: UIImage(systemName: "square.and.arrow.down"), style: .plain, target: self, action: #selector(save))
        saveItem.accessibilityLabel = "Zapisz do pliku tekstowego"
        var items = [saveItem, BookStyle.settingsIcon(target: self, action: #selector(openSettings))]
        if !reading.verses.isEmpty {
            let verses = UIBarButtonItem(image: UIImage(systemName: "list.number"), style: .plain, target: self, action: #selector(openVerses))
            verses.accessibilityLabel = "Przejdź do wersetu"
            items.append(verses)
        }
        navigationItem.rightBarButtonItems = items
        view.backgroundColor = BookStyle.paper
        textView.translatesAutoresizingMaskIntoConstraints = false
        textView.backgroundColor = BookStyle.paper
        textView.isEditable = false
        textView.isSelectable = true
        textView.textContainerInset = UIEdgeInsets(top: 22, left: 18, bottom: 28, right: 18)
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self, UITraitLegibilityWeight.self,
                                UITraitAccessibilityContrast.self, UITraitUserInterfaceStyle.self]) {
            (screen: TextScreen, _: UITraitCollection) in screen.typeset()
        }
        textView.accessibilityIdentifier = "tekstWyniku"
        textView.selectedRange = NSRange(location: 0, length: 0)
        view.addSubview(textView)
        if let reminderDate {
            dateHeading.text = reminderDate.title
            dateHeading.font = .preferredFont(forTextStyle: .headline)
            dateHeading.adjustsFontForContentSizeCategory = true
            dateHeading.numberOfLines = 0
            dateHeading.isAccessibilityElement = true
            dateHeading.accessibilityTraits.insert(.header)
            dateHeading.accessibilityIdentifier = "dataPrzypomnienia"
            dateHeading.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(dateHeading)
            NSLayoutConstraint.activate([
                dateHeading.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
                dateHeading.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
                dateHeading.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 4)
            ])
        }
        if mode != .text {
            configurePlayback()
            if reminderDate != nil { view.accessibilityElements = [dateHeading, playback, textView] }
        }
        NSLayoutConstraint.activate([
            textView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            textView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            textView.topAnchor.constraint(equalTo: mode == .text ? view.safeAreaLayoutGuide.topAnchor : playback.bottomAnchor,
                                          constant: mode == .text ? 0 : 4),
            textView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        ])
    }

    private func configurePlayback() {
        playback.spacing = 8
        playback.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(playback)
        for (control, label, symbol, action) in [
            (play, "Posłuchaj", "play.fill", #selector(toggleSpeech)),
            (rewind, "Czytaj od początku", "arrow.counterclockwise", #selector(startSpeech)),
            (halt, "Zatrzymaj czytanie", "stop.fill", #selector(stopSpeech)),
            (sleepButton, "Wyłącznik czasowy", "timer", #selector(showSleepTimer))
        ] {
            var config = UIButton.Configuration.tinted()
            config.image = UIImage(systemName: symbol)
            config.imagePadding = 8
            config.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 21, weight: .semibold)
            config.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 6, bottom: 8, trailing: 6)
            config.titleLineBreakMode = .byWordWrapping
            control.configuration = config
            control.accessibilityLabel = label
            control.showsLargeContentViewer = true
            control.largeContentTitle = label
            control.largeContentImage = config.image
            control.addTarget(self, action: action, for: .touchUpInside)
            playback.addArrangedSubview(control)
            control.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            if control !== play && control !== sleepButton { transportWidths.append(control.widthAnchor.constraint(equalToConstant: 46)) }
            if control === sleepButton {
                // UIStackView musi móc zwinąć zegar do zera przed włączeniem lektora.
                let width = control.widthAnchor.constraint(greaterThanOrEqualToConstant: 46)
                width.priority = UILayoutPriority(999)
                width.isActive = true
                control.setContentHuggingPriority(.defaultHigh, for: .horizontal)
            }
        }
        NSLayoutConstraint.activate([
            playback.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            playback.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            playback.topAnchor.constraint(equalTo: reminderDate == nil ? view.safeAreaLayoutGuide.topAnchor : dateHeading.bottomAnchor, constant: 4)
        ])
        NotificationCenter.default.addObserver(self, selector: #selector(updatePlayback), name: SpeechReader.changed, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(updateSleepTimer), name: SleepTimer.changed, object: nil)
        updateSleepTimer()
        playback.addInteraction(UILargeContentViewerInteraction())
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) {
            (screen: TextScreen, _: UITraitCollection) in screen.updatePlayback()
        }
        updatePlayback()
    }
    @objc private func updateSleepTimer() {
        sleepButton.accessibilityLabel = SleepTimer.shared.label
        sleepButton.largeContentTitle = sleepButton.accessibilityLabel
        let active = SleepTimer.shared.minutes != nil
        sleepButton.configuration?.image = UIImage(systemName: active ? "timer.circle.fill" : "timer")
        sleepButton.largeContentImage = sleepButton.configuration?.image
    }

    @objc private func updatePlayback() {
        let state: SpeechReader.State = firstOpen && mode == .listen ? .preparing : SpeechReader.shared.state
        let label: String
        switch state {
        case .idle:
            resumable = requestedPlayback && ReadingBookmark.load().map {
                $0.0.matches(reading) && $0.0.uses(SpeechPreferences())
            } == true
            label = resumable ? "Wznów czytanie" : "Posłuchaj"
        case .preparing: label = "Przygotowywanie mowy…"
        case .paused: label = "Wznów czytanie"
        case .speaking: label = "Wstrzymaj czytanie"
        }
        let showTransport = state != .idle || resumable
        sleepButton.isHidden = mode != .listen && !showTransport
        let largeControls = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ||
            (showTransport && view.bounds.width < 390)
        transportWidths.forEach { $0.isActive = !largeControls && showTransport }
        playback.distribution = largeControls ? .fillEqually : .fill
        play.configuration?.title = largeControls ? nil : label
        play.configuration?.image = UIImage(systemName: state == .speaking ? "pause.fill" : "play.fill")
        play.accessibilityLabel = label
        play.largeContentTitle = label
        play.largeContentImage = play.configuration?.image
        play.isEnabled = state != .preparing
        halt.isHidden = !showTransport
        rewind.isHidden = !showTransport
        if state == .idle, viewIfLoaded?.window != nil, navigationController?.topViewController === self, presentedViewController == nil, let message = SpeechReader.shared.takeCloudError() {
            let alert = UIAlertController(title: "Czytanie na głos", message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            present(alert, animated: !UIAccessibility.isReduceMotionEnabled)
        }
    }
    @objc private func toggleSpeech() {
        switch SpeechReader.shared.state {
        case .idle: beginSpeech(fromBeginning: false)
        case .preparing: break
        case .speaking: SpeechReader.shared.pause()
        case .paused: SpeechReader.shared.resume()
        }
    }
    @objc private func startSpeech() { beginSpeech(fromBeginning: true) }
    private func beginSpeech(fromBeginning: Bool) {
        requestedPlayback = true
        do {
            if let message = try SpeechReader.shared.start(speechText, title: reading.name, fromBeginning: fromBeginning,
                                                         chapter: reading) {
                let alert = UIAlertController(title: "Zmieniono głos", message: message, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .default))
                present(alert, animated: true)
            }
        } catch {
            let alert = UIAlertController(title: "Czytanie na głos", message: error.localizedDescription, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            present(alert, animated: true)
        }
    }
    @objc private func stopSpeech() {
        if SpeechReader.shared.state == .idle && resumable {
            do { try ReadingBookmark.clear(); updatePlayback() } catch {
                let alert = UIAlertController(title: "Czytanie na głos", message: "Nie udało się usunąć zapisanego miejsca.", preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .default))
                present(alert, animated: true)
            }
        } else { SpeechReader.shared.stop() }
    }
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if mode == .text || presentedViewController is SleepTimerScreen { return }
        SpeechReader.shared.leave()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        let opening = firstOpen
        firstOpen = false
        if opening && mode == .listen {
            SleepTimer.shared.expireIfNeeded()
            if view.window?.windowScene?.activationState == .foregroundActive,
               expirationsAtOpening == SleepTimer.shared.expirations {
                beginSpeech(fromBeginning: false)
            }
            updatePlayback()
        }
        if let destination {
            self.destination = nil
            textView.selectedRange = NSRange(location: destination.offset, length: 0)
            textView.scrollRangeToVisible(textView.selectedRange)
            UIAccessibility.post(notification: .screenChanged, argument: textView)
            UIAccessibility.post(notification: .announcement, argument: destination.label + ". " + reading.excerpt(destination))
        } else if opening {
            textView.scrollRangeToVisible(NSRange(location: 0, length: 0))
            if presentedViewController == nil {
                let focus: UIView
                switch mode {
                case .text: focus = textView
                case .reminder: focus = dateHeading
                case .onDemand, .listen: focus = play.isEnabled ? play : halt
                }
                UIAccessibility.post(notification: .screenChanged, argument: focus)
            }
        }
    }

    @objc private func save() { onSave?() }
    @objc private func openSettings() {
        let settings = ReadingSettings()
        settings.title = ReadingSize.settingName
        navigationController?.pushViewController(settings, animated: !UIAccessibility.isReduceMotionEnabled)
    }
    @objc private func openVerses() {
        let list = VerseList(reading: reading)
        list.select = { [weak self] verse in self?.destination = verse }
        navigationController?.pushViewController(list, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    private func typeset() {
        let selection = textView.selectedRange
        let font = ReadingSize().font(traitCollection)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = font.pointSize * 0.16
        paragraph.alignment = .natural
        let output = NSMutableAttributedString(string: reading.text, attributes: [
            .font: font, .foregroundColor: BookStyle.ink, .paragraphStyle: paragraph])
        if let end = reading.text.firstIndex(of: "\n") {
            let range = NSRange(reading.text.startIndex..<end, in: reading.text)
            let size = ReadingSize.points[ReadingSize().index] + 5
            output.addAttribute(.font, value: BookStyle.serif(size: size, style: .title2, traits: traitCollection, heading: true), range: range)
        }
        for verse in reading.verses {
            output.addAttribute(.foregroundColor, value: BookStyle.accent,
                                range: NSRange(location: verse.offset, length: String(verse.number).utf16.count))
        }
        if let reminderDate {
            let prefix = reminderDate.title + "\n\n"
            if output.string.hasPrefix(prefix) { output.deleteCharacters(in: NSRange(location: 0, length: prefix.utf16.count)) }
        }
        textView.attributedText = output
        if NSMaxRange(selection) <= output.length { textView.selectedRange = selection }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        typeset()
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }
}
