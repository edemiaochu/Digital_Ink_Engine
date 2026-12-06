import UIKit

final class CanvasViewController: UIViewController {
    private let canvasView = CanvasView()
    private let hudView = HUDView()
    private let recordButton = UIButton(type: .system)
    private let replayButton = UIButton(type: .system)
    private let clearButton = UIButton(type: .system)
    private let benchmarksButton = UIButton(type: .system)
    private let filterButton = UIButton(type: .system)
    private let tuneButton = UIButton(type: .system)
    private let brushButton = UIButton(type: .system)
    private let metalButton = UIButton(type: .system)
    private let snapshotButton = UIButton(type: .system)
    private var hudTimer: Timer?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        canvasView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(canvasView)

        configureButton(recordButton, title: "Record", identifier: "recordButton", action: #selector(toggleRecording))
        configureButton(replayButton, title: "Replay", identifier: "replayButton", action: #selector(replay))
        configureButton(clearButton, title: "Clear", identifier: "clearButton", action: #selector(clearCanvas))
        configureButton(benchmarksButton, title: "Benchmarks", identifier: "benchmarksButton", action: #selector(showBenchmarks))
        configureButton(filterButton, title: "Filter On", identifier: "filterButton", action: #selector(toggleFilter))
        configureButton(tuneButton, title: "Tune", identifier: "filterSettingsButton", action: #selector(showFilterSettings))
        configureButton(brushButton, title: "Brush", identifier: "brushButton", action: #selector(showBrushPicker))
        configureButton(metalButton, title: "Metal", identifier: "metalButton", action: #selector(toggleMetal))
        configureButton(snapshotButton, title: "Snapshot", identifier: "snapshotButton", action: #selector(saveSnapshot))

        let toolbar = UIStackView(arrangedSubviews: [recordButton, replayButton, clearButton, brushButton, filterButton, tuneButton, metalButton, benchmarksButton])
        toolbar.axis = .horizontal
        toolbar.spacing = 6
        toolbar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(toolbar)

        hudView.translatesAutoresizingMaskIntoConstraints = false
        hudView.accessibilityIdentifier = "hudView"
        view.addSubview(hudView)
        snapshotButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(snapshotButton)

        NSLayoutConstraint.activate([
            canvasView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            canvasView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            canvasView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            canvasView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            toolbar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            toolbar.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            toolbar.trailingAnchor.constraint(lessThanOrEqualTo: snapshotButton.leadingAnchor, constant: -8),

            snapshotButton.centerYAnchor.constraint(equalTo: toolbar.centerYAnchor),
            snapshotButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12),

            hudView.topAnchor.constraint(equalTo: toolbar.bottomAnchor, constant: 8),
            hudView.leadingAnchor.constraint(equalTo: toolbar.leadingAnchor),
            hudView.widthAnchor.constraint(equalToConstant: 330)
        ])

        startHUD()
        updateFilterButtonTitle()
        updateMetalButtonTitle()
    }

    deinit {
        hudTimer?.invalidate()
    }

    private func configureButton(
        _ button: UIButton,
        title: String,
        identifier: String,
        action: Selector
    ) {
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
        button.accessibilityIdentifier = identifier
        button.backgroundColor = UIColor.systemBackground.withAlphaComponent(0.9)
        button.layer.cornerRadius = 8
        button.contentEdgeInsets = UIEdgeInsets(top: 6, left: 10, bottom: 6, right: 10)
        button.addTarget(self, action: action, for: .touchUpInside)
    }

    private func startHUD() {
        hudTimer?.invalidate()
        hudTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.hudView.update(self.canvasView.metrics())
        }
        hudView.update(canvasView.metrics())
    }

    @objc private func toggleRecording() {
        if canvasView.isCurrentlyRecording {
            let url = canvasView.stopRecording()
            recordButton.setTitle("Record", for: .normal)
            let alert = UIAlertController(
                title: url == nil ? "Recording empty" : "Recording saved",
                message: url?.lastPathComponent ?? "No strokes were recorded.",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            present(alert, animated: true)
        } else {
            canvasView.startRecording()
            recordButton.setTitle("Stop", for: .normal)
        }
    }

    @objc private func replay() {
        canvasView.replayLatest()
    }

    @objc private func clearCanvas() {
        canvasView.clearCanvas()
    }

    @objc private func toggleFilter() {
        canvasView.toggleSmoothing()
        updateFilterButtonTitle()
    }

    private func updateFilterButtonTitle() {
        filterButton.setTitle(canvasView.isSmoothingEnabled ? "Filter On" : "Filter Off", for: .normal)
    }

    @objc private func toggleMetal() {
        guard canvasView.isMetalAvailable else { return }
        canvasView.toggleMetal()
        updateMetalButtonTitle()
    }

    private func updateMetalButtonTitle() {
        if !canvasView.isMetalAvailable {
            metalButton.setTitle("Metal N/A", for: .normal)
            metalButton.isEnabled = false
        } else {
            metalButton.setTitle(canvasView.isMetalEnabled ? "Metal On" : "Metal Off", for: .normal)
        }
    }

    @objc private func showFilterSettings() {
        let controller = FilterSettingsViewController(canvasView: canvasView)
        let navigation = UINavigationController(rootViewController: controller)
        navigation.modalPresentationStyle = .formSheet
        present(navigation, animated: true)
    }

    @objc private func showBrushPicker() {
        let controller = BrushPickerViewController(canvasView: canvasView)
        let navigation = UINavigationController(rootViewController: controller)
        navigation.modalPresentationStyle = .formSheet
        present(navigation, animated: true)
    }

    @objc private func showBenchmarks() {
        let controller = BenchmarkViewController()
        let navigation = UINavigationController(rootViewController: controller)
        navigation.modalPresentationStyle = .formSheet
        present(navigation, animated: true)
    }

    @objc private func saveSnapshot() {
        let saved = canvasView.saveSnapshot() != nil
        let alert = UIAlertController(
            title: saved ? "Snapshot saved" : "Snapshot failed",
            message: saved ? "Saved to the app Documents folder." : "Could not write the snapshot.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}
