import AppKit

// MARK: - Design helpers

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        let red = CGFloat((hex >> 16) & 0xFF) / 255
        let green = CGFloat((hex >> 8) & 0xFF) / 255
        let blue = CGFloat(hex & 0xFF) / 255
        self.init(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }
}

private func symbolImage(
    _ name: String,
    fallback: String = "questionmark.circle",
    pointSize: CGFloat,
    weight: NSFont.Weight = .regular
) -> NSImage? {
    let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
    if let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(configuration) {
        return image
    }
    return NSImage(systemSymbolName: fallback, accessibilityDescription: nil)?
        .withSymbolConfiguration(configuration)
}

private func label(
    _ text: String,
    font: NSFont,
    color: NSColor,
    alignment: NSTextAlignment = .left
) -> NSTextField {
    let field = NSTextField(labelWithString: text)
    field.translatesAutoresizingMaskIntoConstraints = false
    field.font = font
    field.textColor = color
    field.alignment = alignment
    field.isSelectable = false
    field.isEditable = false
    field.isBordered = false
    field.drawsBackground = false
    field.lineBreakMode = .byTruncatingTail
    return field
}

// MARK: - Gradient icon badge

final class GradientIconView: NSView {
    private let gradientLayer = CAGradientLayer()
    private let imageView = NSImageView()
    private let spinner = NSProgressIndicator()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.masksToBounds = false
        layer?.shadowOpacity = 0.32
        layer?.shadowRadius = 16
        layer?.shadowOffset = CGSize(width: 0, height: -8)
        layer?.shadowColor = NSColor(hex: 0x1D6BFF).cgColor

        gradientLayer.startPoint = CGPoint(x: 0.12, y: 0.94)
        gradientLayer.endPoint = CGPoint(x: 0.88, y: 0.06)
        gradientLayer.cornerCurve = .continuous
        gradientLayer.zPosition = -1
        layer?.addSublayer(gradientLayer)

        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.contentTintColor = .white
        addSubview(imageView)

        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.style = .spinning
        spinner.controlSize = .regular
        spinner.isIndeterminate = true
        spinner.isDisplayedWhenStopped = false
        spinner.appearance = NSAppearance(named: .darkAqua)
        addSubview(spinner)

        NSLayoutConstraint.activate([
            imageView.centerXAnchor.constraint(equalTo: centerXAnchor),
            imageView.centerYAnchor.constraint(equalTo: centerYAnchor),
            imageView.widthAnchor.constraint(equalToConstant: 42),
            imageView.heightAnchor.constraint(equalToConstant: 42),
            spinner.centerXAnchor.constraint(equalTo: centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: centerYAnchor),
            spinner.widthAnchor.constraint(equalToConstant: 26),
            spinner.heightAnchor.constraint(equalToConstant: 26),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.frame = bounds
        gradientLayer.cornerRadius = bounds.width / 2
        layer?.shadowPath = CGPath(ellipseIn: bounds.insetBy(dx: 5, dy: 5), transform: nil)
        CATransaction.commit()
    }

    func style(colors: [NSColor], shadow: NSColor) {
        gradientLayer.colors = colors.map(\.cgColor)
        layer?.shadowColor = shadow.cgColor
    }

    func setSymbol(_ image: NSImage?) {
        imageView.image = image
    }

    func showSpinner(_ spinning: Bool) {
        imageView.isHidden = spinning
        spinner.isHidden = !spinning
        if spinning {
            spinner.startAnimation(nil)
        } else {
            spinner.stopAnimation(nil)
        }
    }
}

// MARK: - Local processing badge

final class PillBadgeView: NSView {
    init(text: String, symbol: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.backgroundColor = NSColor(hex: 0xE2F6EE).cgColor
        layer?.cornerRadius = 14
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        layer?.borderColor = NSColor(hex: 0xBFE8D8).cgColor

        let tint = NSColor(hex: 0x1D7A62)
        let icon = NSImageView()
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.image = symbolImage(symbol, pointSize: 10, weight: .semibold)
        icon.contentTintColor = tint
        let textLabel = label(text, font: .systemFont(ofSize: 12, weight: .medium), color: tint)

        let stack = NSStackView(views: [icon, textLabel])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 5
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 10, bottom: 0, right: 10)
        addSubview(stack)

        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 12),
            icon.heightAnchor.constraint(equalToConstant: 12),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(equalToConstant: 28),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - Drag & drop zone

final class DropZoneView: NSView {
    enum State {
        case idle
        case hover
        case busy
        case success
        case failure
    }

    var onDrop: (([URL]) -> Void)?
    private(set) var state: State = .idle
    private(set) var isBusy = false

    private let borderLayer = CAShapeLayer()
    private let iconContainer = GradientIconView()
    private let titleLabel = label(
        "",
        font: .systemFont(ofSize: 23, weight: .bold),
        color: NSColor(hex: 0x10233F),
        alignment: .center
    )
    private let subtitleLabel = label(
        "",
        font: .systemFont(ofSize: 13, weight: .regular),
        color: NSColor(hex: 0x5D7391),
        alignment: .center
    )

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 26
        layer?.cornerCurve = .continuous
        layer?.shadowOpacity = 1
        layer?.shadowRadius = 24
        layer?.shadowOffset = CGSize(width: 0, height: -10)
        layer?.shadowColor = NSColor(hex: 0x1D3A72, alpha: 0.14).cgColor

        borderLayer.fillColor = nil
        borderLayer.lineWidth = 2
        borderLayer.lineDashPattern = [9, 7]
        borderLayer.lineCap = .round
        borderLayer.lineJoin = .round
        layer?.addSublayer(borderLayer)

        registerForDraggedTypes([.fileURL])
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("软件拖放区，把应用、磁盘映像或安装包拖到这里")

        addSubview(iconContainer)
        addSubview(titleLabel)
        addSubview(subtitleLabel)
        NSLayoutConstraint.activate([
            iconContainer.topAnchor.constraint(equalTo: topAnchor, constant: 56),
            iconContainer.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconContainer.widthAnchor.constraint(equalToConstant: 92),
            iconContainer.heightAnchor.constraint(equalToConstant: 92),

            titleLabel.topAnchor.constraint(equalTo: iconContainer.bottomAnchor, constant: 22),
            titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            titleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 24),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -24),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            subtitleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            subtitleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 24),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -24),
        ])

        apply(.idle)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        borderLayer.frame = bounds
        borderLayer.path = CGPath(
            roundedRect: bounds.insetBy(dx: 1.5, dy: 1.5),
            cornerWidth: 25,
            cornerHeight: 25,
            transform: nil
        )
        layer?.shadowPath = CGPath(
            roundedRect: bounds.insetBy(dx: 4, dy: 4),
            cornerWidth: 24,
            cornerHeight: 24,
            transform: nil
        )
        CATransaction.commit()
    }

    func setBusy(_ busy: Bool) {
        isBusy = busy
        if busy { apply(.busy) }
    }

    func finish(success: Bool) {
        isBusy = false
        apply(success ? .success : .failure)
        guard success else { return }
        let appliedState = State.success
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) { [weak self] in
            guard let self = self, self.state == appliedState, !self.isBusy else { return }
            self.apply(.idle)
        }
    }

    private func apply(_ newState: State) {
        state = newState

        let title: String
        let subtitle: String
        let symbolName: String
        let fallbackSymbol: String
        let colors: [NSColor]
        let shadow: NSColor
        let background: NSColor
        let border: NSColor

        switch newState {
        case .idle:
            title = "把软件拖到这里"
            subtitle = "支持 .app、.dmg、.pkg、.mpkg"
            symbolName = "arrow.down.app.fill"
            fallbackSymbol = "tray.and.arrow.down.fill"
            colors = [NSColor(hex: 0x418FFF), NSColor(hex: 0x0E5FEA)]
            shadow = NSColor(hex: 0x1D6BFF)
            background = NSColor(hex: 0xFFFFFF, alpha: 0.84)
            border = NSColor(hex: 0xA9C2E7)
        case .hover:
            title = "松手开始处理"
            subtitle = "清除隔离标记后，自动为你打开"
            symbolName = "arrow.down.app.fill"
            fallbackSymbol = "tray.and.arrow.down.fill"
            colors = [NSColor(hex: 0x5DA4FF), NSColor(hex: 0x146BFF)]
            shadow = NSColor(hex: 0x287BFF)
            background = NSColor(hex: 0xECF5FF, alpha: 0.96)
            border = NSColor(hex: 0x2478FF)
        case .busy:
            title = "正在清除隔离标记…"
            subtitle = "大体积应用可能需要几秒"
            symbolName = "arrow.down.app.fill"
            fallbackSymbol = "tray.and.arrow.down.fill"
            colors = [NSColor(hex: 0x418FFF), NSColor(hex: 0x0E5FEA)]
            shadow = NSColor(hex: 0x1D6BFF)
            background = NSColor(hex: 0xF4F8FF, alpha: 0.96)
            border = NSColor(hex: 0x7BAEFF)
        case .success:
            title = "已处理完成"
            subtitle = "可以继续拖入下一个软件"
            symbolName = "checkmark"
            fallbackSymbol = "checkmark.circle.fill"
            colors = [NSColor(hex: 0x3BD092), NSColor(hex: 0x0D9B6B)]
            shadow = NSColor(hex: 0x19A574)
            background = NSColor(hex: 0xF1FCF7, alpha: 0.97)
            border = NSColor(hex: 0x5BC49B)
        case .failure:
            title = "这次没有处理成功"
            subtitle = "查看下方提示后重试"
            symbolName = "exclamationmark"
            fallbackSymbol = "exclamationmark.triangle.fill"
            colors = [NSColor(hex: 0xFF9E6E), NSColor(hex: 0xE55B3B)]
            shadow = NSColor(hex: 0xE96845)
            background = NSColor(hex: 0xFFF7F4, alpha: 0.97)
            border = NSColor(hex: 0xEA8A6C)
        }

        titleLabel.stringValue = title
        subtitleLabel.stringValue = subtitle
        iconContainer.style(colors: colors, shadow: shadow)
        iconContainer.setSymbol(
            symbolImage(symbolName, fallback: fallbackSymbol, pointSize: 38, weight: .bold)
        )
        iconContainer.showSpinner(newState == .busy)
        layer?.backgroundColor = background.cgColor
        borderLayer.strokeColor = border.cgColor
    }

    // MARK: NSDraggingDestination

    private func fileURLs(from info: NSDraggingInfo) -> [URL] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        let objects = info.draggingPasteboard.readObjects(
            forClasses: [NSURL.self],
            options: options
        ) as? [NSURL]
        return (objects ?? []).map { $0 as URL }
    }

    private func hasFileURLs(_ info: NSDraggingInfo) -> Bool {
        info.draggingPasteboard.canReadObject(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        )
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard !isBusy, hasFileURLs(sender) else { return [] }
        apply(.hover)
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard !isBusy, hasFileURLs(sender) else { return [] }
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        guard !isBusy, state == .hover else { return }
        apply(.idle)
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        !isBusy && hasFileURLs(sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard !isBusy, hasFileURLs(sender) else { return false }
        let urls = fileURLs(from: sender)
        guard !urls.isEmpty else {
            apply(.failure)
            return false
        }
        onDrop?(urls)
        return true
    }
}

// MARK: - Status card

final class StatusCardView: NSView {
    enum Style {
        case idle
        case working
        case success
        case failure
    }

    private let iconContainer = NSView()
    private let iconView = NSImageView()
    private let spinner = NSProgressIndicator()
    private let titleLabel = label(
        "",
        font: .systemFont(ofSize: 13.5, weight: .semibold),
        color: NSColor(hex: 0x14263F)
    )
    private let detailLabel: NSTextField = {
        let field = label(
            "",
            font: .systemFont(ofSize: 12.5, weight: .regular),
            color: NSColor(hex: 0x536780)
        )
        field.maximumNumberOfLines = 2
        field.lineBreakMode = .byWordWrapping
        field.cell?.usesSingleLineMode = false
        field.cell?.wraps = true
        field.preferredMaxLayoutWidth = 406
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 20
        layer?.cornerCurve = .continuous
        layer?.backgroundColor = NSColor(hex: 0xFFFFFF, alpha: 0.76).cgColor
        layer?.borderWidth = 1
        layer?.borderColor = NSColor(hex: 0xFFFFFF, alpha: 0.92).cgColor
        layer?.shadowColor = NSColor(hex: 0x24477C, alpha: 0.11).cgColor
        layer?.shadowOpacity = 1
        layer?.shadowRadius = 16
        layer?.shadowOffset = CGSize(width: 0, height: -6)

        iconContainer.translatesAutoresizingMaskIntoConstraints = false
        iconContainer.wantsLayer = true
        iconContainer.layer?.cornerRadius = 19
        iconContainer.layer?.cornerCurve = .continuous
        iconContainer.layer?.masksToBounds = true
        addSubview(iconContainer)

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.imageScaling = .scaleProportionallyUpOrDown
        addSubview(iconView)

        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isIndeterminate = true
        spinner.isDisplayedWhenStopped = false
        spinner.appearance = NSAppearance(named: .aqua)
        addSubview(spinner)

        addSubview(titleLabel)
        addSubview(detailLabel)

        NSLayoutConstraint.activate([
            iconContainer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            iconContainer.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconContainer.widthAnchor.constraint(equalToConstant: 38),
            iconContainer.heightAnchor.constraint(equalToConstant: 38),

            iconView.centerXAnchor.constraint(equalTo: iconContainer.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconContainer.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 19),
            iconView.heightAnchor.constraint(equalToConstant: 19),

            spinner.centerXAnchor.constraint(equalTo: iconContainer.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: iconContainer.centerYAnchor),
            spinner.widthAnchor.constraint(equalToConstant: 16),
            spinner.heightAnchor.constraint(equalToConstant: 16),

            titleLabel.leadingAnchor.constraint(equalTo: iconContainer.trailingAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 14),

            detailLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            detailLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            detailLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            detailLabel.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -12),
        ])

        configure(
            style: .idle,
            title: "等待拖入软件",
            detail: "拖入后会清除隔离标记并自动打开，无需管理员权限。"
        )
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.shadowPath = CGPath(
            roundedRect: bounds.insetBy(dx: 4, dy: 4),
            cornerWidth: 18,
            cornerHeight: 18,
            transform: nil
        )
        CATransaction.commit()
    }

    func configure(style: Style, title: String, detail: String) {
        titleLabel.stringValue = title
        detailLabel.stringValue = detail
        detailLabel.toolTip = detail

        let symbolName: String
        let fallbackSymbol: String
        let tint: NSColor
        let background: NSColor
        var spinning = false

        switch style {
        case .idle:
            symbolName = "tray.and.arrow.down.fill"
            fallbackSymbol = "arrow.down.circle.fill"
            tint = NSColor(hex: 0x5C7699)
            background = NSColor(hex: 0xEAF1FA)
        case .working:
            symbolName = "hourglass"
            fallbackSymbol = "clock.fill"
            tint = NSColor(hex: 0x1A63F5)
            background = NSColor(hex: 0xE1EDFF)
            spinning = true
        case .success:
            symbolName = "checkmark.circle.fill"
            fallbackSymbol = "checkmark.circle"
            tint = NSColor(hex: 0x12986A)
            background = NSColor(hex: 0xDEF7EB)
        case .failure:
            symbolName = "exclamationmark.triangle.fill"
            fallbackSymbol = "exclamationmark.circle.fill"
            tint = NSColor(hex: 0xD95535)
            background = NSColor(hex: 0xFFE8E0)
        }

        iconContainer.layer?.backgroundColor = background.cgColor
        iconView.image = symbolImage(symbolName, fallback: fallbackSymbol, pointSize: 16, weight: .semibold)
        iconView.contentTintColor = tint
        spinner.isHidden = !spinning
        iconView.isHidden = spinning
        if spinning {
            spinner.startAnimation(nil)
        } else {
            spinner.stopAnimation(nil)
        }
    }
}

// MARK: - Root content view

final class RootView: NSView {
    var onDrop: (([URL]) -> Void)?
    var onBrowse: (() -> Void)?

    let dropZone = DropZoneView()
    private let statusCard = StatusCardView()
    private let browseButton = NSButton()
    private let brandIcon = NSImageView()
    private let titleLabel = label(
        "安心打开",
        font: .systemFont(ofSize: 23, weight: .bold),
        color: NSColor(hex: 0x10233F)
    )
    private let subtitleLabel = label(
        "TrustDrop · macOS 软件信任助手",
        font: .systemFont(ofSize: 12.5, weight: .medium),
        color: NSColor(hex: 0x61758F)
    )
    private let footerLabel = label(
        "仅移除隔离标记 · 不关闭 Gatekeeper · 文件不会上传",
        font: .systemFont(ofSize: 11.5, weight: .medium),
        color: NSColor(hex: 0x7B8CA6),
        alignment: .center
    )

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        appearance = NSAppearance(named: .aqua)

        let badge = PillBadgeView(text: "仅在本机处理", symbol: "lock.fill")

        brandIcon.translatesAutoresizingMaskIntoConstraints = false
        if let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let image = NSImage(contentsOf: iconURL) {
            brandIcon.image = image
        } else {
            brandIcon.image = NSApp.applicationIconImage
        }
        brandIcon.imageScaling = .scaleProportionallyUpOrDown

        browseButton.translatesAutoresizingMaskIntoConstraints = false
        browseButton.title = "选择文件…"
        browseButton.bezelStyle = .rounded
        browseButton.controlSize = .large
        browseButton.font = .systemFont(ofSize: 13.5, weight: .medium)
        browseButton.image = symbolImage("folder", pointSize: 13, weight: .medium)
        browseButton.imagePosition = .imageLeading
        browseButton.contentTintColor = NSColor(hex: 0x1B4C9C)
        browseButton.target = self
        browseButton.action = #selector(browseTapped)
        browseButton.toolTip = "从访达选择要信任并打开的软件（⌘O）"
        browseButton.setAccessibilityLabel("选择文件")

        dropZone.onDrop = { [weak self] urls in self?.onDrop?(urls) }

        addSubview(brandIcon)
        addSubview(titleLabel)
        addSubview(subtitleLabel)
        addSubview(badge)
        addSubview(dropZone)
        addSubview(browseButton)
        addSubview(statusCard)
        addSubview(footerLabel)

        NSLayoutConstraint.activate([
            brandIcon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 36),
            brandIcon.topAnchor.constraint(equalTo: topAnchor, constant: 52),
            brandIcon.widthAnchor.constraint(equalToConstant: 52),
            brandIcon.heightAnchor.constraint(equalToConstant: 52),

            titleLabel.leadingAnchor.constraint(equalTo: brandIcon.trailingAnchor, constant: 14),
            titleLabel.topAnchor.constraint(equalTo: brandIcon.topAnchor, constant: 1),

            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),

            badge.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -36),
            badge.centerYAnchor.constraint(equalTo: brandIcon.centerYAnchor),

            dropZone.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 36),
            dropZone.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -36),
            dropZone.topAnchor.constraint(equalTo: brandIcon.bottomAnchor, constant: 26),
            dropZone.heightAnchor.constraint(equalToConstant: 298),

            browseButton.centerXAnchor.constraint(equalTo: centerXAnchor),
            browseButton.topAnchor.constraint(equalTo: dropZone.bottomAnchor, constant: 16),
            browseButton.widthAnchor.constraint(equalToConstant: 152),
            browseButton.heightAnchor.constraint(equalToConstant: 34),

            statusCard.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 36),
            statusCard.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -36),
            statusCard.topAnchor.constraint(equalTo: browseButton.bottomAnchor, constant: 16),
            statusCard.heightAnchor.constraint(equalToConstant: 80),

            footerLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            footerLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -22),
            footerLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 24),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isOpaque: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        if let background = NSGradient(
            starting: NSColor(hex: 0xF9FBFF),
            ending: NSColor(hex: 0xE6EEFA)
        ) {
            background.draw(in: bounds, angle: -90)
        }

        if let glow = NSGradient(
            starting: NSColor(hex: 0x5F9BFF, alpha: 0.22),
            ending: NSColor(hex: 0x5F9BFF, alpha: 0.0)
        ) {
            let center = NSPoint(x: bounds.maxX - 50, y: bounds.maxY - 30)
            glow.draw(fromCenter: center, radius: 0, toCenter: center, radius: 330, options: [])
        }

        if let glow = NSGradient(
            starting: NSColor(hex: 0x6EDFD0, alpha: 0.14),
            ending: NSColor(hex: 0x6EDFD0, alpha: 0.0)
        ) {
            let center = NSPoint(x: 30, y: 60)
            glow.draw(fromCenter: center, radius: 0, toCenter: center, radius: 300, options: [])
        }
    }

    @objc private func browseTapped() {
        onBrowse?()
    }

    func setBusy(_ busy: Bool) {
        browseButton.isEnabled = !busy
        dropZone.setBusy(busy)
        if busy {
            statusCard.configure(
                style: .working,
                title: "正在处理，请稍候…",
                detail: "正在清除隔离标记，完成后会自动打开软件。"
            )
        }
    }

    func showResults(_ reports: [TrustReport]) {
        browseButton.isEnabled = true
        dropZone.setBusy(false)
        guard !reports.isEmpty else {
            dropZone.finish(success: false)
            statusCard.configure(style: .failure, title: "没有收到可处理的文件", detail: "请重新拖入 .app、.dmg、.pkg 或 .mpkg 文件。")
            return
        }

        let successes = reports.filter(\.succeeded)
        let failures = reports.filter { !$0.succeeded }

        if reports.count == 1 {
            let report = reports[0]
            if report.succeeded {
                dropZone.finish(success: true)
                statusCard.configure(
                    style: .success,
                    title: Self.successTitle(for: report),
                    detail: Self.successDetail(for: report)
                )
            } else {
                dropZone.finish(success: false)
                statusCard.configure(
                    style: .failure,
                    title: report.clearedButNotOpened
                        ? "已清除隔离标记，但未能打开"
                        : "未能处理「\(report.name)」",
                    detail: report.errorMessage ?? "处理失败，请重试。"
                )
            }
            return
        }

        if failures.isEmpty {
            dropZone.finish(success: true)
            let removed = reports.reduce(0) { $0 + $1.removedCount }
            let detail = removed > 0
                ? "已清除 \(removed) 个隔离标记，并打开了全部 \(reports.count) 个软件。"
                : "未发现隔离标记，已打开全部 \(reports.count) 个软件。"
            statusCard.configure(
                style: .success,
                title: "已处理 \(reports.count) 个软件",
                detail: detail
            )
        } else {
            dropZone.finish(success: false)
            let title: String
            if successes.isEmpty {
                title = reports.allSatisfy(\.clearedButNotOpened)
                    ? "已清除隔离标记，但未能打开软件"
                    : "未能处理拖入的软件"
            } else {
                title = "部分完成：成功 \(successes.count) 个，失败 \(failures.count) 个"
            }
            var detail = failures[0].errorMessage ?? "部分文件处理失败，请重试。"
            if failures.count > 1 {
                detail = "共 \(failures.count) 个文件失败。例如：\(detail)"
            }
            statusCard.configure(style: .failure, title: title, detail: detail)
        }
    }

    private static func successTitle(for report: TrustReport) -> String {
        switch report.kind {
        case .app:
            return "已信任并打开"
        case .dmg:
            return "磁盘映像已准备就绪"
        case .pkg, .mpkg:
            return "安装包已准备就绪"
        case .none:
            return "已处理完成"
        }
    }

    private static func successDetail(for report: TrustReport) -> String {
        switch report.kind {
        case .app:
            if report.removedCount > 0 {
                return "已清理 \(report.removedCount) 个隔离标记，并打开了「\(report.name)」。"
            }
            return "未发现隔离标记，已打开「\(report.name)」。"
        case .dmg:
            if report.removedCount > 0 {
                return "隔离标记已清理，正在打开磁盘映像。请把其中的 App 拖到“应用程序”；如仍被拦截，把 App 拖入本工具。"
            }
            return "未发现隔离标记，正在打开磁盘映像。请把其中的 App 拖到“应用程序”；如仍被拦截，把 App 拖入本工具。"
        case .pkg, .mpkg:
            if report.removedCount > 0 {
                return "隔离标记已清理，正在打开安装器，请按提示完成安装。"
            }
            return "未发现隔离标记，正在打开安装器，请按提示完成安装。"
        case .none:
            return "已打开「\(report.name)」。"
        }
    }
}
