import Foundation

/// 페르소나 소개 글의 형식입니다. 페르소나를 고른 채팅에서는 이 글이 스토리의 주인공 설정을 통째로 대신하므로
/// 일반 제작의 주인공 글과 같은 형식이어야 합니다. 화면 문구와 관계없는 글 형식이라 성별 값도 여기서 정합니다.
enum PersonaDescription {
    private static let protagonistHeading = "# 주인공"
    private static let genderHeading = "## 성별"

    /// 성별과 앞뒤 공백을 뺀 특징을 서버 소개 글로 합칩니다.
    static func compose(gender: PersonaGender, feature: String) -> String {
        [protagonistHeading, genderHeading, gender.text, feature.trimmingCharacters(in: .whitespacesAndNewlines)]
            .joined(separator: "\n")
    }

    /// 소개 글을 성별과 특징으로 나눕니다. 형식이 다른 글은 성별 없이 통째로 특징에 둬 내용을 잃지 않습니다.
    static func parse(_ description: String) -> PersonaProfile {
        let lines = description.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .map(String.init)
        let body = lines.first?.trimmed == protagonistHeading ? Array(lines.dropFirst()) : lines
        var gender: PersonaGender?
        if body.first?.trimmed == genderHeading, body.count > 1 {
            gender = PersonaGender.allCases.first { $0.text == body[1].trimmed }
        }
        let feature = gender == nil ? lines : Array(body.dropFirst(2))
        return PersonaProfile(
            gender: gender,
            feature: feature.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    /// 목록 줄의 특징 요약입니다. 빈 줄과 `#`로 시작하는 절 제목 줄을 빼고 나머지 줄을 한 줄로 잇습니다.
    static func summary(of feature: String) -> String {
        feature.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .map(\.trimmed)
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
            .joined(separator: " ")
    }
}

/// 페르소나 폼의 성별입니다. 이전 형식의 소개는 성별이 없어 미선택입니다.
public enum PersonaGender: CaseIterable, Sendable {
    case male
    case female

    var text: String {
        switch self {
        case .male: "남성"
        case .female: "여성"
        }
    }
}

/// 소개 글을 나눈 폼 값입니다.
struct PersonaProfile: Equatable, Sendable {
    let gender: PersonaGender?
    let feature: String
}

extension StringProtocol {
    fileprivate var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
