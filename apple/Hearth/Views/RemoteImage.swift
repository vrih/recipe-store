import SwiftUI

/// An image from the recipe server, filling its frame, with a quiet placeholder.
struct RemoteImage: View {
    @Environment(AppModel.self) private var model
    let path: String?

    var body: some View {
        Color.secondary.opacity(0.12)
            .overlay {
                if let url = model.client?.resolve(path) {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else if phase.error != nil {
                            placeholder
                        }
                    }
                } else {
                    placeholder
                }
            }
            .clipped()
    }

    private var placeholder: some View {
        Image(systemName: "fork.knife")
            .font(.title2)
            .foregroundStyle(.tertiary)
    }
}
