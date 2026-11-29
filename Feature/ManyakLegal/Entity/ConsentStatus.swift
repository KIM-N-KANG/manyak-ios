import ManyakCommon

/// 회원 동의 조회와 기록 응답을 아직 동의가 필요한 항목으로 접은 값입니다. 비어 있으면 필수 동의를 마친 회원입니다.
///
/// 저장소가 세 항목의 버전과 동의 필요 여부를 모두 확인한 응답만 이 값으로 만듭니다.
struct ConsentStatus: Sendable, Equatable {
    /// `ConsentItem` 선언 순서입니다.
    let required: [RequiredConsent]

    var isSatisfied: Bool {
        required.isEmpty
    }
}
