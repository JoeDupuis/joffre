import UIKit

final class OfflineView: UIView {
    private let message = UILabel()
    private let button: UIButton

    init(retry: @escaping () -> Void) {
        var style = UIButton.Configuration.filled()
        style.baseBackgroundColor = .wall
        style.baseForegroundColor = .black
        style.buttonSize = .large
        style.cornerStyle = .capsule
        button = UIButton(configuration: style, primaryAction: UIAction { _ in retry() })
        super.init(frame: .zero)
        backgroundColor = .teal
        accessibilityViewIsModal = true
        speak()

        message.font = .preferredFont(forTextStyle: .title2)
        message.adjustsFontForContentSizeCategory = true
        message.textColor = .white
        message.textAlignment = .center
        message.numberOfLines = 0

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

    func speak() {
        message.text = Words.say("Can't reach Joffre. Check your internet, then try again.")
        button.configuration?.title = Words.say("Try again")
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

    convenience init?(hex: String?) {
        guard let hex, hex.count == 7, hex.hasPrefix("#"), let value = UInt32(hex.dropFirst(), radix: 16) else { return nil }

        self.init(red: CGFloat(value >> 16) / 255, green: CGFloat(value >> 8 & 0xff) / 255, blue: CGFloat(value & 0xff) / 255, alpha: 1)
    }

    var isLight: Bool {
        var (red, green, blue): (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
        getRed(&red, green: &green, blue: &blue, alpha: nil)
        return 0.299 * red + 0.587 * green + 0.114 * blue > 0.5
    }
}
