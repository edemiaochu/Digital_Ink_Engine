import UIKit
import PencilKit

final class BenchmarkViewController: UIViewController {
    private let segmentedControl = UISegmentedControl(items: ["PencilKit", "Perf", "LargeDocument"])
    private let container = UIView()
    private var currentView: UIView?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        title = "Benchmarks"

        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .close,
            target: self,
            action: #selector(close)
        )

        segmentedControl.selectedSegmentIndex = 0
        segmentedControl.addTarget(self, action: #selector(segmentChanged), for: .valueChanged)
        segmentedControl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(segmentedControl)

        container.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(container)

        NSLayoutConstraint.activate([
            segmentedControl.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            segmentedControl.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            segmentedControl.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),

            container.topAnchor.constraint(equalTo: segmentedControl.bottomAnchor, constant: 12),
            container.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            container.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            container.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        showPage(0)
    }

    @objc private func segmentChanged() {
        showPage(segmentedControl.selectedSegmentIndex)
    }

    @objc private func close() {
        dismiss(animated: true)
    }

    private func showPage(_ index: Int) {
        currentView?.removeFromSuperview()

        let nextView: UIView
        switch index {
        case 0:
            let canvas = PKCanvasView()
            canvas.backgroundColor = .white
            canvas.drawingPolicy = .pencilOnly
            canvas.tool = PKInkingTool(.pen, color: .black, width: 3)
            canvas.isRulerActive = false
            canvas.accessibilityIdentifier = "pencilKitCanvas"
            nextView = canvas
        case 1:
            nextView = placeholder(
                title: "Perf",
                detail: "Fixed replay and 1k/5k/10k stress scenes arrive in stage 12."
            )
        default:
            nextView = placeholder(
                title: "LargeDocument",
                detail: "100-page / 10k-stroke benchmark arrives in stage 23."
            )
        }

        nextView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(nextView)
        NSLayoutConstraint.activate([
            nextView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            nextView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            nextView.topAnchor.constraint(equalTo: container.topAnchor),
            nextView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        currentView = nextView
    }

    private func placeholder(title: String, detail: String) -> UIView {
        let view = UIView()
        view.backgroundColor = .secondarySystemBackground

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .preferredFont(forTextStyle: .title2)

        let detailLabel = UILabel()
        detailLabel.text = detail
        detailLabel.font = .preferredFont(forTextStyle: .body)
        detailLabel.textColor = .secondaryLabel
        detailLabel.numberOfLines = 0
        detailLabel.textAlignment = .center

        let stack = UIStackView(arrangedSubviews: [titleLabel, detailLabel])
        stack.axis = .vertical
        stack.spacing = 8
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24)
        ])
        return view
    }
}
