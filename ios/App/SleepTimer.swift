import UIKit

/// Czas do pauzy mierzony niezależnie od przestawienia zegara i od blokady ekranu.
@MainActor
final class SleepTimer {
    static let shared = SleepTimer()
    static let changed = Notification.Name("ZmianaWyłącznika")
    static let presets = [15, 30, 45, 60, 90, 120]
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

/// Dotyk obejmuje dwie godziny lub więcej po wpisaniu własnej wartości.
/// VoiceOver zmienia czas dokładnie o minutę niezależnie od szerokości ekranu.
private final class MinuteSlider: UISlider {
    var minutes = 20 {
        didSet {
            maximumValue = Float(max(120, minutes))
            value = Float(minutes)
            accessibilityValue = "\(minutes) min"
        }
    }

    override func accessibilityIncrement() { adjust(1) }
    override func accessibilityDecrement() { adjust(-1) }

    private func adjust(_ step: Int) {
        minutes = min(Int(Int32.max), max(1, minutes + step))
        sendActions(for: .primaryActionTriggered)
    }
}

/// Obie karty i czytnik otwierają ten sam formularz. Zmiany dopiero po zatwierdzeniu.
final class SleepTimerScreen: FormScreen, UITextFieldDelegate {
    private let timer = SleepTimer.shared
    private let duration = ChoiceSlider("Wstrzymaj odtwarzanie po")
    private let minutesSlider = MinuteSlider()
    private let minutesTitle = UILabel()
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
        let options = ["15 minut", "30 minut", "45 minut", "Godzina", "Półtorej godziny", "Dwie godziny", "Inna liczba minut"]
        if let minutes = timer.minutes {
            selection = SleepTimer.presets.firstIndex(of: minutes) ?? SleepTimer.presets.count
            if selection == SleepTimer.presets.count { custom.text = String(minutes) }
        }
        addChoice(duration) { [weak self] index in
            self?.selection = index
            self?.refresh()
        }
        duration.show(options, index: selection)
        minutesTitle.font = .preferredFont(forTextStyle: .body)
        minutesTitle.adjustsFontForContentSizeCategory = true
        minutesTitle.numberOfLines = 0
        minutesTitle.textColor = BookStyle.ink
        minutesTitle.isAccessibilityElement = false
        minutesTitle.accessibilityElementsHidden = true
        minutesTitle.text = "Liczba minut"
        choices.addArrangedSubview(minutesTitle)
        minutesSlider.accessibilityLabel = "Własna liczba minut"
        minutesSlider.minimumValue = 1
        minutesSlider.minimumTrackTintColor = BookStyle.accent
        minutesSlider.maximumTrackTintColor = BookStyle.track
        minutesSlider.minutes = Int(custom.text ?? "") ?? 20
        minutesSlider.addTarget(self, action: #selector(slide), for: .valueChanged)
        minutesSlider.addTarget(self, action: #selector(fillMinutes), for: .primaryActionTriggered)
        addControl(minutesSlider, to: choices)
        custom.text = String(minutesSlider.minutes)
        custom.placeholder = "Minuty"
        custom.accessibilityLabel = "Wpisz liczbę minut"
        custom.addAction(UIAction { [weak self] _ in
            guard let self, let minutes = try? SleepTimer.parse(custom.text ?? "") else { return }
            minutesSlider.minutes = minutes
        }, for: .editingChanged)
        custom.font = .preferredFont(forTextStyle: .body)
        custom.adjustsFontForContentSizeCategory = true
        custom.borderStyle = .roundedRect
        custom.keyboardType = .numberPad
        custom.delegate = self
        addControl(custom, to: choices)
        addSwitch(countdown, label: "Odliczanie") { [weak self] in
            guard let self else { return }
            if countdown.isOn { apply() }
            else { timer.set(nil) }
        }
        applyButton = button("Ustaw od nowa") { [weak self] in self?.apply() }
        button("Zamknij") { [weak self] in self?.dismiss(animated: !UIAccessibility.isReduceMotionEnabled) }
        NotificationCenter.default.addObserver(self, selector: #selector(updateControls), name: SleepTimer.changed, object: nil)
    }

    override func refresh() {
        custom.isHidden = selection != SleepTimer.presets.count
        minutesTitle.isHidden = custom.isHidden
        minutesSlider.isHidden = custom.isHidden
        if custom.isHidden { custom.resignFirstResponder() }
        updateControls()
    }

    @objc private func slide() {
        minutesSlider.minutes = min(Int(Int32.max), Int(minutesSlider.value.rounded()))
        fillMinutes()
    }

    @objc private func fillMinutes() {
        custom.text = String(minutesSlider.minutes)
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
            let minutes = custom.isHidden ? SleepTimer.presets[selection] : try SleepTimer.parse(custom.text ?? "")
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
