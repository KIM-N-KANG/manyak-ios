import Foundation

/// 이미지 마커가 섞인 본문을 그리는 단위입니다. 채팅의 AI 출력과 프롤로그, 스토리 상세의 상황 설명이 같은 규칙을 씁니다.
public enum ManyakPassageSegment: Equatable, Sendable {
    case text(String)
    case characterImage(name: String, url: String)
    case sceneImage(url: String)
}

/// 저장된 본문의 이미지 마커를 조각 목록으로 바꿉니다.
///
/// 인물 이미지 마커로 인정하려면 세 조건을 모두 만족해야 합니다. 그 줄 전체가 허용 주소의 `[[https://...]]`이고,
/// 마커 줄 바로 뒤가 빈 줄이며, 빈 줄 다음 줄이 `이름:` 라벨로 시작해야 합니다. 장면 이미지는 오리지널 스토리의
/// 프롤로그와 시작 상황 사이에 들어가는 그림이라 뒤에 대사가 없어 첫 조건만 보고, 뒤따르는 빈 줄은 이미지 간격으로 대신합니다.
/// 하나라도 어긋나면 그 줄을 평문으로 그대로 남깁니다. 조용히 지우면 서버가 보낸 본문이 사라진 것을 아무도 모릅니다.
public enum ManyakPassage {
    public static func segments(_ content: String) -> [ManyakPassageSegment] {
        let characters = Array(content.replacingOccurrences(of: "\r\n", with: "\n"))
        let markers = findMarkers(characters)
        guard !markers.isEmpty else { return content.isEmpty ? [] : [.text(content)] }

        var segments: [ManyakPassageSegment] = []
        var cursor = 0
        for marker in markers {
            // 마커 앞 줄바꿈은 이미지 블록의 경계입니다. 남기면 이미지 위 간격이 두 번 들어갑니다.
            var end = marker.start
            while end > cursor, characters[end - 1] == "\n" { end -= 1 }
            if end > cursor { segments.append(.text(String(characters[cursor..<end]))) }
            segments.append(marker.segment)
            cursor = marker.end
        }
        if cursor < characters.count { segments.append(.text(String(characters[cursor...]))) }
        return segments
    }

    private struct Marker {
        let start: Int
        let end: Int
        let segment: ManyakPassageSegment
    }

    private static func findMarkers(_ characters: [Character]) -> [Marker] {
        var markers: [Marker] = []
        var lineStart = 0
        while lineStart <= characters.count {
            let lineEnd = characters[lineStart...].firstIndex(of: "\n") ?? characters.count
            let line = String(characters[lineStart..<lineEnd])
            if let url = markerURL(line),
                let marker = marker(characters, lineStart: lineStart, lineEnd: lineEnd, url: url)
            {
                markers.append(marker)
            }
            guard lineEnd < characters.count else { break }
            lineStart = lineEnd + 1
        }
        return markers
    }

    /// 줄 전체가 `[[https://...]]`이고 허용한 이미지 주소일 때만 주소를 돌려줍니다.
    private static func markerURL(_ line: String) -> String? {
        guard line.hasPrefix("[[https://"), line.hasSuffix("]]"), line.count > 4 else { return nil }
        let url = String(line.dropFirst(2).dropLast(2))
        return ManyakImageURL.characterImage(url) == nil ? nil : url
    }

    private static func marker(_ characters: [Character], lineStart: Int, lineEnd: Int, url: String) -> Marker? {
        let blankLine = startsWith(characters, "\n\n", at: lineEnd)
        if ManyakImageURL.isSceneImage(url) {
            let trailing = blankLine ? 2 : (startsWith(characters, "\n", at: lineEnd) ? 1 : 0)
            return Marker(start: lineStart, end: lineEnd + trailing, segment: .sceneImage(url: url))
        }
        guard blankLine else { return nil }
        let speakerStart = lineEnd + 2
        guard let name = speakerName(characters, from: speakerStart) else { return nil }
        return Marker(start: lineStart, end: speakerStart, segment: .characterImage(name: name, url: url))
    }

    private static func startsWith(_ characters: [Character], _ prefix: String, at index: Int) -> Bool {
        let prefix = Array(prefix)
        guard index + prefix.count <= characters.count else { return false }
        return Array(characters[index..<index + prefix.count]) == prefix
    }

    /// 마커 뒤 대사 줄의 `이름:` 라벨에서 인물 이름을 뽑습니다. 콜론 뒤가 공백, 탭이거나 줄 끝이어야 라벨입니다.
    static func speakerName(_ characters: [Character], from start: Int) -> String? {
        guard start <= characters.count else { return nil }
        let end = characters[start...].firstIndex(of: "\n") ?? characters.count
        let line = Array(characters[start..<end].drop { $0 == " " || $0 == "\t" })
        for (index, character) in line.enumerated() where character == ":" && index > 0 {
            let next = index + 1 < line.count ? line[index + 1] : nil
            guard next == nil || next == " " || next == "\t" else { continue }
            let name = String(line[..<index]).trimmingCharacters(in: .whitespaces)
            return name.isEmpty ? nil : name
        }
        return nil
    }
}
