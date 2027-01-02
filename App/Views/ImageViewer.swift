import Photos
import SwiftUI
import UIKit

/// A photo to look at in full screen.
struct OpenedPhoto: Identifiable {
    let media: Media
    let title: String
    let date: Date
    var id: String { media.url }

    init?(_ message: Message) {
        guard case .image(let media, _, _) = message.content else { return nil }
        self.media = media
        title = message.isOwn ? "You" : message.senderName
        date = message.date
    }
}

/// Pinch or double-tap to zoom, swipe down to close.
struct ImageViewer: View {
    let photo: OpenedPhoto

    @Environment(\.dismiss) private var dismiss
    @Environment(\.mediaLoader) private var loader
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var image: UIImage?
    /// The original, ready to share.
    @State private var file: URL?
    @State private var hasFailed = false
    @State private var attempt = 0
    @State private var isZoomed = false
    /// Changes to ask for the other zoom level.
    @State private var zoomRequest = 0
    @State private var showsControls = true
    @State private var drag: CGFloat = 0
    @State private var notice: Notice?

    private struct Notice: Identifiable {
        let id = UUID()
        let title: String
        let detail: String
        var opensSettings = false
    }

    var body: some View {
        ZStack {
            Color.black.opacity(1 - min(abs(drag) / 600, 0.5)).ignoresSafeArea()
            content.offset(y: drag).ignoresSafeArea()
            if showsControls { controls }
        }
        .environment(\.colorScheme, .dark)
        .presentationBackground(.clear)
        .statusBarHidden(!showsControls)
        .task(id: attempt) { await load() }
        .alert(notice?.title ?? "", isPresented: isPresent($notice), presenting: notice) { notice in
            if notice.opensSettings {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                Button("Cancel", role: .cancel) {}
            } else {
                Button("OK") {}
            }
        } message: { Text($0.detail) }
        .accessibilityAction(.escape) { dismiss() }
    }

    @ViewBuilder private var content: some View {
        if let image {
            ZoomView(image: image, zoomRequest: zoomRequest, isAnimated: !reduceMotion, isZoomed: $isZoomed) {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { showsControls.toggle() }
            } onDrag: { distance in
                drag = max(0, distance)
            } onRelease: { speed in
                if drag > 120 || (drag > 20 && speed > 800) { dismiss() } else {
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.3)) { drag = 0 }
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Photo from \(photo.title), \(photo.date.formatted(date: .abbreviated, time: .shortened))")
            .accessibilityAddTraits(.isImage)
        } else if hasFailed {
            ContentUnavailableView {
                Label("Couldn't load this photo", systemImage: "photo")
            } description: {
                Text("Check your connection.")
            } actions: {
                Button("Try again") { attempt += 1 }
            }
        } else {
            ProgressView().tint(.white)
        }
    }

    private var controls: some View {
        VStack {
            HStack(alignment: .top) {
                button("Close", "xmark") { dismiss() }
                Spacer(minLength: 8)
                VStack(spacing: 2) {
                    Text(photo.title).font(.headline).lineLimit(1)
                    Text(photo.date.formatted(.dateTime.day().month().hour().minute())).font(.footnote).opacity(0.8)
                }
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.6), radius: 4)
                .frame(minHeight: 44)
                Spacer(minLength: 8)
                Menu {
                    Button("Save to Photos", systemImage: "square.and.arrow.down", action: save)
                } label: { Glyph(symbol: "ellipsis", color: .white, size: 44) }
                    .buttonStyle(.plain)
                    .disabled(file == nil)
                    .accessibilityLabel("More")
            }
            Spacer()
            HStack {
                if let file {
                    ShareLink(item: file) { Glyph(symbol: "square.and.arrow.up", color: .white) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Share")
                }
                Spacer()
                if image != nil {
                    button(isZoomed ? "Fit to screen" : "Zoom in",
                           isZoomed ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right", size: 48) { zoomRequest += 1 }
                }
            }
        }
        .padding(16)
        .opacity(drag > 0 ? 0 : 1)
    }

    private func button(_ title: String, _ symbol: String, size: CGFloat = 44, action: @escaping () -> Void) -> some View {
        Button(action: action) { Glyph(symbol: symbol, color: .white, size: size) }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
    }

    private func load() async {
        hasFailed = false
        // The version in the chat is usually there already, so there is something to see at once.
        image = loader?.cached(photo.media, size: 900)
        if let original = await loader?.image(photo.media, size: nil) { image = original } else { hasFailed = image == nil }
        file = try? await loader?.photoFile(photo.media)
    }

    private func save() {
        guard let file else { return }
        Task {
            guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else {
                notice = Notice(title: "Photos access is off", detail: "Allow Pip to add photos in Settings.", opensSettings: true)
                return
            }
            do {
                try await PHPhotoLibrary.shared().performChanges { PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: file, options: nil) }
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                notice = Notice(title: "Saved to Photos", detail: "You'll find it in your library.")
            } catch {
                notice = Notice(title: "Couldn't save this photo", detail: friendlyMessage(for: error))
            }
        }
    }
}

/// UIKit's own zooming, which also lets you move around a zoomed photo.
private struct ZoomView: UIViewRepresentable {
    let image: UIImage
    let zoomRequest: Int
    let isAnimated: Bool
    @Binding var isZoomed: Bool
    let onTap: () -> Void
    /// A drag down while the photo isn't zoomed, and its speed once the finger lifts.
    let onDrag: (CGFloat) -> Void
    let onRelease: (CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> ZoomingImageView {
        let view = ZoomingImageView()
        view.delegate = context.coordinator
        let twice = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tappedTwice))
        twice.numberOfTapsRequired = 2
        let once = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tappedOnce))
        once.require(toFail: twice)
        view.addGestureRecognizer(twice)
        view.addGestureRecognizer(once)
        let drag = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.dragged))
        drag.maximumNumberOfTouches = 1
        drag.delegate = context.coordinator
        view.addGestureRecognizer(drag)
        return view
    }

    func updateUIView(_ view: ZoomingImageView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        view.image = image
        if coordinator.zoomRequest != zoomRequest {
            coordinator.zoomRequest = zoomRequest
            Task { view.toggleZoom(at: CGPoint(x: view.picture.bounds.midX, y: view.picture.bounds.midY), isAnimated: isAnimated) }
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIScrollViewDelegate, UIGestureRecognizerDelegate {
        var parent: ZoomView
        var zoomRequest: Int

        init(_ parent: ZoomView) {
            self.parent = parent
            zoomRequest = parent.zoomRequest
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { (scrollView as? ZoomingImageView)?.picture }

        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            (scrollView as? ZoomingImageView)?.centre()
            let isZoomed = scrollView.zoomScale > 1.01
            if parent.isZoomed != isZoomed { parent.isZoomed = isZoomed }
        }

        @objc func tappedTwice(_ tap: UITapGestureRecognizer) {
            guard let view = tap.view as? ZoomingImageView else { return }
            view.toggleZoom(at: tap.location(in: view.picture), isAnimated: parent.isAnimated)
        }

        @objc func tappedOnce() { parent.onTap() }

        @objc func dragged(_ pan: UIPanGestureRecognizer) {
            // Measured in the window, because the photo itself follows the finger.
            switch pan.state {
            case .changed: parent.onDrag(pan.translation(in: nil).y)
            case .ended: parent.onRelease(pan.velocity(in: nil).y)
            case .cancelled, .failed: parent.onRelease(0)
            default: break
            }
        }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer, let view = pan.view as? ZoomingImageView else { return true }
            let velocity = pan.velocity(in: view)
            return view.zoomScale <= 1.01 && velocity.y > abs(velocity.x)
        }

        /// The photo's own scrolling has nowhere to go at this size, but still takes part.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            recognizer is UIPanGestureRecognizer && other === recognizer.view.flatMap { ($0 as? UIScrollView)?.panGestureRecognizer }
        }
    }
}

private final class ZoomingImageView: UIScrollView {
    let picture = UIImageView()
    private var laidOutSize = CGSize.zero

    var image: UIImage? {
        didSet {
            guard image !== oldValue else { return }
            picture.image = image
            // The original replaces a small version of the same picture, so keep the zoom when the shape is the same.
            if let old = oldValue, let image, abs(old.size.width / old.size.height - image.size.width / image.size.height) < 0.02 { return }
            laidOutSize = .zero
            setNeedsLayout()
        }
    }

    init() {
        super.init(frame: .zero)
        picture.contentMode = .scaleAspectFit
        addSubview(picture)
        maximumZoomScale = 5
        bouncesZoom = true
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
    }

    required init?(coder: NSCoder) { fatalError("Not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != laidOutSize, let size = image?.size, size.width > 0, size.height > 0, bounds.width > 0 else { return }
        laidOutSize = bounds.size
        zoomScale = 1
        let scale = min(bounds.width / size.width, bounds.height / size.height)
        picture.frame = CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale)
        contentSize = picture.frame.size
        centre()
    }

    /// Keeps a picture smaller than the screen in the middle.
    func centre() {
        let (x, y) = (max(0, (bounds.width - contentSize.width) / 2), max(0, (bounds.height - contentSize.height) / 2))
        contentInset = UIEdgeInsets(top: y, left: x, bottom: y, right: x)
    }

    func toggleZoom(at point: CGPoint, isAnimated: Bool) {
        guard zoomScale <= 1.01 else { return setZoomScale(1, animated: isAnimated) }
        let size = CGSize(width: bounds.width / 2.5, height: bounds.height / 2.5)
        zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height), animated: isAnimated)
    }
}
