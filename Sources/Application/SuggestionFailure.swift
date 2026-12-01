import Foundation

public enum Recovery: Equatable {
    case settings
    case retry(after: Date?)
    case close
}

public enum SuggestionFailure: Error, Equatable {
    case configuration, authentication, unavailableModel, network, timeout, service, incomplete, invalidReply
    case rateLimited(until: Date?)
    case rejected, exampleUnavailable, offline, dns, tls, keychain

    public var recovery: Recovery {
        switch self {
        case .configuration, .authentication, .unavailableModel, .tls, .keychain: return .settings
        case .rateLimited(let date): return .retry(after: date)
        case .network, .offline, .dns, .timeout, .service, .invalidReply: return .retry(after: nil)
        case .incomplete, .rejected, .exampleUnavailable: return .close
        }
    }

    public var message: String {
        switch self {
        case .configuration: return "Check your AI connection settings."
        case .authentication: return "Check your API key and access permissions."
        case .unavailableModel: return "Check the model ID and server address."
        case .offline: return "\u{C778}\u{D130}\u{B137} \u{C5F0}\u{ACB0}\u{C744} \u{D655}\u{C778}\u{D55C} \u{B4A4} Retry\u{D558}\u{C138}\u{C694}."
        case .dns: return "Server not found. Check the address and network connection."
        case .tls: return "Could not verify the secure connection. Check the server address and certificate."
        case .keychain: return "Keychain is unavailable. Check access and try again."
        case .network: return "Check your network connection and try again."
        case .timeout: return "The request timed out."
        case .service: return "The AI service is temporarily unavailable."
        case .rateLimited: return "Rate limit reached. Try again later."
        case .incomplete: return "The suggestion was cut short. Select less text and try again."
        case .invalidReply: return "Could not read a complete suggestion."
        case .rejected: return "Request rejected. Check the selected text and connection settings."
        case .exampleUnavailable: return "Select an example sentence or configure an AI connection in Settings."
        }
    }
}

public extension SuggestionFailure {
    var diagnosticCode: DiagnosticCode {
        switch self {
        case .configuration: return .configuration
        case .authentication: return .authentication
        case .unavailableModel: return .model
        case .network: return .network
        case .offline: return .offline
        case .dns: return .dns
        case .tls: return .tls
        case .keychain: return .keychain
        case .timeout: return .timeout
        case .rateLimited: return .limited
        case .service: return .service
        case .incomplete: return .incomplete
        case .invalidReply: return .invalid
        case .rejected: return .rejected
        case .exampleUnavailable: return .example
        }
    }
}
