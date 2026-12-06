import UIKit

final class FilterSettingsViewController: UIViewController {
    private let canvasView: CanvasView
    private let minCutoffSlider = UISlider()
    private let betaSlider = UISlider()
    private let fittingSwitch = UISwitch()
    private let predictionSwitch = UISwitch()
    private let minCutoffValueLabel = UILabel()
    private let betaValueLabel = UILabel()

    init(canvasView: CanvasView) {
        self.canvasView = canvasView
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        title = "Filter Settings"

        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .done,
            target: self,
            action: #selector(done)
        )
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "Reset",
            style: .plain,
            target: self,
            action: #selector(reset)
        )

        let settings = canvasView.filterSettings
        minCutoffSlider.minimumValue = 0.5
        minCutoffSlider.maximumValue = 5
        minCutoffSlider.value = Float(settings.minCutoff)

        betaSlider.minimumValue = 0
        betaSlider.maximumValue = 0.1
        betaSlider.value = Float(settings.beta)

        fittingSwitch.isOn = canvasView.isFittingEnabled
        predictionSwitch.isOn = canvasView.isPredictionEnabled

        for slider in [minCutoffSlider, betaSlider] {
            slider.addTarget(self, action: #selector(slidersChanged), for: .valueChanged)
        }
        fittingSwitch.addTarget(self, action: #selector(slidersChanged), for: .valueChanged)
        predictionSwitch.addTarget(self, action: #selector(slidersChanged), for: .valueChanged)

        let stack = UIStackView(arrangedSubviews: [
            sectionTitle("One Euro 滤波"),
            labeledRow("minCutoff", valueLabel: minCutoffValueLabel, control: minCutoffSlider),
            labeledRow("beta", valueLabel: betaValueLabel, control: betaSlider),
            sectionTitle("曲线拟合"),
            labeledRow("Catmull-Rom", valueLabel: nil, control: fittingSwitch),
            sectionTitle("预测"),
            labeledRow("Predicted tail", valueLabel: nil, control: predictionSwitch),
            footnote("短笔画和转角超过 35° 的笔迹会自动跳过拟合，保留汉字转折。预测只用于即时显示，不写入轨迹。")
        ])
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            stack.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -24)
        ])

        updateValueLabels()
    }

    @objc private func slidersChanged() {
        canvasView.updateFilterSettings(
            minCutoff: Double(minCutoffSlider.value),
            beta: Double(betaSlider.value),
            fittingEnabled: fittingSwitch.isOn
        )
        canvasView.setPredictionEnabled(predictionSwitch.isOn)
        updateValueLabels()
    }

    @objc private func reset() {
        minCutoffSlider.value = 2.0
        betaSlider.value = 0.02
        fittingSwitch.isOn = true
        predictionSwitch.isOn = true
        slidersChanged()
    }

    @objc private func done() {
        dismiss(animated: true)
    }

    private func updateValueLabels() {
        minCutoffValueLabel.text = String(format: "%.2f", minCutoffSlider.value)
        betaValueLabel.text = String(format: "%.3f", betaSlider.value)
    }

    private func sectionTitle(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .headline)
        return label
    }

    private func footnote(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .footnote)
        label.textColor = .secondaryLabel
        label.numberOfLines = 0
        return label
    }

    private func labeledRow(_ title: String, valueLabel: UILabel?, control: UIView) -> UIView {
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .preferredFont(forTextStyle: .body)

        let topRow = UIStackView(arrangedSubviews: [titleLabel])
        if let valueLabel {
            valueLabel.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
            valueLabel.textAlignment = .right
            topRow.addArrangedSubview(valueLabel)
        }

        let stack = UIStackView(arrangedSubviews: [topRow, control])
        stack.axis = .vertical
        stack.spacing = 6
        return stack
    }
}
