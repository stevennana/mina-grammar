import Application
import Foundation
import ServiceManagement

public struct LoginItem {
    private let service = SMAppService.mainApp
    private let defaults: UserDefaults
    private let initialized = "loginItemDefaultApplied"

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public var status: LoginItemStatus {
        switch service.status {
        case .enabled: return .enabled
        case .notRegistered, .notFound: return .disabled
        case .requiresApproval: return .needsApproval
        default: return .unavailable
        }
    }

    public func applyFirstLaunchDefault() throws {
        guard !defaults.bool(forKey: initialized) else { return }
        try setEnabled(true)
    }

    public func setEnabled(_ enabled: Bool) throws {
        if enabled && !status.registered {
            do { try service.register() } catch {
                guard status.registered else { throw error }
            }
        } else if !enabled && status.registered {
            try service.unregister()
        }
        defaults.set(true, forKey: initialized)
    }

    public func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }
}
