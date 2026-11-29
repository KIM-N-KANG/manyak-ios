import Foundation

/// SSE 이벤트 하나입니다. 이름과 이어 붙인 데이터만 둡니다.
struct ServerSentEvent: Equatable, Sendable {
    let name: String
    let data: String
}

/// 응답 바이트를 SSE 이벤트로 바꿉니다. 바이트를 하나씩 넣으면 끝난 이벤트를 돌려줍니다.
///
/// 줄은 LF, CRLF, CR 어느 것으로 끝나도 됩니다. 줄을 다 모은 뒤 UTF-8로 해석하므로 청크 경계에서 한글이 나뉘어도
/// 깨지지 않습니다. 빈 줄 없이 연결이 끝나면 덜 끝난 이벤트는 버립니다.
struct ServerSentEventParser: Sendable {
    /// 줄 하나의 최대 바이트입니다. 넘으면 그 줄을 버려 줄바꿈 없는 응답이 메모리를 끝없이 쓰지 않게 합니다.
    static let maxLineBytes = 1 << 20

    private var line: [UInt8] = []
    /// 줄이 상한을 넘어 이번 줄을 버리는 중입니다.
    private var discardingLine = false
    /// 첫 줄 앞의 UTF-8 BOM을 지웠는지입니다.
    private var isFirstLine = true
    /// 직전 바이트가 CR이었는지입니다. 다음 LF는 같은 줄 끝으로 보고 버립니다.
    private var afterCarriageReturn = false
    private var eventName = ""
    private var dataLines: [String] = []

    /// 바이트 하나를 넣습니다. 이 바이트로 이벤트가 끝나면 돌려줍니다.
    mutating func feed(_ byte: UInt8) -> ServerSentEvent? {
        switch byte {
        case 0x0A:
            if afterCarriageReturn {
                afterCarriageReturn = false
                return nil
            }
            return endLine()
        case 0x0D:
            afterCarriageReturn = true
            return endLine()
        default:
            afterCarriageReturn = false
            if line.count >= Self.maxLineBytes {
                discardingLine = true
                line.removeAll(keepingCapacity: true)
            }
            if !discardingLine { line.append(byte) }
            return nil
        }
    }

    private mutating func endLine() -> ServerSentEvent? {
        defer { line.removeAll(keepingCapacity: true) }
        if discardingLine {
            discardingLine = false
            return nil
        }
        if isFirstLine {
            isFirstLine = false
            if line.starts(with: [0xEF, 0xBB, 0xBF]) { line.removeFirst(3) }
        }
        // UTF-8로 해석되지 않는 줄은 그 줄만 버립니다. 빈 줄로 보면 덜 모인 이벤트를 넘기게 됩니다.
        guard let text = String(bytes: line, encoding: .utf8) else { return nil }
        if text.isEmpty { return dispatch() }
        if text.hasPrefix(":") { return nil }
        let field: Substring
        var value: Substring
        if let colon = text.firstIndex(of: ":") {
            field = text[..<colon]
            value = text[text.index(after: colon)...]
            // 콜론 뒤 공백은 하나만 지웁니다.
            if value.first == " " { value = value.dropFirst() }
        } else {
            field = Substring(text)
            value = ""
        }
        switch field {
        case "event": eventName = String(value)
        case "data": dataLines.append(String(value))
        default: break
        }
        return nil
    }

    private mutating func dispatch() -> ServerSentEvent? {
        defer {
            eventName = ""
            dataLines.removeAll()
        }
        guard !dataLines.isEmpty, !eventName.isEmpty else { return nil }
        return ServerSentEvent(name: eventName, data: dataLines.joined(separator: "\n"))
    }
}
