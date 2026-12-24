import UIKit

enum Tab: Int, CaseIterable {
    case home, games, friends, settings

    var path: String {
        switch self {
        case .home: "/"
        case .games: "/games"
        case .friends: "/friendships"
        case .settings: "/settings"
        }
    }

    var item: UITabBarItem {
        switch self {
        case .home: UITabBarItem(title: String(localized: "Home"), image: UIImage(systemName: "house"), tag: rawValue)
        case .games: UITabBarItem(title: String(localized: "Games"), image: UIImage(systemName: "rectangle.portrait.on.rectangle.portrait"), tag: rawValue)
        case .friends: UITabBarItem(title: String(localized: "Friends"), image: UIImage(systemName: "person.2"), tag: rawValue)
        case .settings: UITabBarItem(title: String(localized: "Settings"), image: UIImage(systemName: "slider.horizontal.3"), tag: rawValue)
        }
    }
}
