import SwiftUI

// A part being typed into a service or mod form.
struct PartDraft: Identifiable {
    let id = UUID()
    var name = ""
    var quantity = "1"
    // Per item; the server multiplies by quantity for the total.
    var price = ""
    var url = ""
    var trackPrice = false

    var isBlank: Bool {
        name.trimmingCharacters(in: .whitespaces).isEmpty
            && url.trimmingCharacters(in: .whitespaces).isEmpty
            && price.trimmingCharacters(in: .whitespaces).isEmpty
    }
}

private nonisolated struct PartBody: Encodable {
    let name: String
    let url: String
    let quantity: String
    let price: String
    let trackPrice: Bool
}

enum PartsPayload {
    /// The parts list as the JSON string parsePartRows expects, or nil when
    /// nothing was filled in, so the field is left out of the request.
    static func encode(_ parts: [PartDraft]) -> String? {
        let rows = parts.filter { !$0.isBlank }.map { part in
            PartBody(
                name: part.name,
                url: part.url,
                quantity: part.quantity,
                price: part.price,
                trackPrice: part.trackPrice && !part.url.isEmpty
            )
        }
        guard !rows.isEmpty, let data = try? JSONEncoder().encode(rows) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

struct PartsSection: View {
    let title: String
    @Binding var parts: [PartDraft]

    var body: some View {
        Section(title) {
            ForEach($parts) { $part in
                PartEditor(part: $part)
            }
            .onDelete { parts.remove(atOffsets: $0) }
            Button("Add part", systemImage: "plus") {
                withAnimation { parts.append(PartDraft()) }
            }
        }
    }
}

private struct PartEditor: View {
    @Binding var part: PartDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Part name, like Oil filter", text: $part.name)
            HStack {
                TextField("Qty", text: $part.quantity)
                    .keyboardType(.numberPad)
                    .frame(width: 48)
                Divider()
                TextField("Price each", text: $part.price)
                    .keyboardType(.decimalPad)
            }
            TextField("Store link (optional)", text: $part.url)
                .keyboardType(.URL)
                .textContentType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !part.url.isEmpty {
                Toggle("Track price", isOn: $part.trackPrice)
            }
        }
        .padding(.vertical, 4)
    }
}
