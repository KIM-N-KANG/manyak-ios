import ManyakAuth
import ManyakCommon
import ManyakNetwork
import Synchronization

/// 회원 동의의 조회, 기록과 완료 여부입니다. 앱 조립 객체가 하나만 만들어 동의 Store에 넘기고 정리 배열에 등록합니다.
///
/// 요청은 시작할 때의 세션 세대로 결과를 반영하므로 그 사이 로그아웃하거나 다른 회원이 로그인했으면 늦은 응답을 버립니다.
public final class MemberConsentRepository: MemberConsent, UserScopedStore, ConsentRecords {
    private typealias Observer = AsyncStream<Bool>.Continuation

    private struct Box {
        var isSatisfied = false
        var observers: [UInt64: Observer] = [:]
        var lastID: UInt64 = 0
    }

    private let client: AuthorizedHTTPClient
    private let gate: SessionGate
    private let box = Mutex(Box())

    public init(client: AuthorizedHTTPClient, gate: SessionGate) {
        self.client = client
        self.gate = gate
    }

    deinit {
        for observer in box.withLock({ Array($0.observers.values) }) {
            observer.finish()
        }
    }

    public let storeName = "member_consent"

    public func clearUserData() async -> Bool {
        setSatisfied(false)
        return true
    }

    public func satisfactions() -> AsyncStream<Bool> {
        let (stream, continuation) = AsyncStream.makeStream(of: Bool.self, bufferingPolicy: .bufferingNewest(1))
        let id = box.withLock { box in
            box.lastID &+= 1
            box.observers[box.lastID] = continuation
            // 등록과 첫 값을 같은 잠금 안에서 넣어야 사이에 바뀐 값을 놓치지 않습니다.
            continuation.yield(box.isSatisfied)
            return box.lastID
        }
        continuation.onTermination = { [weak self] _ in
            self?.box.withLock { _ = $0.observers.removeValue(forKey: id) }
        }
        return stream
    }

    func fetch() async throws(CancellationError) -> DomainResult<ConsentStatus> {
        try await request(HTTPRequest(.get, "users/me/consents"))
    }

    func record(_ consents: [RequiredConsent]) async throws(CancellationError) -> DomainResult<ConsentStatus> {
        try await request(HTTPRequest(.post, "users/me/consents", body: ConsentRecordBody(consents)))
    }

    private func request(_ request: HTTPRequest) async throws(CancellationError) -> DomainResult<ConsentStatus> {
        guard let work = await gate.begin() else { return .failure(.unauthorized) }
        // 확인하는 동안 이전 결과로 회원 화면을 열지 않습니다.
        guard await gate.commit(work, { self.setSatisfied(false) }) != nil else { return .failure(.unauthorized) }
        let result = try await client.send(request, decoding: ConsentResponse.self).flatMap(\.status)
        let committed = await gate.commit(work) {
            self.setSatisfied((try? result.get())?.isSatisfied == true)
            return result
        }
        return committed ?? .failure(.unauthorized)
    }

    private func setSatisfied(_ isSatisfied: Bool) {
        box.withLock { box in
            guard box.isSatisfied != isSatisfied else { return }
            box.isSatisfied = isSatisfied
            // 잠금 안에서 보내야 두 변경이 관찰자에게 거꾸로 닿지 않습니다.
            for observer in box.observers.values {
                observer.yield(isSatisfied)
            }
        }
    }
}

/// 동의한 항목의 버전입니다. 빠진 항목은 보내지 않고 서버는 미제출로 봅니다. 광고 동의 답은 싣지 않습니다.
private struct ConsentRecordBody: Encodable, Sendable {
    let terms: String?
    let privacy: String?
    let age14: String?

    init(_ consents: [RequiredConsent]) {
        func version(of item: ConsentItem) -> String? {
            consents.first { $0.item == item }?.version
        }
        terms = version(of: .terms)
        privacy = version(of: .privacy)
        age14 = version(of: .age14)
    }
}

private struct ConsentResponse: Decodable, Sendable {
    struct Item: Decodable, Sendable {
        let requiredVersion: String?
        let needsConsent: Bool?
    }

    let age14: Item?
    let terms: Item?
    let privacy: Item?

    /// 한 항목이라도 빠졌거나 버전이 비었으면 `serialization`입니다. 해석하지 못한 항목을 동의 완료로 보지 않습니다.
    var status: DomainResult<ConsentStatus> {
        var required: [RequiredConsent] = []
        for consent in ConsentItem.allCases {
            guard let item = item(of: consent), let needsConsent = item.needsConsent,
                let version = item.requiredVersion, !version.isEmpty
            else { return .failure(.serialization) }
            if needsConsent {
                required.append(RequiredConsent(item: consent, version: version))
            }
        }
        return .success(ConsentStatus(required: required))
    }

    private func item(of consent: ConsentItem) -> Item? {
        switch consent {
        case .age14: age14
        case .terms: terms
        case .privacy: privacy
        }
    }
}
