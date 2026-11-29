import Testing

@testable import ManyakMy

@Suite("페르소나 소개 글")
struct PersonaDescriptionTests {
    @Test("성별과 앞뒤 공백을 뺀 특징을 일반 제작의 주인공 글 형식으로 합친다")
    func composesProtagonistFormat() {
        let text = PersonaDescription.compose(gender: .female, feature: "  ## 성격\n겁이 많다\n ")
        #expect(text == "# 주인공\n## 성별\n여성\n## 성격\n겁이 많다")
    }

    @Test("합친 글을 다시 나누면 같은 성별과 특징이 나온다")
    func roundTrips() {
        let text = PersonaDescription.compose(gender: .male, feature: "## 말투\n존댓말")
        #expect(PersonaDescription.parse(text) == PersonaProfile(gender: .male, feature: "## 말투\n존댓말"))
    }

    @Test("성별 절이 없거나 모르는 값인 이전 소개는 성별 없이 전체를 특징으로 둔다")
    func keepsLegacyDescriptionWhole() {
        #expect(
            PersonaDescription.parse("# 주인공\n밝은 성격")
                == PersonaProfile(gender: nil, feature: "# 주인공\n밝은 성격")
        )
        #expect(
            PersonaDescription.parse("## 성별\n중성\n특징")
                == PersonaProfile(gender: nil, feature: "## 성별\n중성\n특징")
        )
        #expect(PersonaDescription.parse("  그냥 소개  ") == PersonaProfile(gender: nil, feature: "그냥 소개"))
    }

    @Test("주인공 머리줄 없이 성별 절로 시작해도 나눈다")
    func parsesWithoutProtagonistHeading() {
        #expect(PersonaDescription.parse("## 성별\n남성\n특징") == PersonaProfile(gender: .male, feature: "특징"))
    }

    @Test("요약은 빈 줄과 절 제목 줄을 빼고 나머지 줄을 한 줄로 잇는다")
    func summarizes() {
        #expect(PersonaDescription.summary(of: "## 성격\n겁이 많다\n\n## 말투\n  존댓말 ") == "겁이 많다 존댓말")
    }

    @Test("CRLF 줄바꿈도 나눈다")
    func parsesCRLF() {
        #expect(PersonaDescription.parse("# 주인공\r\n## 성별\r\n남성\r\n특징") == PersonaProfile(gender: .male, feature: "특징"))
        #expect(PersonaDescription.summary(of: "## 성격\r\n밝다") == "밝다")
    }
}
