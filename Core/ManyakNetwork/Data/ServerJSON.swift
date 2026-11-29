import Foundation

/// 서버 JSON의 직렬화 규칙입니다. 필드 이름은 camelCase 그대로이고 알 수 없는 필드는 무시합니다.
/// SSE 이벤트 본문처럼 요청 계층 밖에서 서버 JSON을 해석할 때도 같은 디코더를 씁니다.
public enum ServerJSON {
    public static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = date(from: text) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "ISO 8601 시각이 아닙니다.")
            }
            return date
        }
        return decoder
    }

    public static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.formatted(withFraction))
        }
        return encoder
    }

    /// ISO 8601 시각을 해석합니다. 서버는 UTC로 보내며 소수 초는 있을 수도 없을 수도 있습니다.
    public static func date(from text: String) -> Date? {
        (try? withFraction.parse(text)) ?? (try? withoutFraction.parse(text))
    }

    private static let withFraction = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let withoutFraction = Date.ISO8601FormatStyle()
}
