import SwiftUI

// A part being typed into a service or mod form.
struct PartDraft: Identifiable {
    let id = UUID()
    // The saved part this row edits; nil for a new part.
    var savedId: String?
    var name = ""
    var quantity = "1"
    // Per item; the server multiplies by quantity for the total.
    var price = ""
    var url = ""
    var trackPrice = false
    // Price history from the server, for saved parts that are tracked.
    var firstPrice: Double?
    var lowestPrice: Double?
    var lastCheckedAt: String?
    var priceError: String?

    // How the price has moved since the part was added, like "Down $5.00 since added".
    var trend: (down: Bool, text: String)? {
        guard let current = Double(price), let firstPrice, current != firstPrice else { return nil }
        let diff = current - firstPrice
        return (diff < 0, "\(diff < 0 ? "Down" : "Up") \(Format.money(String(format: "%.2f", abs(diff)))) since added")
    }

    var isBlank: Bool {
        name.trimmingCharacters(in: .whitespaces).isEmpty
            && url.trimmingCharacters(in: .whitespaces).isEmpty
            && price.trimmingCharacters(in: .whitespaces).isEmpty
    }
}

extension PartDraft {
    init(scanned part: ScannedPart) {
        self.init(name: part.name, quantity: part.quantity, price: part.price, url: part.url, trackPrice: part.trackPrice)
    }

    init(saved part: CarPart) {
        self.init(
            savedId: part.id,
            name: part.name,
            quantity: String(part.quantity),
            price: part.price ?? "",
            url: part.url?.absoluteString ?? "",
            trackPrice: part.trackPrice,
            firstPrice: part.firstPrice,
            lowestPrice: part.lowestPrice,
            lastCheckedAt: part.lastCheckedAt,
            priceError: part.priceError
        )
    }
}

private nonisolated struct PartBody: Encodable {
    let id: String?
    let name: String
    let url: String
    let quantity: String
    let price: String
    let trackPrice: Bool
}

enum PartsPayload {
    /// The parts list as the JSON string parsePartRows expects. Nil when nothing
    /// was filled in, so the field is left out of the request, unless `keepEmpty`
    /// is set: an edit sends "[]" so removed parts are deleted.
    static func encode(_ parts: [PartDraft], keepEmpty: Bool = false) -> String? {
        let rows = parts.filter { !$0.isBlank }.map { part in
            PartBody(
                id: part.savedId,
                name: part.name,
                url: part.url,
                quantity: part.quantity,
                price: part.price,
                trackPrice: part.trackPrice && !part.url.isEmpty
            )
        }
        guard !rows.isEmpty || keepEmpty, let data = try? JSONEncoder().encode(rows) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

struct PartsSection: View {
    let title: String
    @Binding var parts: [PartDraft]
    // With a car, saved parts can have their price checked right away.
    var carId: String?

    var body: some View {
        Section(title) {
            ForEach($parts) { $part in
                PartEditor(part: $part, carId: carId)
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
    let carId: String?
    @State private var checking = false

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
            if let trend = part.trend {
                Label(trend.text, systemImage: trend.down ? "arrow.down.right" : "arrow.up.right")
                    .font(.footnote)
                    .foregroundStyle(trend.down ? .green : .orange)
            }
            if let lowest = part.lowestPrice, part.trackPrice {
                Text("Lowest seen \(Format.money(String(format: "%.2f", lowest)))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if let error = part.priceError, part.trackPrice {
                Text(error).font(.footnote).foregroundStyle(.red)
            }
            if let carId, let savedId = part.savedId, part.trackPrice, !part.url.isEmpty {
                Button {
                    Task { await checkPrice(carId: carId, partId: savedId) }
                } label: {
                    HStack {
                        Label("Check price now", systemImage: "arrow.clockwise")
                        if checking { ProgressView().padding(.leading, 4) }
                    }
                }
                .buttonStyle(.borderless)
                .disabled(checking)
            }
        }
        .padding(.vertical, 4)
    }

    // Reads the price from the part's link now, then shows what the server saved.
    private func checkPrice(carId: String, partId: String) async {
        struct Check: Decodable { let error: String? }
        checking = true
        defer { checking = false }
        do {
            let result: Check = try await APIClient.shared.request(
                "vehicles/\(carId)/parts/\(partId)/price",
                method: "POST",
                body: Empty()
            )
            let car: CarDetail = try await APIClient.shared.request("vehicles/\(carId)")
            if let fresh = (car.records.flatMap(\.parts) + car.mods.flatMap(\.parts)).first(where: { $0.id == partId }) {
                part.price = fresh.price ?? ""
                part.firstPrice = fresh.firstPrice
                part.lowestPrice = fresh.lowestPrice
                part.lastCheckedAt = fresh.lastCheckedAt
            }
            part.priceError = result.error
        } catch {
            part.priceError = error.localizedDescription
        }
    }
}
