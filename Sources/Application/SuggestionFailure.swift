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
        case .configuration: return "AI 연결 설정을 확인하세요."
        case .authentication: return "API 키 또는 접근 권한을 확인하세요."
        case .unavailableModel: return "모델 ID와 연결 주소를 확인하세요."
        case .offline: return "인터넷 연결을 확인한 뒤 다시 시도하세요."
        case .dns: return "서버 주소를 찾을 수 없습니다. 주소와 네트워크 연결을 확인하세요."
        case .tls: return "보안 연결을 확인할 수 없습니다. 서버 주소와 인증서를 확인하세요."
        case .keychain: return "키체인에 접근할 수 없습니다. 키체인 접근 상태를 확인하세요."
        case .network: return "네트워크 연결을 확인한 뒤 다시 시도하세요."
        case .timeout: return "응답 시간이 초과됐습니다."
        case .service: return "AI 서비스가 일시적으로 응답하지 않습니다."
        case .rateLimited: return "호출 한도에 도달했습니다. 잠시 후 다시 시도하세요."
        case .incomplete: return "제안이 잘렸습니다. 범위를 줄여 다시 요청하세요."
        case .invalidReply: return "완성된 제안을 읽을 수 없습니다."
        case .rejected: return "요청을 처리할 수 없습니다. 입력 범위와 연결 설정을 확인하세요."
        case .exampleUnavailable: return "예제에 등록된 문장을 선택하거나 메뉴에서 AI 연결을 설정하세요."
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
