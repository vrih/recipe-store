import SwiftUI

/// Shared server-address form used by first-run setup and Settings.
struct ServerForm: View {
    @Environment(AppModel.self) private var model
    @State private var address = ""
    @State private var status: Status = .idle
    var onConnected: () -> Void = {}

    enum Status: Equatable {
        case idle, checking
        case ok(Int)
        case failed(String)
    }

    var body: some View {
        Section {
            TextField("Server address", text: $address, prompt: Text("nas.tailnet.ts.net:3000"))
                .textContentType(.URL)
                .autocorrectionDisabled()
                #if os(iOS)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                #endif
                .onSubmit(connect)
            Button(action: connect) {
                HStack {
                    Text("Connect")
                    if status == .checking {
                        Spacer()
                        ProgressView().controlSize(.small)
                    }
                }
            }
            .disabled(address.trimmingCharacters(in: .whitespaces).isEmpty || status == .checking)
        } footer: {
            switch status {
            case .ok(let count):
                Label("Connected — \(count) recipes.", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            case .failed(let message):
                Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
            default:
                Text("The address you use for Hearth in the browser, e.g. your Tailscale hostname and port.")
            }
        }
        .onAppear { address = model.serverURL?.absoluteString ?? "" }
    }

    private func connect() {
        guard let url = AppModel.normalize(address) else {
            status = .failed("That doesn't look like an address.")
            return
        }
        status = .checking
        Task {
            do {
                let health = try await APIClient(baseURL: url).health()
                status = .ok(health.recipeCount)
                address = url.absoluteString
                model.setServer(url)
                await model.refreshSidebar()
                onConnected()
            } catch {
                status = .failed("Couldn't reach Hearth at \(url.absoluteString): \(error.localizedDescription)")
            }
        }
    }
}

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            ServerForm()
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        #if os(iOS)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
        #endif
    }
}

struct ServerSetupView: View {
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 8) {
                        Image(systemName: "frying.pan.fill")
                            .font(.system(size: 48))
                            .foregroundStyle(.tint)
                        Text("Welcome to Hearth").font(.title.bold())
                        Text("Connect to your recipe server to get started.")
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical)
                }
                ServerForm()
            }
            .formStyle(.grouped)
            .frame(maxWidth: 560)
        }
    }
}
