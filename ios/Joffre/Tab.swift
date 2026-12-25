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

    var title: String {
        switch self {
        case .home: Words.say("Home")
        case .games: Words.say("Games")
        case .friends: Words.say("Friends")
        case .settings: Words.say("Settings")
        }
    }

    var item: UITabBarItem {
        switch self {
        case .home: UITabBarItem(title: title, image: UIImage(systemName: "house"), tag: rawValue)
        case .games: UITabBarItem(title: title, image: UIImage(systemName: "rectangle.portrait.on.rectangle.portrait"), tag: rawValue)
        case .friends: UITabBarItem(title: title, image: UIImage(systemName: "person.2"), tag: rawValue)
        case .settings: UITabBarItem(title: title, image: UIImage(systemName: "slider.horizontal.3"), tag: rawValue)
        }
    }
}
