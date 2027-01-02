import AVFoundation
import PhotosUI
import SwiftUI
import UIKit

/// The plus button: choose what to send.
struct AttachmentButton: View {
    let rules: ChatRules
    let onPick: ([Attachment]) -> Void
    let onError: (Error) -> Void

    @State private var showsPhotos = false
    @State private var showsCamera = false
    @State private var showsFiles = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var isPreparing = false

    private var photoFilter: PHPickerFilter? {
        switch (rules.canSend("m.image"), rules.canSend("m.video")) {
        case (true, true): .any(of: [.images, .videos])
        case (true, false): .images
        case (false, true): .videos
        case (false, false): nil
        }
    }

    var body: some View {
        if photoFilter != nil || rules.canSend("m.file") {
            Menu {
                if photoFilter != nil { Button("Photos and videos", systemImage: "photo.on.rectangle") { showsPhotos = true } }
                if rules.canSend("m.image"), UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button("Camera", systemImage: "camera") { openCamera() }
                }
                if rules.canSend("m.file") { Button("Files", systemImage: "folder") { showsFiles = true } }
            } label: {
                Glyph(symbol: "plus", isBusy: isPreparing)
            }
            .buttonStyle(.plain)
            // Photos first, even though the menu opens upwards.
            .menuOrder(.fixed)
            .tint(Theme.label)
            .disabled(isPreparing)
            .accessibilityLabel("Add photos or files")
            .photosPicker(isPresented: $showsPhotos, selection: $photos, maxSelectionCount: 10, matching: photoFilter)
            .onChange(of: photos) { _, items in
                guard !items.isEmpty else { return }
                photos = []
                prepare {
                    var result: [Attachment] = []
                    for item in items { result.append(try await Attachment.load(item)) }
                    return result
                }
            }
            .fileImporter(isPresented: $showsFiles, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
                prepare { try result.get().map(Attachment.file) }
            }
            .fullScreenCover(isPresented: $showsCamera) {
                CameraView { data in prepare { [try Attachment.image(data)] } }.ignoresSafeArea()
            }
        }
    }

    private func openCamera() {
        Task {
            if await AVCaptureDevice.requestAccess(for: .video) { showsCamera = true } else { onError(AccessError.camera) }
        }
    }

    private func prepare(_ load: @escaping () async throws -> [Attachment]) {
        isPreparing = true
        Task {
            do {
                let attachments = try await load()
                if !attachments.isEmpty { onPick(attachments) }
            } catch {
                onError(error)
            }
            isPreparing = false
        }
    }
}

/// A last look before sending, with an optional caption.
struct AttachmentPreview: View {
    let chat: Chat
    let rules: ChatRules
    let isOnline: Bool
    let onSend: ([Attachment], String) -> Void

    @State var attachments: [Attachment]
    @State private var caption = ""
    @Environment(\.dismiss) private var dismiss

    private var problem: String? {
        attachments.lazy.compactMap {
            rules.problem(messageType: $0.messageType, mimeType: $0.mimeType, size: $0.size, network: chat.network)
        }.first
    }

    private var allowsCaption: Bool { attachments.first.map { rules.canCaption($0.messageType) } ?? false }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                TabView {
                    ForEach(attachments) { attachment in
                        page(attachment).padding(.horizontal, 16).padding(.bottom, attachments.count > 1 ? 44 : 0)
                    }
                }
                .tabViewStyle(.page)
                .indexViewStyle(.page(backgroundDisplayMode: .always))
                if let problem { WarningCard(title: "This can't be sent", detail: problem).padding(.horizontal, 16) }
                if allowsCaption {
                    TextField("Add a caption", text: $caption, axis: .vertical)
                        .lineLimit(1...4)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Theme.rule))
                        .padding(.horizontal, 16)
                }
            }
            .padding(.vertical, 12)
            .navigationTitle("Send to \(chat.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") {
                    dismiss()
                    attachments.forEach { $0.delete() }
                } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send") {
                        dismiss()
                        onSend(attachments, caption)
                    }
                    .disabled(problem != nil || !isOnline)
                }
            }
        }
        .tint(Theme.action)
    }

    @ViewBuilder private func page(_ attachment: Attachment) -> some View {
        if let image = attachment.preview {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .clipShape(.rect(cornerRadius: 16))
                .overlay { if attachment.kind == .video { PlaySymbol() } }
                .accessibilityLabel(attachment.kind == .video ? "Video" : "Photo")
        } else {
            VStack(spacing: 10) {
                Image(systemName: "doc").font(.system(size: 54)).foregroundStyle(Theme.action)
                Text(attachment.name).font(.headline).multilineTextAlignment(.center)
                Text(attachment.size.formatted(.byteCount(style: .file))).foregroundStyle(Theme.secondary)
            }
        }
    }
}

struct PlaySymbol: View {
    var body: some View {
        Image(systemName: "play.fill")
            .font(.title2)
            .foregroundStyle(.white)
            .frame(width: 54, height: 54)
            .background(.black.opacity(0.55), in: .circle)
    }
}

private struct CameraView: UIViewControllerRepresentable {
    let onPhoto: (Data) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let controller = UIImagePickerController()
        controller.sourceType = .camera
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let parent: CameraView
        init(_ parent: CameraView) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage, let data = image.jpegData(compressionQuality: 0.95) { parent.onPhoto(data) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
