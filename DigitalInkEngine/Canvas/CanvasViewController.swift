import UIKit

final class CanvasViewController: UIViewController {
    private let canvasView = CanvasView()
    private let snapshotButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        canvasView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(canvasView)

        snapshotButton.translatesAutoresizingMaskIntoConstraints = false
        snapshotButton.setTitle("Snapshot", for: .normal)
        snapshotButton.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
        snapshotButton.accessibilityIdentifier = "snapshotButton"
        snapshotButton.backgroundColor = UIColor.systemBackground.withAlphaComponent(0.88)
        snapshotButton.layer.cornerRadius = 8
        snapshotButton.contentEdgeInsets = UIEdgeInsets(top: 6, left: 10, bottom: 6, right: 10)
        snapshotButton.addTarget(self, action: #selector(saveSnapshot), for: .touchUpInside)
        view.addSubview(snapshotButton)

        NSLayoutConstraint.activate([
            canvasView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            canvasView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            canvasView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            canvasView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            snapshotButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),
            snapshotButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12)
        ])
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
