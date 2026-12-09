import Foundation
import Network

/// N12: "when signal returns". Calls `back` each time the phone goes from no network to a network.
final class SignalWatch: @unchecked Sendable {
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "EZFeed.signal")
    private var wasOnline = true

    func start(back: @escaping @MainActor () -> Void) {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let online = path.status == .satisfied
            if online, !self.wasOnline { Task { @MainActor in back() } }
            self.wasOnline = online
        }
        monitor.start(queue: queue)
    }

    deinit {
        monitor.cancel()
    }
}
