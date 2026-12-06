import UIKit

final class HUDView: UIView {
    private let label = UILabel()
    private let stateLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor.black.withAlphaComponent(0.62)
        layer.cornerRadius = 8
        layer.masksToBounds = true

        label.font = .monospacedSystemFont(ofSize: 10, weight: .regular)
        label.textColor = .white
        label.numberOfLines = 0

        stateLabel.font = .monospacedSystemFont(ofSize: 10, weight: .semibold)
        stateLabel.textColor = .systemYellow
        stateLabel.numberOfLines = 1

        let stack = UIStackView(arrangedSubviews: [label, stateLabel])
        stack.axis = .vertical
        stack.spacing = 3
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6)
        ])

        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityLabel = "HUD"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(_ metrics: CanvasMetrics) {
        label.text = String(
            format: "FPS %5.1f  p95 %5.1fms  max %5.1fms  drop %d\nsamples %d  coal %d  gaps %d  strokes %d\nevent %.2fms p95 %.2fms  rate %.0f/s\nzoom %.2fx  LOD %.0f  tiles %d  %.0fMB  metal %@  render %.1fx",
            metrics.fps,
            metrics.frameIntervalP95 * 1000,
            metrics.frameIntervalMax * 1000,
            metrics.droppedFrames,
            metrics.totalSamples,
            metrics.coalescedBatches,
            metrics.sampleGapCount,
            metrics.completedStrokes,
            metrics.lastEventMillis,
            metrics.eventP95Millis,
            metrics.sampleRate,
            metrics.zoom,
            metrics.tileLOD,
            metrics.tileCount,
            metrics.tileMemoryMB,
            metrics.metalEnabled ? "on" : "off",
            metrics.renderScale
        )

        switch (metrics.isRecording, metrics.isReplaying) {
        case (true, _):
            stateLabel.text = "REC"
        case (_, true):
            stateLabel.text = "REPLAY"
        default:
            stateLabel.text = "IDLE"
        }
    }
}
