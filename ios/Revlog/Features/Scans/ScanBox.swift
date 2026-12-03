import PhotosUI
import SwiftUI
import UIKit

// Everything a scan needs between the button and the result. The form owns it
// so the photo picker, camera, and consent sheet hang off the form itself:
// presented from a row inside the Form, the photo picker closed itself the
// first time it opened.
@MainActor
@Observable
final class ScanFlow<Result: Decodable> {
    enum Source { case camera, library }

    let path: String
    private let onScanned: (Result, UploadPhoto) -> Void

    var choosing = false
    var usingCamera = false
    var askingConsent = false
    var picked: PhotosPickerItem?
    private(set) var scanning = false
    private(set) var done = false
    var errorMessage: String?
    private var pendingSource: Source?
    private var consentGiven = false

    init(path: String, onScanned: @escaping (Result, UploadPhoto) -> Void) {
        self.path = path
        self.onScanned = onScanned
    }

    func start(_ source: Source, hasConsent: Bool) {
        errorMessage = nil
        done = false
        if hasConsent {
            open(source)
        } else {
            pendingSource = source
            consentGiven = false
            askingConsent = true
        }
    }

    func consentAllowed() {
        consentGiven = true
    }

    // Runs once the consent sheet is fully gone, so the picker isn't presented
    // while the sheet is still animating away.
    func consentSheetClosed() {
        defer { pendingSource = nil }
        guard consentGiven, let source = pendingSource else { return }
        open(source)
    }

    func pickedChanged(_ item: PhotosPickerItem?) {
        guard let item else { return }
        picked = nil
        Task {
            do {
                guard let photo = try await PhotoEditor.prepare(item, done: "Scan photo") else { return }
                await scan(photo)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func cameraFinished(_ image: UIImage?) {
        guard let image else { return }
        Task {
            do {
                let upright = PhotoEditor.working(image)
                guard let photo = try await PhotoEditor.prepare(upright, done: "Scan photo") else { return }
                await scan(photo)
            } catch {
                errorMessage = error.localizedDescription
            }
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

// The scan panel at the top of the service and mod forms. Reads a photo and
// hands the values back for the person to check; nothing is saved here.
// Pair it with .scanPresenters(flow) on the form.
struct ScanBox<Result: Decodable>: View {
    let flow: ScanFlow<Result>
    let label: String
    let intro: String
    let canUpload: Bool

    @Environment(Session.self) private var session

    var body: some View {
        Section {
            if canUpload {
                Menu {
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button("Take photo", systemImage: "camera") { start(.camera) }
                    }
                    Button("Choose from library", systemImage: "photo.on.rectangle") { start(.library) }
                } label: {
                    Label(flow.scanning ? "Reading photo…" : label, systemImage: "doc.viewfinder")
                        .busy(flow.scanning)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                }
                .disabled(flow.scanning)
            } else {
                Label("Confirm your email to scan photos. Resend the link from Account.", systemImage: "doc.viewfinder")
                    .foregroundStyle(.secondary)
            }
        } footer: {
            if let errorMessage = flow.errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            } else if flow.done {
                Text("Filled in from the photo. Check each field before saving.").foregroundStyle(.green)
            } else {
                Text("\(intro) Scans are read by Anthropic's AI.")
            }
        }
    }

    private func start(_ source: ScanFlow<Result>.Source) {
        flow.start(source, hasConsent: session.me?.aiConsent == true)
    }
}

private struct ScanPresenters<Result: Decodable>: ViewModifier {
    @Bindable var flow: ScanFlow<Result>

    func body(content: Content) -> some View {
        content
            .photosPicker(isPresented: $flow.choosing, selection: $flow.picked, matching: .images)
            .onChange(of: flow.picked) { _, item in flow.pickedChanged(item) }
            .fullScreenCover(isPresented: $flow.usingCamera) {
                CameraPicker { flow.cameraFinished($0) }
                    .ignoresSafeArea()
            }
            .sheet(isPresented: $flow.askingConsent, onDismiss: flow.consentSheetClosed) {
                AIConsentSheet { flow.consentAllowed() }
            }
    }
}

extension View {
    func scanPresenters<Result: Decodable>(_ flow: ScanFlow<Result>) -> some View {
        modifier(ScanPresenters(flow: flow))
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
                    Text("Allow and scan")
                    .busy(saving)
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
