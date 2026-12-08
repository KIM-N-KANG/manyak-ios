import Foundation

/// 일반 제작 폼의 일곱 탭입니다. 순서가 첫 오류 탭을 고르는 순서입니다.
public enum GeneralTab: Int, CaseIterable, Comparable, Sendable {
    case profile, settings, protagonist, supporting, start, events, publish

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    /// 주요 사건 탭만 필수 항목이 없습니다.
    var hasRequiredField: Bool { self != .events }
}

/// 폼의 칸 종류입니다.
public enum GeneralField: Hashable, Sendable {
    case title, intro, world, progression
    case protagonistName, protagonistGender, protagonistFeature
    case supportingCount
    case characterName, characterGender, characterDescription, characterFeature
    case startName, prologue, situation
    case suggestedInput(Int)
    case endingName, minTurns, condition, epilogue
    case eventName, eventDescription, keySentence
    case genres, description
    /// 이미지 자리입니다. 검수 사유만 붙습니다.
    case cover, characterImage

    var tab: GeneralTab {
        switch self {
        case .title, .intro, .cover: .profile
        case .world, .progression: .settings
        case .protagonistName, .protagonistGender, .protagonistFeature: .protagonist
        case .supportingCount, .characterName, .characterGender, .characterDescription, .characterFeature,
            .characterImage:
            .supporting
        case .startName, .prologue, .situation, .suggestedInput, .endingName, .minTurns, .condition, .epilogue: .start
        case .eventName, .eventDescription, .keySentence: .events
        case .genres, .description: .publish
        }
    }

    /// 글자 상한입니다. 최소 턴 수는 두 자리 숫자입니다.
    var limit: Int? {
        switch self {
        case .title, .startName, .endingName, .eventName: 100
        case .intro: 255
        case .world: 5000
        case .progression, .protagonistFeature, .characterFeature, .prologue, .situation, .eventDescription,
            .description:
            1000
        case .protagonistName, .characterName: 30
        case .characterDescription: 150
        case .suggestedInput, .keySentence: 200
        case .condition, .epilogue: 500
        case .minTurns: 2
        case .protagonistGender, .characterGender, .supportingCount, .genres, .cover, .characterImage: nil
        }
    }

    /// 줄바꿈을 받지 않는 칸입니다. 줄바꿈과 탭은 공백으로 바꿉니다.
    var isSingleLine: Bool {
        switch self {
        case .title, .protagonistName, .characterName, .startName, .endingName, .minTurns, .eventName: true
        default: false
        }
    }

    /// 입력을 상태가 받는 값으로 바꿉니다. 상한으로 자르고 한 줄 칸은 줄바꿈을 공백으로, 최소 턴 수는 0~50 숫자로 맞춥니다.
    func accept(_ text: String) -> String {
        if self == .minTurns {
            let digits = String(text.filter(\.isASCIIDigit).prefix(2))
            guard let value = Int(digits) else { return "" }
            return value > GeneralStoryValidation.maxTurns ? String(GeneralStoryValidation.maxTurns) : digits
        }
        var value = text
        if isSingleLine {
            value = String(value.map { $0 == "\n" || $0 == "\r" || $0 == "\t" || $0 == "\r\n" ? " " : $0 })
        }
        guard let limit else { return value }
        return String(value.prefix(limit))
    }
}

/// 폼의 칸 하나를 가리킵니다. 편집, 오류, 초점과 스크롤이 같은 값을 씁니다.
public struct GeneralFieldTarget: Hashable, Sendable {
    public let field: GeneralField
    /// 주변 인물, 시작 상황, 엔딩, 사건의 ID입니다.
    public let itemId: String?
    /// 엔딩이 속한 시작 상황의 ID입니다. 시작 상황의 칸이면 그 시작 상황의 ID입니다.
    public let startId: String?

    public init(_ field: GeneralField, itemId: String? = nil, startId: String? = nil) {
        self.field = field
        self.itemId = itemId
        self.startId = startId
    }

    static func character(_ field: GeneralField, _ id: String) -> Self { Self(field, itemId: id) }
    static func start(_ field: GeneralField, _ startId: String) -> Self {
        Self(field, itemId: startId, startId: startId)
    }
    static func ending(_ field: GeneralField, _ id: String, startId: String) -> Self {
        Self(field, itemId: id, startId: startId)
    }
    static func event(_ field: GeneralField, _ id: String) -> Self { Self(field, itemId: id) }

    var tab: GeneralTab { field.tab }
}

/// 이미지를 두는 자리입니다.
public enum GeneralImageSlot: Hashable, Sendable {
    case cover
    case character(String)

    var kind: GeneralImageKind {
        switch self {
        case .cover: .cover
        case .character: .character
        }
    }
}

/// 이미지 종류입니다. presign 요청의 `kind`와 자르는 비율을 정합니다.
public enum GeneralImageKind: String, Sendable {
    case cover = "COVER"
    case character = "CHARACTER"

    /// 가로 나누기 세로입니다. 표지는 3:4, 인물은 4:3입니다.
    var ratio: Double {
        switch self {
        case .cover: 3.0 / 4.0
        case .character: 4.0 / 3.0
        }
    }
}

/// 지울 수 있는 반복 항목입니다.
public enum GeneralItemRef: Hashable, Sendable {
    case supporting(String)
    case start(String)
    case ending(String, startId: String)
    case event(String)
}

extension GeneralStoryForm {
    // 칸의 글입니다. 글이 아닌 칸이나 없는 항목은 빈 문자열입니다. 칸 종류마다 한 줄 분기라 나누면 오히려 따라가기 어렵습니다.
    // swiftlint:disable:next cyclomatic_complexity
    func text(at target: GeneralFieldTarget) -> String {
        let id = target.itemId ?? ""
        switch target.field {
        case .title: return title
        case .intro: return oneLineIntro
        case .world: return world
        case .progression: return progression
        case .protagonistName: return protagonist.name
        case .protagonistFeature: return protagonist.feature
        case .characterName: return supporting(id)?.name ?? ""
        case .characterDescription: return supporting(id)?.description ?? ""
        case .characterFeature: return supporting(id)?.feature ?? ""
        case .startName: return start(id)?.name ?? ""
        case .prologue: return start(id)?.prologue ?? ""
        case .situation: return start(id)?.situation ?? ""
        case .suggestedInput(let index): return start(id)?.suggestedInputs[safe: index] ?? ""
        case .endingName, .minTurns, .condition, .epilogue:
            guard let ending = start(target.startId ?? "")?.endings.first(where: { $0.id == id }) else { return "" }
            switch target.field {
            case .endingName: return ending.name
            case .minTurns: return ending.minTurns
            case .condition: return ending.condition
            default: return ending.epilogue
            }
        case .eventName: return mainEvents.first { $0.id == id }?.name ?? ""
        case .eventDescription: return mainEvents.first { $0.id == id }?.description ?? ""
        case .keySentence: return mainEvents.first { $0.id == id }?.keySentence ?? ""
        case .description: return description
        case .protagonistGender, .characterGender, .supportingCount, .genres, .cover, .characterImage: return ""
        }
    }

    // 칸의 글을 바꿉니다. 값은 `GeneralField.accept`로 맞춘 뒤 넣습니다. 칸 종류마다 한 줄 분기라 나누면 오히려 따라가기 어렵습니다.
    // swiftlint:disable:next cyclomatic_complexity
    mutating func setText(_ raw: String, at target: GeneralFieldTarget) {
        let value = target.field.accept(raw)
        let id = target.itemId ?? ""
        switch target.field {
        case .title: title = value
        case .intro: oneLineIntro = value
        case .world: world = value
        case .progression: progression = value
        case .protagonistName: protagonist.name = value
        case .protagonistFeature: protagonist.feature = value
        case .characterName: updateSupporting(id) { $0.name = value }
        case .characterDescription: updateSupporting(id) { $0.description = value }
        case .characterFeature: updateSupporting(id) { $0.feature = value }
        case .startName: updateStart(id) { $0.name = value }
        case .prologue: updateStart(id) { $0.prologue = value }
        case .situation: updateStart(id) { $0.situation = value }
        case .suggestedInput(let index):
            updateStart(id) { if $0.suggestedInputs.indices.contains(index) { $0.suggestedInputs[index] = value } }
        case .endingName, .minTurns, .condition, .epilogue:
            updateStart(target.startId ?? "") { start in
                guard let index = start.endings.firstIndex(where: { $0.id == id }) else { return }
                switch target.field {
                case .endingName: start.endings[index].name = value
                case .minTurns: start.endings[index].minTurns = value
                case .condition: start.endings[index].condition = value
                default: start.endings[index].epilogue = value
                }
            }
        case .eventName: updateEvent(id) { $0.name = value }
        case .eventDescription: updateEvent(id) { $0.description = value }
        case .keySentence: updateEvent(id) { $0.keySentence = value }
        case .description: description = value
        case .protagonistGender, .characterGender, .supportingCount, .genres, .cover, .characterImage: break
        }
    }

    mutating func updateSupporting(_ id: String, _ change: (inout GeneralCharacter) -> Void) {
        guard let index = supporting.firstIndex(where: { $0.id == id }) else { return }
        change(&supporting[index])
    }

    mutating func updateStart(_ id: String, _ change: (inout GeneralStartSetting) -> Void) {
        guard let index = startSettings.firstIndex(where: { $0.id == id }) else { return }
        change(&startSettings[index])
    }

    mutating func updateEvent(_ id: String, _ change: (inout GeneralMainEvent) -> Void) {
        guard let index = mainEvents.firstIndex(where: { $0.id == id }) else { return }
        change(&mainEvents[index])
    }

    func image(at slot: GeneralImageSlot) -> GeneralStoryImage? {
        switch slot {
        case .cover: cover
        case .character(let id): supporting(id)?.image
        }
    }

    /// 자리가 아직 있는지입니다. 지운 인물의 늦은 업로드 결과는 버립니다.
    func hasSlot(_ slot: GeneralImageSlot) -> Bool {
        switch slot {
        case .cover: true
        case .character(let id): supporting(id) != nil
        }
    }

    mutating func setImage(_ image: GeneralStoryImage?, at slot: GeneralImageSlot) {
        switch slot {
        case .cover: cover = image
        case .character(let id): updateSupporting(id) { $0.image = image }
        }
    }

    /// 항목에 입력이 있는지입니다. 있으면 지우기 전에 확인합니다.
    func hasInput(_ item: GeneralItemRef) -> Bool {
        switch item {
        case .supporting(let id): supporting(id)?.hasInput ?? false
        case .start(let id): start(id)?.hasInput ?? false
        case .ending(let id, let startId): start(startId)?.endings.first { $0.id == id }?.hasInput ?? false
        case .event(let id): mainEvents.first { $0.id == id }?.hasInput ?? false
        }
    }

    /// 항목을 지웁니다. 주변 인물과 시작 상황은 하나 남기고, 첫 시작 상황은 지우지 않습니다.
    mutating func remove(_ item: GeneralItemRef) {
        switch item {
        case .supporting(let id):
            guard supporting.count > 1 else { return }
            supporting.removeAll { $0.id == id }
        case .start(let id):
            guard startSettings.first?.id != id else { return }
            startSettings.removeAll { $0.id == id }
        case .ending(let id, let startId):
            updateStart(startId) { $0.endings.removeAll { $0.id == id } }
        case .event(let id):
            mainEvents.removeAll { $0.id == id }
        }
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

extension Character {
    fileprivate var isASCIIDigit: Bool { isASCII && isNumber }
}
