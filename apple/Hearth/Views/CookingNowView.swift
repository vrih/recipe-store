import SwiftUI

struct CookingNowView: View {
    @Environment(AppModel.self) private var model
    @Binding var selection: String?

    @State private var cooks: [ActiveCook] = []
    @State private var loaded = false
    @State private var error: String?

    var body: some View {
        List(selection: $selection) {
            ForEach(cooks) { cook in
                VStack(alignment: .leading, spacing: 6) {
                    Text(cook.title)
                    if cook.stepsTotal > 0 {
                        ProgressView(value: Double(cook.stepsDone), total: Double(cook.stepsTotal)) {
                            Text("\(cook.stepsDone) of \(cook.stepsTotal) steps")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.vertical, 4)
                .tag(cook.eid)
            }
        }
        .overlay {
            if cooks.isEmpty && loaded {
                if let error {
                    ContentUnavailableView("Can't load", systemImage: "wifi.exclamationmark", description: Text(error))
                } else {
                    ContentUnavailableView(
                        "Nothing on the hob",
                        systemImage: "frying.pan",
                        description: Text("Recipes you open in cook mode show up here.")
                    )
                }
            }
        }
        .navigationTitle("Cooking Now")
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        guard let client = model.client else { return }
        do {
            cooks = try await client.cooks()
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
        loaded = true
    }
}
