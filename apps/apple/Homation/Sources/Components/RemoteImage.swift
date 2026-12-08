import SwiftUI
import UIKit

extension URL {
    /// ajoute `t=…` pour forcer le rechargement d'une image de caméra
    func busting(_ v: String) -> URL {
        guard var c = URLComponents(url: self, resolvingAgainstBaseURL: false) else { return self }
        let items = c.queryItems ?? []
        c.queryItems = items + [URLQueryItem(name: "t", value: v)]
        return c.url ?? self
    }
}

/// Image distante qui garde l'image précédente pendant le chargement de la suivante (pas de clignotement).
struct RemoteImage: View {
    let url: URL?
    var contentMode: ContentMode = .fill
    var onResult: ((Bool) -> Void)? = nil
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image { Image(uiImage: image).resizable().aspectRatio(contentMode: contentMode) }
        }
        .task(id: url) {
            guard let url else { return }
            do {
                var req = URLRequest(url: url); req.cachePolicy = .reloadIgnoringLocalCacheData; req.timeoutInterval = 15
                let (data, resp) = try await URLSession.shared.data(for: req)
                guard (resp as? HTTPURLResponse)?.statusCode ?? 200 < 400, let img = UIImage(data: data) else { onResult?(false); return }
                image = img; onResult?(true)
            } catch { if !(error is CancellationError) { onResult?(false) } }
        }
    }
}
