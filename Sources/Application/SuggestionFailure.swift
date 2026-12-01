import Foundation

public enum Recovery: Equatable {
    case settings
    case retry(after: Date?)
    case close
}

public enum SuggestionFailure: Error, Equatable {
    case configuration, authentication, unavailableModel, network, timeout, service, incomplete, invalidReply
    case rateLimited(until: Date?)
    case rejected, exampleUnavailable

    public var recovery: Recovery {
        switch self {
        case .configuration, .authentication, .unavailableModel: return .settings
        case .rateLimited(let date): return .retry(after: date)
        case .network, .timeout, .service, .invalidReply: return .retry(after: nil)
        case .incomplete, .rejected, .exampleUnavailable: return .close
        }
    }

    public var message: String {
        switch self {
        case .configuration: return "AI 연결 설정을 확인하세요."
        case .authentication: return "API 키 또는 접근 권한을 확인하세요."
        case .unavailableModel: return "모델 ID와 연결 주소를 확인하세요."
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
