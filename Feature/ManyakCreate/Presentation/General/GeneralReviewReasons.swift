import Foundation

/// 반려와 실패 사유를 폼에 붙인 결과입니다.
struct GeneralReviewReasons: Equatable, Sendable {
    /// 칸 하나에 붙인 사유입니다. 한 칸에 여럿이면 먼저 온 사유 하나만 둡니다.
    var fields: [GeneralFieldTarget: String] = [:]
    /// 사유를 받은 순서입니다. 같은 탭이면 먼저 받은 칸으로 옮깁니다.
    private var order: [GeneralFieldTarget] = []
    /// 칸에 붙이지 못한 사유입니다. 탭을 알면 탭 이름과 함께 보입니다.
    var notes: [Note] = []

    struct Note: Equatable, Sendable {
        let tab: GeneralTab?
        let text: String
    }

    /// 서버 경로를 칸으로 바꿉니다. 경로의 배열 순번은 받은 입력의 순서이고 폼도 같은 순서로 풀었습니다.
    init(_ review: GeneralReview, restored: GeneralRestoredForm) {
        func add(_ path: String, _ text: String) {
            switch Self.place(path, restored: restored) {
            case .field(let target):
                if fields[target] == nil {
                    fields[target] = text
                    order.append(target)
                }
            case .tab(let tab):
                notes.append(Note(tab: tab, text: text))
            case nil:
                notes.append(Note(tab: nil, text: text))
            }
        }
        for issue in review.issues {
            add(issue.path, issue.reason.isNotBlank ? issue.reason : CreateText.text("general_editor_unknown_issue"))
        }
        for error in review.imageErrors {
            let key =
                switch error.errorCode {
                case "IMAGE_INVALID": "general_editor_image_invalid"
                case "IMAGE_UNREADABLE": "general_editor_image_unreadable"
                default: "general_editor_image_error"
                }
            add(error.path, CreateText.text(key: key))
        }
    }

    init() {}

    var isEmpty: Bool { fields.isEmpty && notes.isEmpty }

    /// 사유가 있는 탭입니다. 칸에 붙인 사유와 탭만 아는 사유를 합칩니다.
    var tabs: Set<GeneralTab> { Set(fields.keys.map(\.tab) + notes.compactMap(\.tab)) }

    /// 첫 사유입니다. 탭 순서로 고르고 같은 탭이면 먼저 받은 사유입니다.
    var first: GeneralFieldTarget? { order.filter { fields[$0] != nil }.min { $0.tab < $1.tab } }

    /// 바꾼 칸과 지운 항목의 사유를 내립니다. 사유를 받은 때의 입력과 지금 입력을 칸마다 비교합니다.
    func keeping(unchangedFrom original: GeneralStoryForm, in form: GeneralStoryForm) -> Self {
        var kept = self
        kept.fields = fields.filter { target, _ in
            form.exists(target) && form.reviewValue(at: target) == original.reviewValue(at: target)
        }
        return kept
    }

    enum Place: Equatable {
        case field(GeneralFieldTarget)
        case tab(GeneralTab)
    }

    // 서버 경로 종류마다 한 줄 분기라 나누면 오히려 따라가기 어렵습니다.
    // swiftlint:disable:next cyclomatic_complexity
    static func place(_ path: String, restored: GeneralRestoredForm) -> Place? {
        let segments = Segment.parse(path)
        let form = restored.form
        guard case .key(let root) = segments.first else { return nil }
        let rest = Array(segments.dropFirst())
        switch root {
        case "title": return .field(GeneralFieldTarget(.title))
        case "oneLineIntro": return .field(GeneralFieldTarget(.intro))
        case "thumbnailUrl", "thumbnailObjectKey": return .field(GeneralFieldTarget(.cover))
        case "protagonistName": return .field(GeneralFieldTarget(.protagonistName))
        case "description": return .field(GeneralFieldTarget(.description))
        case "genres": return .field(GeneralFieldTarget(.genres))
        case "storySettings":
            switch rest.first {
            case .key("worldSetting"): return .field(GeneralFieldTarget(.world))
            case .key("ruleSetting"): return .field(GeneralFieldTarget(.progression))
            case .key("userRoleSetting"): return .tab(.protagonist)
            case .key("characterSetting"): return .tab(.supporting)
            default: return nil
            }
        case "characters":
            guard case .index(let index) = rest.first, let id = restored.characterLinks[safe: index] ?? nil else {
                return .tab(.supporting)
            }
            switch Array(rest.dropFirst()) {
            case [.key("name")]: return .field(.character(.characterName, id))
            case [.key("description")]: return .field(.character(.characterDescription, id))
            case let tail where tail.first == .key("images"):
                if tail.last == .key("imageName") { return .field(.character(.characterName, id)) }
                return .field(.character(.characterImage, id))
            default: return .tab(.supporting)
            }
        case "startSettings":
            guard case .index(let index) = rest.first, let start = form.startSettings[safe: index] else {
                return .tab(.start)
            }
            let tail = Array(rest.dropFirst())
            switch tail.first {
            case .key("name"): return .field(.start(.startName, start.id))
            case .key("prologue"): return .field(.start(.prologue, start.id))
            case .key("startSituation"): return .field(.start(.situation, start.id))
            case .key("suggestedInputs"):
                guard case .index(let input) = tail[safe: 1], input < GeneralStoryForm.suggestedInputCount else {
                    return .field(.start(.suggestedInput(0), start.id))
                }
                return .field(.start(.suggestedInput(input), start.id))
            case .key("endings"):
                guard case .index(let endingIndex) = tail[safe: 1], let ending = start.endings[safe: endingIndex]
                else { return .tab(.start) }
                let field: GeneralField? =
                    switch tail.last {
                    case .key("name"): .endingName
                    case .key("minTurns"): .minTurns
                    case .key("achievementCondition"): .condition
                    case .key("epilogue"): .epilogue
                    default: nil
                    }
                return field.map { .field(.ending($0, ending.id, startId: start.id)) } ?? .tab(.start)
            default:
                return .tab(.start)
            }
        case "mainEvents":
            guard case .index(let index) = rest.first, let event = form.mainEvents[safe: index] else {
                return .tab(.events)
            }
            switch rest[safe: 1] {
            case .key("name"): return .field(.event(.eventName, event.id))
            case .key("description"): return .field(.event(.eventDescription, event.id))
            case .key("keySentence"): return .field(.event(.keySentence, event.id))
            default: return .tab(.events)
            }
        default:
            return nil
        }
    }

    private enum Segment: Equatable {
        case key(String)
        case index(Int)

        /// `startSettings[0].endings[1].name`처럼 점과 대괄호로 나눈 경로입니다.
        static func parse(_ path: String) -> [Segment] {
            path.matches(of: /([^.\[\]]+)|\[(\d+)\]/).compactMap { match in
                if let key = match.1 { return .key(String(key)) }
                return match.2.flatMap { Int($0) }.map(Segment.index)
            }
        }
    }
}

extension GeneralStoryForm {
    /// 사유를 내릴지 정할 때 비교하는 칸의 값입니다.
    fileprivate func reviewValue(at target: GeneralFieldTarget) -> String {
        let id = target.itemId ?? ""
        switch target.field {
        case .protagonistGender: return protagonist.gender?.rawValue ?? ""
        case .characterGender: return supporting(id)?.gender?.rawValue ?? ""
        case .genres: return genres.joined(separator: "\n")
        case .cover: return Self.imageValue(cover)
        case .characterImage: return Self.imageValue(supporting(id)?.image)
        default: return text(at: target)
        }
    }

    private static func imageValue(_ image: GeneralStoryImage?) -> String {
        image.map { "\($0.objectKey) \($0.displayURL?.absoluteString ?? "")" } ?? ""
    }

    /// 칸이 속한 항목이 아직 있는지입니다.
    fileprivate func exists(_ target: GeneralFieldTarget) -> Bool {
        guard let id = target.itemId else { return true }
        switch target.field.tab {
        case .supporting: return supporting(id) != nil
        case .start:
            guard let start = start(target.startId ?? id) else { return false }
            return target.startId == id || start.endings.contains { $0.id == id }
        case .events: return mainEvents.contains { $0.id == id }
        default: return true
        }
    }
}
