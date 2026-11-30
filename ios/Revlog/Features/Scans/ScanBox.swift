import PhotosUI
import SwiftUI
import UIKit

// The scan panel at the top of the service and mod forms. Reads a photo and
// hands the values back for the person to check; nothing is saved here.
struct ScanBox<Result: Decodable>: View {
    let path: String
    let label: String
    let intro: String
    let canUpload: Bool
    let onScanned: (Result, UploadPhoto) -> Void

    @Environment(Session.self) private var session
    @State private var choosing = false
    @State private var usingCamera = false
    @State private var picked: PhotosPickerItem?
    @State private var askingConsent = false
    @State private var pendingSource: Source?
    @State private var scanning = false
    @State private var done = false
    @State private var errorMessage: String?

    private enum Source { case camera, library }

    var body: some View {
        Section {
            if canUpload {
                Menu {
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button("Take photo", systemImage: "camera") { start(.camera) }
                    }
                    Button("Choose from library", systemImage: "photo.on.rectangle") { start(.library) }
                } label: {
                    HStack {
                        Label(scanning ? "Reading photo…" : label, systemImage: "doc.viewfinder")
                        if scanning {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(scanning)
            } else {
                Label("Confirm your email to scan photos. Resend the link from Account.", systemImage: "doc.viewfinder")
                    .foregroundStyle(.secondary)
            }
        } footer: {
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            } else if done {
                Text("Filled in from the photo. Check each field before saving.").foregroundStyle(.green)
            } else {
                Text("\(intro) Scans are read by Anthropic's AI.")
            }
        }
        .photosPicker(isPresented: $choosing, selection: $picked, matching: .images)
        .onChange(of: picked) { _, item in
            guard let item else { return }
            picked = nil
            Task {
                do {
                    await scan(try await PhotoPrep.load(item))
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
        }
        .fullScreenCover(isPresented: $usingCamera) {
            CameraPicker { image in
                guard let image else { return }
                Task {
                    do {
                        await scan(try PhotoPrep.prepare(image))
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $askingConsent) {
            AIConsentSheet {
                if let source = pendingSource { open(source) }
            }
        }
    }

    private func start(_ source: Source) {
        errorMessage = nil
        done = false
        if session.me?.aiConsent == true {
            open(source)
        } else {
            pendingSource = source
            askingConsent = true
        }
    }

    private func open(_ source: Source) {
        switch source {
        case .camera: usingCamera = true
        case .library: choosing = true
        }
    }

    private func scan(_ photo: UploadPhoto) async {
        scanning = true
        defer { scanning = false }
        do {
            let result: Result = try await APIClient.shared.upload(path, photo: photo)
            onScanned(result, photo)
            done = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// Asks before anything is sent to the AI service, in the website's words.
struct AIConsentSheet: View {
    let onAllowed: () -> Void
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var saving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Revlog uses Anthropic, an AI company, to read your files. Each file you scan goes to Anthropic, along with anything in it, such as your name, address, VIN, or what you paid.")
                Text("Anthropic reads it and sends back the details for you to check. It doesn't use your files to train its AI. You can turn this off in Account.")
                Link("How scanning works", destination: URL(string: "\(Config.siteURL.absoluteString)/privacy#ai-scanning") ?? Config.siteURL)
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
                Spacer()
                Button {
                    Task { await allow() }
                } label: {
                    ZStack {
                        Text("Allow and scan").opacity(saving ? 0 : 1)
                        if saving { ProgressView() }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                Button("Not now", role: .cancel) { dismiss() }
                    .frame(maxWidth: .infinity)
            }
            .foregroundStyle(.primary)
            .padding()
            .navigationTitle("Send this to Anthropic's AI?")
            .themedScreen()
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }

    private func allow() async {
        saving = true
        errorMessage = nil
        defer { saving = false }
        do {
            try await session.setAiConsent(true)
            dismiss()
            onAllowed()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    let onFinish: (UIImage?) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            parent.onFinish(info[.originalImage] as? UIImage)
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onFinish(nil)
            parent.dismiss()
        }
    }
}
