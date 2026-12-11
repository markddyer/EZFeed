import UIKit
import UniformTypeIdentifiers

/// E14: Safari's Share button. Saves the link and the page as Safari shows it into the App Group for EZFeed, then
/// says "Saved for EZFeed." The app reads and checks the page at its next open. No AI runs here.
final class ShareViewController: UIViewController {
    private let line = UILabel()

    /// The page from Safari is kept only up to the app's own page limit (E20: 5 MB); a bigger one is left for the
    /// app to download, which then refuses it with its own message.
    nonisolated static let pageBytes = 5_000_000

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        line.font = .preferredFont(forTextStyle: .headline)
        line.adjustsFontForContentSizeCategory = true
        line.textAlignment = .center
        line.numberOfLines = 0
        line.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(line)
        NSLayoutConstraint.activate([
            line.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            line.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            line.leadingAnchor.constraint(greaterThanOrEqualTo: view.layoutMarginsGuide.leadingAnchor),
            line.trailingAnchor.constraint(lessThanOrEqualTo: view.layoutMarginsGuide.trailingAnchor),
        ])
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        Task { await save(providers) }
    }

    private func save(_ providers: [NSItemProvider]) async {
        let found = await read(providers)
        var saved = false
        if let found, let folder = SharedPage.folder() {
            let page = SharedPage(link: found.link, html: found.html, savedAt: Date())
            saved = (try? SharedPage.save(page, in: folder)) != nil
        }
        line.text = saved ? "Saved for EZFeed." : "Not saved."
        // Long enough to read; a failure a little longer.
        try? await Task.sleep(for: .seconds(saved ? 1.5 : 3))
        extensionContext?.completeRequest(returningItems: nil)
    }

    /// Safari's page script result first (link and page); otherwise a plain web link, which the app downloads. Only
    /// plain strings leave the item providers' callbacks, so nothing unsafe crosses threads (Swift 6).
    private func read(_ providers: [NSItemProvider]) async -> (link: String, html: String?)? {
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.propertyList.identifier) {
            // Build choice: `loadItem` is deprecated in iOS 27, but it is still the only documented way to receive a
            // Safari page script's result (a dictionary, which `loadObject` cannot read). Its one warning stays.
            let found: (link: String, html: String?)? = await withCheckedContinuation { done in
                provider.loadItem(forTypeIdentifier: UTType.propertyList.identifier, options: nil) { item, _ in
                    let results = (item as? NSDictionary)?[NSExtensionJavaScriptPreprocessingResultsKey] as? NSDictionary
                    guard let link = results?["link"] as? String, !link.isEmpty else {
                        return done.resume(returning: nil)
                    }
                    let html = (results?["html"] as? String).flatMap {
                        $0.isEmpty || $0.utf8.count > Self.pageBytes ? nil : $0
                    }
                    done.resume(returning: (link, html))
                }
            }
            if let found { return found }
        }
        for provider in providers where provider.canLoadObject(ofClass: URL.self) {
            let link: String? = await withCheckedContinuation { done in
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    done.resume(returning: url.flatMap { $0.scheme?.hasPrefix("http") == true ? $0.absoluteString : nil })
                }
            }
            if let link { return (link, nil) }
        }
        return nil
    }
}
