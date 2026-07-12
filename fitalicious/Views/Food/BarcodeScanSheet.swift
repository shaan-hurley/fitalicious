//
//  BarcodeScanSheet.swift
//  fitalicious
//
//  AVFoundation barcode scanner for food logging (EAN-13/EAN-8/UPC-E).
//  Simulator has no camera; shows a designed fallback state there.
//

import SwiftUI
import AVFoundation

struct BarcodeScanSheet: View {
    let onCode: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var cameraUnavailable = false

    var body: some View {
        NavigationStack {
            ZStack {
                if cameraUnavailable {
                    VStack(spacing: Spacing.l) {
                        Image(systemName: "video.slash.fill")
                            .font(.system(size: 34))
                            .foregroundStyle(Color.ash)
                        Text("No camera available")
                            .font(DSFont.display(22, relativeTo: .title3))
                            .foregroundStyle(Color.chalk)
                        Text("Barcode scanning needs a real device. Use search instead.")
                            .dsCaption()
                            .multilineTextAlignment(.center)
                    }
                    .padding(Spacing.xl)
                } else {
                    BarcodeCameraView(
                        onCode: onCode,
                        onUnavailable: { cameraUnavailable = true }
                    )
                    .ignoresSafeArea()

                    // Reticle
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .strokeBorder(Color.chalk.opacity(0.7), lineWidth: 2)
                        .frame(width: 260, height: 140)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.coal)
            .navigationTitle("Scan barcode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .tint(Color.ash)
                }
            }
        }
        .presentationBackground(Color.coal)
    }
}

private struct BarcodeCameraView: UIViewControllerRepresentable {
    let onCode: (String) -> Void
    let onUnavailable: () -> Void

    func makeUIViewController(context: Context) -> ScannerViewController {
        let controller = ScannerViewController()
        controller.onCode = { code in
            // Deliver once; the controller stops its session after a hit.
            onCode(code)
        }
        controller.onUnavailable = onUnavailable
        return controller
    }

    func updateUIViewController(_ uiViewController: ScannerViewController, context: Context) {}
}

final class ScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCode: ((String) -> Void)?
    var onUnavailable: (() -> Void)?

    private let session = AVCaptureSession()
    private var didDeliver = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            onUnavailable?()
            return
        }
        session.addInput(input)

        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else {
            onUnavailable?()
            return
        }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.ean13, .ean8, .upce]

        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        preview.frame = view.bounds
        view.layer.addSublayer(preview)

        DispatchQueue.global(qos: .userInitiated).async { [session] in
            session.startRunning()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        view.layer.sublayers?.first { $0 is AVCaptureVideoPreviewLayer }?.frame = view.bounds
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async { [session] in
                session.stopRunning()
            }
        }
    }

    func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard !didDeliver,
              let object = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let code = object.stringValue else { return }
        didDeliver = true
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        session.stopRunning()
        onCode?(code)
    }
}
