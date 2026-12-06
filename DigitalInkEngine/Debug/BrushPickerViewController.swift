import UIKit
import InkCore

final class BrushPickerViewController: UIViewController {
    private let canvasView: CanvasView
    private let segmentedControl: UISegmentedControl
    private let preview = BrushPreviewView()
    private let widthSlider = UISlider()
    private let widthLabel = UILabel()
    private let colorStack = UIStackView()
    private var selectedColor: InkColor

    private static let colors: [InkColor] = [
        .black,
        InkColor(red: 0.1, green: 0.35, blue: 0.85),
        InkColor(red: 0.85, green: 0.15, blue: 0.15),
        InkColor(red: 0.1, green: 0.6, blue: 0.3),
        InkColor(red: 0.95, green: 0.55, blue: 0.1),
        InkColor(red: 0.5, green: 0.2, blue: 0.75)
    ]

    init(canvasView: CanvasView) {
        self.canvasView = canvasView
        self.selectedColor = canvasView.currentBrushColor
        self.segmentedControl = UISegmentedControl(items: canvasView.availableBrushes.map(\.displayName))
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        title = "Brush"

        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .done,
            target: self,
            action: #selector(done)
        )

        let brushes = canvasView.availableBrushes
        if let index = brushes.firstIndex(where: { $0.id == canvasView.currentBrushID }) {
            segmentedControl.selectedSegmentIndex = index
        }
        segmentedControl.addTarget(self, action: #selector(brushChanged), for: .valueChanged)

        widthSlider.minimumValue = 0.5
        widthSlider.maximumValue = 2.0
        widthSlider.value = canvasView.currentBrushWidthScale
        widthSlider.addTarget(self, action: #selector(widthChanged), for: .valueChanged)

        widthLabel.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        widthLabel.textAlignment = .right

        colorStack.axis = .horizontal
        colorStack.spacing = 10
        for (index, color) in Self.colors.enumerated() {
            let button = UIButton(type: .custom)
            button.tag = index
            button.backgroundColor = color.uiColor
            button.layer.cornerRadius = 14
            button.layer.borderWidth = 2
            button.layer.borderColor = UIColor.clear.cgColor
            button.widthAnchor.constraint(equalToConstant: 28).isActive = true
            button.heightAnchor.constraint(equalToConstant: 28).isActive = true
            button.addTarget(self, action: #selector(colorTapped(_:)), for: .touchUpInside)
            colorStack.addArrangedSubview(button)
        }

        let stack = UIStackView(arrangedSubviews: [
            sectionTitle("Brush"),
            segmentedControl,
            sectionTitle("Preview"),
            preview,
            sectionTitle("Color"),
            colorStack,
            labeledRow("Width", valueLabel: widthLabel, control: widthSlider)
        ])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            stack.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20),
            preview.heightAnchor.constraint(equalToConstant: 130)
        ])

        updateSelectionBorder()
        updatePreview()
    }

    @objc private func brushChanged() {
        let index = segmentedControl.selectedSegmentIndex
        guard index >= 0, index < canvasView.availableBrushes.count else { return }
        canvasView.selectBrush(id: canvasView.availableBrushes[index].id)
        updatePreview()
    }

    @objc private func colorTapped(_ sender: UIButton) {
        guard sender.tag >= 0, sender.tag < Self.colors.count else { return }
        selectedColor = Self.colors[sender.tag]
        canvasView.setBrushColor(selectedColor)
        updateSelectionBorder()
        updatePreview()
    }

    @objc private func widthChanged() {
        canvasView.setBrushWidthScale(widthSlider.value)
        updatePreview()
    }

    @objc private func done() {
        dismiss(animated: true)
    }

    private func updateSelectionBorder() {
        for case let button as UIButton in colorStack.arrangedSubviews {
            let matches = button.tag < Self.colors.count
                && Self.colors[button.tag] == selectedColor
            button.layer.borderColor = matches ? UIColor.label.cgColor : UIColor.clear.cgColor
        }
    }

    private func updatePreview() {
        let configuration = canvasView.availableBrushes.first(where: { $0.id == canvasView.currentBrushID })
            ?? BrushLibrary.standard.defaultConfiguration
        widthLabel.text = String(format: "%.2fx", canvasView.currentBrushWidthScale)
        preview.update(
            configuration: configuration,
            color: selectedColor,
            widthScale: canvasView.currentBrushWidthScale
        )
    }

    private func sectionTitle(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .headline)
        return label
    }

    private func labeledRow(_ title: String, valueLabel: UILabel, control: UIView) -> UIView {
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .preferredFont(forTextStyle: .body)
        let topRow = UIStackView(arrangedSubviews: [titleLabel, valueLabel])
        topRow.axis = .horizontal
        let stack = UIStackView(arrangedSubviews: [topRow, control])
        stack.axis = .vertical
        stack.spacing = 4
        return stack
    }
}

private final class BrushPreviewView: UIView {
    private var configuration = BrushLibrary.standard.defaultConfiguration
    private var color = InkColor.black
    private var widthScale: Float = 1

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .secondarySystemBackground
        layer.cornerRadius = 10
        layer.masksToBounds = true
        isOpaque = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(configuration: BrushConfiguration, color: InkColor, widthScale: Float) {
        self.configuration = configuration
        self.color = color
        self.widthScale = widthScale
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), bounds.width > 20 else { return }
        UIColor.secondarySystemBackground.setFill()
        context.fill(bounds)

        var stroke = InkStroke(
            brushID: configuration.id,
            color: color,
            width: configuration.baseWidth * widthScale
        )
        let midY = bounds.midY
        let count = 60
        for index in 0..<count {
            let fraction = Float(index) / Float(count - 1)
            let x = 14 + CGFloat(fraction) * (bounds.width - 28)
            let y = midY + CGFloat(sin(fraction * Float.pi * 2) * 24)
            let pressure = 0.25 + 0.65 * sin(Float.pi * fraction)
            stroke.append(InkPoint(
                x: Float(x),
                y: Float(y),
                timestamp: Double(index) / 120.0,
                pressure: pressure,
                altitude: 1.2,
                azimuth: 0
            ))
        }
        stroke.finalize()

        let library = BrushLibrary(presets: [configuration])
        InkCGRenderer.draw(
            strokes: [stroke],
            activeStroke: nil,
            brushLibrary: library,
            in: context,
            transform: PageTransform()
        )
    }
}
