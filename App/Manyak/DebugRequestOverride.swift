#if DEBUG
    import Foundation

    /// 실제 서버와 로그인을 그대로 두고 고른 경로의 조회만 실패나 빈 목록으로 바꾸는 Debug 전용 가로채기입니다.
    ///
    /// 실행 인자 `-debugFailRequests <경로 조각,...>`에 맞는 요청은 연결 없음으로 실패하고,
    /// `-debugEmptyRequests <경로 조각,...>`에 맞는 요청은 빈 목록으로 답합니다. 배열로 답하는 조회는 `users/me/stories=[]`처럼
    /// 조각 뒤에 `=[]`를 붙입니다. 나머지 요청은 실제 서버로 갑니다.
    /// 토큰을 바꾸지 않으므로 실제 로그인이 남은 기기에서도 실패와 빈 화면을 캡처할 수 있습니다. 출시 빌드에는 없습니다.
    ///
    /// URLProtocol은 Sendable이 아니지만 URLSession이 한 요청의 객체를 차례로만 부르고,
    /// 이 클래스는 바꾸는 상태 없이 한 번 답하기만 합니다.
    final class DebugRequestOverride: URLProtocol, @unchecked Sendable {
        private enum Kind {
            case fail
            case empty(body: String)
        }

        /// 목록 응답들이 쓰는 키를 모두 비워 둡니다. 디코더는 모르는 키를 건너뜁니다.
        private static let emptyBody = #"{"items":[],"sections":[],"nextCursor":null,"hasNext":false}"#

        private static let failing = fragments(forKey: "debugFailRequests")
        private static let emptying = fragments(forKey: "debugEmptyRequests")

        static var isLaunched: Bool {
            !failing.isEmpty || !emptying.isEmpty
        }

        static func install(in configuration: URLSessionConfiguration) {
            configuration.protocolClasses = [DebugRequestOverride.self] + (configuration.protocolClasses ?? [])
        }

        private static func fragments(forKey key: String) -> [String] {
            (UserDefaults.standard.string(forKey: key) ?? "")
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
        }

        private static func kind(of request: URLRequest) -> Kind? {
            guard request.httpMethod ?? "GET" == "GET", let path = request.url?.path() else { return nil }
            if failing.contains(where: { path.contains($0) }) { return .fail }
            guard let entry = emptying.first(where: { path.contains($0.split(separator: "=")[0]) }) else { return nil }
            return .empty(body: entry.hasSuffix("=[]") ? "[]" : emptyBody)
        }

        override static func canInit(with request: URLRequest) -> Bool {
            kind(of: request) != nil
        }

        override static func canonicalRequest(for request: URLRequest) -> URLRequest {
            request
        }

        override func startLoading() {
            let request = request
            // 실제 응답처럼 잠깐 뒤에 답해야 골격이 한 번 그려진 뒤 상태가 바뀝니다.
            DispatchQueue.global().asyncAfter(deadline: .now() + .milliseconds(400)) { [weak self] in
                self?.reply(to: request)
            }
        }

        private func reply(to request: URLRequest) {
            guard let url = request.url, let kind = Self.kind(of: request) else { return }
            switch kind {
            case .fail:
                client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            case .empty(let body):
                guard
                    let response = HTTPURLResponse(
                        url: url,
                        statusCode: 200,
                        httpVersion: "HTTP/1.1",
                        headerFields: ["Content-Type": "application/json"]
                    )
                else { return }
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data(body.utf8))
                client?.urlProtocolDidFinishLoading(self)
            }
        }

        override func stopLoading() {}
    }
#endif
