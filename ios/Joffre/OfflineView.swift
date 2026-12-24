import UIKit

final class OfflineView: UIView {
    init(retry: @escaping () -> Void) {
        super.init(frame: .zero)
        backgroundColor = .teal
        accessibilityViewIsModal = true

        let message = UILabel()
        message.text = String(localized: "Can't reach Joffre. Check your internet, then try again.")
        message.font = .preferredFont(forTextStyle: .title2)
        message.adjustsFontForContentSizeCategory = true
        message.textColor = .white
        message.textAlignment = .center
        message.numberOfLines = 0

        var style = UIButton.Configuration.filled()
        style.title = String(localized: "Try again")
        style.baseBackgroundColor = .wall
        style.baseForegroundColor = .black
        style.buttonSize = .large
        style.cornerStyle = .capsule
        let button = UIButton(configuration: style, primaryAction: UIAction { _ in retry() })

        let stack = UIStackView(arrangedSubviews: [message, button])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 24
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -32)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
}

final class CoverView: UIView {
    init() {
        super.init(frame: .zero)
        backgroundColor = .teal

        let mark = UIImageView(image: UIImage(named: "Mark"))
        mark.translatesAutoresizingMaskIntoConstraints = false
        addSubview(mark)
        NSLayoutConstraint.activate([
            mark.centerXAnchor.constraint(equalTo: centerXAnchor),
            mark.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
}

extension UIColor {
    static let teal = UIColor(named: "Teal")!
    static let wall = UIColor(red: 0xf4 / 255, green: 0xcd / 255, blue: 0x62 / 255, alpha: 1)
}
