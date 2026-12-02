public enum LoginItemStatus {
    case enabled, disabled, needsApproval, unavailable

    public var registered: Bool { self == .enabled || self == .needsApproval }
}
