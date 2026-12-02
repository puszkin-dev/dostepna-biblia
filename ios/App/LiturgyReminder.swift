import UIKit
import UserNotifications

/// Jeden systemowy wpis jest zarówno harmonogramem, jak i źródłem stanu włącznika.
@MainActor
final class LiturgyReminder {
    static let shared = LiturgyReminder()
    static let identifier = "liturgia.codziennie"
    private let center = UNUserNotificationCenter.current()
    private let timeKey = "liturgia.minutaDoby"
    private var lastOperation: Task<Void, Never>?

    var preferredMinute: Int {
        guard let value = UserDefaults.standard.object(forKey: timeKey) as? Int,
              (0..<1440).contains(value) else { return 8 * 60 }
        return value
    }

    func serialize(_ operation: @escaping @MainActor () async -> Void) {
        let previous = lastOperation
        lastOperation = Task {
            await previous?.value
            await operation()
        }
    }

    static func request(for minute: Int) throws -> UNNotificationRequest {
        guard (0..<1440).contains(minute) else { throw ReaderError("Niepoprawna godzina przypomnienia.") }
        let content = UNMutableNotificationContent()
        content.title = "Liturgia na dziś"
        content.body = "Otwórz dzisiejsze czytania, żeby je przeczytać lub ich posłuchać."
        content.sound = .default
        let parts = DateComponents(hour: minute / 60, minute: minute % 60)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: true)
        return UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
    }

    func state() async -> (enabled: Bool, denied: Bool) {
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .denied {
            cancel()
            return (false, true)
        }
        let requests = await center.pendingNotificationRequests()
        return (requests.contains { $0.identifier == Self.identifier }, false)
    }

    func enable() async throws {
        guard try await center.requestAuthorization(options: [.alert, .sound]) else { return }
        try await center.add(Self.request(for: preferredMinute))
    }

    func changeTime(to minute: Int) async throws {
        let request = try Self.request(for: minute)
        if await state().enabled { try await center.add(request) }
        UserDefaults.standard.set(minute, forKey: timeKey)
    }

    func cancel() {
        center.removePendingNotificationRequests(withIdentifiers: [Self.identifier])
        center.removeDeliveredNotifications(withIdentifiers: [Self.identifier])
    }
}

final class ReminderSettings: FormScreen, UIPickerViewDataSource, UIPickerViewAccessibilityDelegate {
    private let toggle = UISwitch()
    private let hour = ChoiceSlider("Godzina")
    private let minute = ChoiceSlider("Minuta")
    private let wheels = UIPickerView()
    private let reminder = LiturgyReminder.shared
    private var selectedMinute = 0
    private var systemSettings = UIButton()
    private var revision = 0

    override func configure() {
        let label = UILabel()
        label.text = "Codzienne przypomnienie o liturgii"
        label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: .body)
        label.adjustsFontForContentSizeCategory = true
        label.isAccessibilityElement = false
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        toggle.setContentHuggingPriority(.required, for: .horizontal)
        toggle.setContentCompressionResistancePriority(.required, for: .horizontal)
        toggle.accessibilityLabel = label.text
        toggle.addAction(UIAction { [weak self] _ in self?.switchReminder() }, for: .valueChanged)
        let row = UIStackView(arrangedSubviews: [label, toggle])
        func arrangeRow(_ traits: UITraitCollection) {
            let large = traits.preferredContentSizeCategory.isAccessibilityCategory
            row.axis = large ? .vertical : .horizontal
            row.alignment = large ? .leading : .center
        }
        arrangeRow(traitCollection)
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (screen: ReminderSettings, _: UITraitCollection) in
            arrangeRow(screen.traitCollection)
        }
        row.spacing = 12
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        choices.addArrangedSubview(row)
        heading("Godzina przypomnienia", in: choices)
        wheels.dataSource = self
        wheels.delegate = self
        choices.addArrangedSubview(wheels)
        addChoice(hour) { [weak self] h in
            guard let self else { return }
            changeTime(to: h * 60 + Int(minute.value.rounded()))
        }
        addChoice(minute) { [weak self] m in
            guard let self else { return }
            changeTime(to: Int(hour.value.rounded()) * 60 + m)
        }
        adaptTimeControls()
        showTime()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (screen: ReminderSettings, _: UITraitCollection) in
            screen.adaptTimeControls()
            screen.showTime()
        }
        systemSettings = button("Otwórz ustawienia powiadomień") {
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
        }
        systemSettings.isHidden = true
        NotificationCenter.default.addObserver(self, selector: #selector(recheck), name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        recheck()
    }

    @objc private func recheck() { update(reloadTime: true) {} }

    private func switchReminder() {
        let enable = toggle.isOn
        update { [reminder] in
            if enable { try await reminder.enable() } else { reminder.cancel() }
        }
    }

    private func adaptTimeControls() {
        let large = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        wheels.isHidden = large
        for slider in [hour, minute] {
            slider.isHidden = !large
            slider.caption.isHidden = !large
        }
    }

    func numberOfComponents(in pickerView: UIPickerView) -> Int { 2 }
    func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int { component == 0 ? 24 : 60 }
    func pickerView(_ pickerView: UIPickerView, titleForRow row: Int, forComponent component: Int) -> String? {
        String(format: "%02d", row)
    }
    func pickerView(_ pickerView: UIPickerView, accessibilityLabelForComponent component: Int) -> String? {
        component == 0 ? "Godzina" : "Minuta"
    }
    func pickerView(_ pickerView: UIPickerView, didSelectRow row: Int, inComponent component: Int) {
        let value = component == 0 ? row * 60 + selectedMinute % 60 : (selectedMinute / 60) * 60 + row
        changeTime(to: value)
    }

    private func changeTime(to value: Int) {
        selectedMinute = value
        update { [weak self, reminder] in
            // Szybki obrót koła może minąć wiele minut, zanim system zapisze poprzednią.
            if let self, selectedMinute != value { return }
            try await reminder.changeTime(to: value)
        }
    }

    private func showTime() {
        let saved = reminder.preferredMinute
        selectedMinute = saved
        for (component, value) in [saved / 60, saved % 60].enumerated() where wheels.selectedRow(inComponent: component) != value {
            wheels.selectRow(value, inComponent: component, animated: false)
        }
        hour.show((0..<24).map { String(format: "%02d", $0) }, index: saved / 60)
        minute.show((0..<60).map { String(format: "%02d", $0) }, index: saved % 60)
    }

    private func update(reloadTime: Bool = false, _ operation: @escaping @MainActor () async throws -> Void) {
        revision += 1
        let current = revision
        reminder.serialize { [weak self, reminder] in
            var failure: String?
            do { try await operation() }
            catch { failure = "Nie udało się zapisać przypomnienia. Spróbuj ponownie." }
            let state = await reminder.state()
            guard let self, revision == current else { return }
            toggle.setOn(state.enabled, animated: false)
            systemSettings.isHidden = !state.denied
            if reloadTime || failure != nil { showTime() }
            let saved = reminder.preferredMinute
            let schedule = state.enabled ? String(format: "Codziennie o %02d:%02d.", saved / 60, saved % 60) : nil
            let message = failure ?? (state.denied ? "Powiadomienia są wyłączone w ustawieniach iPhone’a." : schedule)
            if let message, message != schedule, status.text != message, visible {
                UIAccessibility.post(notification: .announcement, argument: message)
            }
            status.text = message
        }
    }
}
