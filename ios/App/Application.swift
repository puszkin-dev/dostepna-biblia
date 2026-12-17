import UIKit
import UserNotifications

@main
final class Application: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let scene = response.targetScene ?? UIApplication.shared.connectedScenes.first { $0.activationState == .foregroundActive }
            ?? UIApplication.shared.connectedScenes.first
        (scene?.delegate as? BibleScene)?.receive(response)
    }
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: "Biblia", sessionRole: session.role)
        configuration.delegateClass = BibleScene.self
        return configuration
    }
}

final class BibleScene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var pendingReminder = false
    private var lastDelivery: Date?

    func receive(_ response: UNNotificationResponse) {
        let notification = response.notification
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              notification.request.identifier == LiturgyReminder.identifier else { return }
        openDailyLiturgy(deliveredAt: notification.date)
    }

    func openDailyLiturgy(deliveredAt date: Date) {
        guard date != lastDelivery else { return }
        lastDelivery = date
        pendingReminder = true
        showReminderIfActive()
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        SleepTimer.shared.expireIfNeeded()
        showReminderIfActive()
    }
    func sceneDidEnterBackground(_ scene: UIScene) {
        if !pendingReminder { lastDelivery = nil }
    }

    private func showReminderIfActive() {
        guard pendingReminder, window?.windowScene?.activationState == .foregroundActive,
              let tabs = window?.rootViewController as? BibleTabs,
              let navigation = tabs.viewControllers?.first as? UINavigationController else { return }
        pendingReminder = false
        let open = {
            let liturgy = LiturgyScreen()
            liturgy.title = "Liturgia"
            liturgy.prepareForReminder()
            navigation.setViewControllers([liturgy], animated: false)
            tabs.selectedIndex = 0
        }
        if tabs.presentedViewController != nil { tabs.dismiss(animated: false, completion: open) }
        else { open() }
    }

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let tabs = BibleTabs()
        let screens: [(FormScreen, String, String)] = [
            (LiturgyScreen(), "Liturgia", "calendar"),
            (BibleScreen(), "Czytaj Biblię", "book"),
            (QuoteScreen(), "Losuj cytat", "quote.bubble"),
            (SearchScreen(), "Wyszukaj", "magnifyingglass"),
            (SettingsScreen(), "Ustawienia", "gearshape")
        ]
        tabs.viewControllers = screens.enumerated().map { index, item in
            let (screen, title, symbol) = item
            screen.title = title
            let navigation = UINavigationController(rootViewController: screen)
            navigation.tabBarItem = UITabBarItem(title: title, image: UIImage(systemName: symbol), tag: index)
            return navigation
        }
        let window = UIWindow(windowScene: scene)
        window.tintColor = BookStyle.accent
        window.rootViewController = tabs
        self.window = window
        window.makeKeyAndVisible()
        if let response = options.notificationResponse { receive(response) }
    }
}

final class BibleTabs: UITabBarController {
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .allButUpsideDown }
    private var firstAppearance = true
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard firstAppearance else { return }
        firstAppearance = false
        if UIAccessibility.isVoiceOverRunning, let first = tabBar.accessibilityElement(at: 0) {
            UIAccessibility.post(notification: .screenChanged, argument: first)
        }
    }
    override var keyCommands: [UIKeyCommand]? {
        let forward = UIKeyCommand(input: "\t", modifierFlags: .control, action: #selector(nextCard))
        let backward = UIKeyCommand(input: "\t", modifierFlags: [.control, .shift], action: #selector(previousCard))
        forward.discoverabilityTitle = "Następna karta"
        backward.discoverabilityTitle = "Poprzednia karta"
        return [forward, backward]
    }
    @objc private func nextCard() { changeCard(1) }
    @objc private func previousCard() { changeCard(-1) }
    private func changeCard(_ offset: Int) {
        guard let count = viewControllers?.count, count > 0 else { return }
        selectedIndex = (selectedIndex + count + offset) % count
    }
}
