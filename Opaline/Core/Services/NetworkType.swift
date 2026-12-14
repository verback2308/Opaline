import Foundation
import Network
import SystemConfiguration

extension Notification.Name {
    /// Posted on the main queue when the device moves between Wi-Fi and
    /// cellular. See `NetworkType.startMonitoring`.
    static let networkTypeDidChange = Notification.Name("NetworkTypeDidChange")
}

/// Wi-Fi against cellular, the only distinction the quality preference needs
/// (#108). `isCellular` answers synchronously at the moment a stream is
/// picked; `startMonitoring` reports a change during playback, so a video
/// that started on Wi-Fi drops to the cellular quality when Wi-Fi goes.
enum NetworkType {
    private static let monitor = NWPathMonitor()
    private static var lastIsCellular = false
    private static var hasPath = false

    static var isCellular: Bool {
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        let reachability = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                SCNetworkReachabilityCreateWithAddress(nil, $0)
            }
        }
        guard let reachability else {
            return false
        }
        var flags = SCNetworkReachabilityFlags()
        guard SCNetworkReachabilityGetFlags(reachability, &flags) else {
            return false
        }
        return flags.contains(.isWWAN) && flags.contains(.reachable)
    }

    static func startMonitoring() {
        monitor.pathUpdateHandler = { path in
            guard path.status == .satisfied else {
                return
            }
            let cellular = path.usesInterfaceType(.cellular)
                && !path.usesInterfaceType(.wifi)
            DispatchQueue.main.async {
                let changed = hasPath && lastIsCellular != cellular
                hasPath = true
                lastIsCellular = cellular
                guard changed else {
                    return
                }
                NotificationCenter.default.post(name: .networkTypeDidChange, object: nil)
            }
        }
        monitor.start(queue: DispatchQueue(label: "NetworkType.monitor"))
    }
}
