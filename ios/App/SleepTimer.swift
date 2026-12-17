import UIKit

/// Czas do pauzy mierzony niezależnie od przestawienia zegara i od blokady ekranu.
@MainActor
final class SleepTimer {
    static let shared = SleepTimer()
    static let changed = Notification.Name("ZmianaWyłącznika")
    static let presets = Array(stride(from: 5, through: 120, by: 5))
    private var task: Task<Void, Never>?
    private var deadline: ContinuousClock.Instant?
    private(set) var minutes: Int?
    private(set) var expirations = 0

    static func parse(_ text: String) throws -> Int {
        let digits = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard digits.allSatisfy({ $0.isASCII && $0.isNumber }),
              let value = Int32(digits), value > 0 else {
            throw ReaderError("Wpisz dodatnią, całkowitą liczbę minut.")
        }
        return Int(value)
    }

    var label: String {
        guard let deadline, let minutes else { return "Wyłącznik czasowy" }
        let remaining = ContinuousClock.now.duration(to: deadline).components
        let date = Date().addingTimeInterval(Double(remaining.seconds) + Double(remaining.attoseconds) / 1e18)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "pl_PL")
        formatter.dateFormat = minutes >= 1440 ? "d MMMM yyyy HH:mm" : "HH:mm"
        return "Wyłącznik czasowy do " + formatter.string(from: date)
    }

    func set(_ value: Int?) {
        expireIfNeeded()
        schedule(value)
    }

    private func schedule(_ value: Int?) {
        task?.cancel()
        task = nil
        minutes = value
        deadline = nil
        if let value {
            let end = ContinuousClock.now.advanced(by: .seconds(value * 60))
            deadline = end
            task = Task { [weak self] in
                try? await Task.sleep(until: end, clock: .continuous)
                guard !Task.isCancelled else { return }
                self?.expireIfNeeded()
            }
        }
        NotificationCenter.default.post(name: Self.changed, object: self)
    }

    func expireIfNeeded(now: ContinuousClock.Instant = .now) {
        guard let deadline, now >= deadline else { return }
        expirations += 1
        schedule(nil)
        if !SpeechReader.shared.isSample { SpeechReader.shared.pause() }
    }
}

/// Pole pozwala na dowolną dodatnią liczbę minut. Gest wraca do najbliższego
/// gotowego czasu w wybranym kierunku, np. z 7 na 5 lub 10, a z 1 na 5.
private final class MinuteSlider: ChoiceSlider {
    private let names = SleepTimer.presets.map { "\($0) minut" }
    private var typedMinutes: Int?

    func display(_ minutes: Int) {
        let index = SleepTimer.presets.lastIndex { $0 <= minutes } ?? 0
        show(names, index: index)
        if SleepTimer.presets[index] == minutes {
            typedMinutes = nil
        } else {
            typedMinutes = minutes
            let unit = minutes == 1 ? "minuta" :
                ((2...4).contains(minutes % 10) && !(12...14).contains(minutes % 100) ? "minuty" : "minut")
            caption.text = "Wpisano: \(minutes) \(unit)"
        }
    }

    override var accessibilityValue: String? {
        get { typedMinutes == nil ? super.accessibilityValue : caption.text }
        set { super.accessibilityValue = newValue }
    }

    override func accessibilityIncrement() {
        guard let typedMinutes else { return super.accessibilityIncrement() }
        if let index = SleepTimer.presets.firstIndex(where: { $0 > typedMinutes }) { onSelect?(index) }
    }

    override func accessibilityDecrement() {
        guard let typedMinutes else { return super.accessibilityDecrement() }
        if let index = SleepTimer.presets.lastIndex(where: { $0 < typedMinutes }) { onSelect?(index) }
    }
}

/// Obie karty i czytnik otwierają ten sam formularz. Zmiany dopiero po zatwierdzeniu.
final class SleepTimerScreen: FormScreen, UITextFieldDelegate {
    private let timer = SleepTimer.shared
    private let duration = MinuteSlider("Wstrzymaj odtwarzanie po")
    private let custom = UITextField()
    private var applyButton = UIButton()
    private let countdown = UISwitch()
    private var selection = 0
    private var waiting: CheckedContinuation<Void, Never>?

    // Formularz dopuszcza tylko jedno pobranie naraz. Nie zasłaniaj ustawień
    // czytnikiem ani błędem, jeśli księga pobierze się przed zamknięciem arkusza.
    func waitForDismissal() async {
        guard viewIfLoaded?.window != nil || isBeingPresented else { return }
        await withCheckedContinuation { waiting = $0 }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        waiting?.resume()
        waiting = nil
    }

    override func configure() {
        if let minutes = timer.minutes {
            if let index = SleepTimer.presets.firstIndex(of: minutes) { selection = index }
            else { custom.text = String(minutes) }
        }
        addChoice(duration) { [weak self] index in
            guard let self else { return }
            selection = index
            custom.text = nil
            custom.resignFirstResponder()
            refresh()
        }
        duration.accessibilityHint = "Od 5 do 120 minut co 5. W następnym polu możesz wpisać własny czas."
        let minutesTitle = UILabel()
        minutesTitle.font = .preferredFont(forTextStyle: .body)
        minutesTitle.adjustsFontForContentSizeCategory = true
        minutesTitle.numberOfLines = 0
        minutesTitle.textColor = BookStyle.ink
        minutesTitle.isAccessibilityElement = false
        minutesTitle.accessibilityElementsHidden = true
        minutesTitle.text = "Wpisz własną liczbę minut"
        choices.addArrangedSubview(minutesTitle)
        custom.accessibilityLabel = minutesTitle.text
        custom.accessibilityHint = "Wpisz co najmniej 1 minutę lub zostaw puste, aby użyć suwaka."
        custom.addAction(UIAction { [weak self] _ in self?.refresh() }, for: .editingChanged)
        custom.font = .preferredFont(forTextStyle: .body)
        custom.adjustsFontForContentSizeCategory = true
        custom.borderStyle = .roundedRect
        custom.layer.cornerRadius = 7
        custom.layer.borderWidth = 1
        custom.layer.borderColor = BookStyle.track.resolvedColor(with: traitCollection).cgColor
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) {
            (screen: SleepTimerScreen, _: UITraitCollection) in
            screen.custom.layer.borderColor = BookStyle.track.resolvedColor(with: screen.traitCollection).cgColor
        }
        custom.keyboardType = .numberPad
        custom.delegate = self
        addControl(custom, to: choices)
        addSwitch(countdown, label: "Odliczanie") { [weak self] in
            guard let self else { return }
            if countdown.isOn { apply() }
            else { custom.resignFirstResponder(); timer.set(nil) }
        }
        applyButton = button("Ustaw od nowa") { [weak self] in self?.apply() }
        button("Zamknij") { [weak self] in self?.dismiss(animated: !UIAccessibility.isReduceMotionEnabled) }
        NotificationCenter.default.addObserver(self, selector: #selector(updateControls), name: SleepTimer.changed, object: nil)
    }

    override func refresh() {
        let entered = try? SleepTimer.parse(custom.text ?? "")
        duration.display(entered ?? SleepTimer.presets[selection])
        updateControls()
    }

    @objc private func updateControls() {
        countdown.isOn = timer.minutes != nil
        applyButton.isHidden = !countdown.isOn
        status.text = countdown.isOn ? timer.label : nil
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        UIAccessibility.post(notification: .screenChanged, argument: duration)
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool { apply(); return false }

    private func apply() {
        do {
            let text = custom.text ?? ""
            let minutes = text.isEmpty ? SleepTimer.presets[selection] : try SleepTimer.parse(text)
            custom.resignFirstResponder()
            timer.set(minutes)
            UIAccessibility.post(notification: .announcement, argument: timer.label)
        } catch {
            countdown.isOn = timer.minutes != nil
            status.text = error.localizedDescription
            custom.becomeFirstResponder()
            custom.selectAll(nil)
            UIAccessibility.post(notification: .announcement, argument: error.localizedDescription)
        }
    }
}

extension UIViewController {
    @objc func showSleepTimer() {
        let screen = SleepTimerScreen()
        screen.title = "Wyłącznik czasowy"
        screen.modalPresentationStyle = .pageSheet
        present(screen, animated: !UIAccessibility.isReduceMotionEnabled)
    }
}
