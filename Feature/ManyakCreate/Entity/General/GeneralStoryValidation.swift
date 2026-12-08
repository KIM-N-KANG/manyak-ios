import Foundation

/// 칸 하나의 오류 이유입니다. 칸마다 하나만 둡니다.
public enum GeneralErrorReason: Equatable, Sendable {
    case required
    case duplicate
    /// 앞뒤 공백을 뺀 글이 두 자보다 짧습니다. 선택 칸도 썼으면 적용합니다.
    case tooShort
    case tooLong(Int)
    /// 최소 턴 수가 0~50 숫자가 아닙니다.
    case invalidNumber
    case genderRequired
    case genreRequired
    /// 제공 장르가 아닙니다.
    case invalidGenre
    case invalidCount
    /// 이름 토큰을 썼는데 주인공 이름이 없습니다.
    case nameTokenNeedsName
    /// 검수가 이 칸에 붙인 사유입니다. 서버 문구를 그대로 보입니다.
    case review(String)

    /// 첫 등록 시도 전에도 칸을 벗어나면 보이는 이유입니다.
    var showsBeforeSubmit: Bool { self == .tooShort || self == .duplicate }
}

public struct GeneralFieldError: Equatable, Sendable {
    public let target: GeneralFieldTarget
    public let reason: GeneralErrorReason
}

/// 등록 전 전체 입력 검증입니다. 오류는 탭 순서와 탭 안의 칸 순서로 쌓입니다.
enum GeneralStoryValidation {
    static let nameToken = "{username}"
    static let maxTurns = 50
    static let minLength = 2
    static let genreNameMax = 30

    /// `allowedGenres`가 `nil`이면 장르 카탈로그를 받기 전이라 제공 장르 확인을 건너뜁니다.
    static func errors(_ form: GeneralStoryForm, allowedGenres: Set<String>?) -> [GeneralFieldError] {
        var errors = ErrorList()
        errors.check(form.title, GeneralFieldTarget(.title), required: true)
        errors.check(form.oneLineIntro, GeneralFieldTarget(.intro), required: true)
        errors.check(form.world, GeneralFieldTarget(.world), required: true)
        errors.check(form.progression, GeneralFieldTarget(.progression), required: true)
        checkProtagonist(form, into: &errors)
        checkSupporting(form, into: &errors)
        checkStarts(form, into: &errors)
        checkEvents(form, into: &errors)
        checkPublish(form, allowedGenres: allowedGenres, into: &errors)
        return errors.items
    }

    /// 쌓은 오류입니다. 글 칸은 비었는지, 이름 중복, 최소 길이, 상한 순서로 하나만 남깁니다.
    private struct ErrorList {
        var items: [GeneralFieldError] = []

        mutating func add(_ target: GeneralFieldTarget, _ reason: GeneralErrorReason) {
            items.append(GeneralFieldError(target: target, reason: reason))
        }

        mutating func check(_ value: String, _ target: GeneralFieldTarget, required: Bool, taken: Set<String> = []) {
            let trimmed = value.trimmed
            let reason: GeneralErrorReason? =
                if trimmed.isEmpty {
                    required ? .required : nil
                } else if taken.contains(trimmed) {
                    .duplicate
                } else if trimmed.count < minLength {
                    .tooShort
                } else if let limit = target.field.limit, trimmed.count > limit {
                    .tooLong(limit)
                } else {
                    nil
                }
            if let reason { add(target, reason) }
        }
    }

    private static func checkProtagonist(_ form: GeneralStoryForm, into errors: inout ErrorList) {
        let name = form.protagonist.name.trimmed
        let nameLimit = GeneralField.protagonistName.limit ?? .max
        if name.isEmpty, usesNameToken(form) {
            errors.add(GeneralFieldTarget(.protagonistName), .nameTokenNeedsName)
        } else if name.count > nameLimit {
            errors.add(GeneralFieldTarget(.protagonistName), .tooLong(nameLimit))
        }
        if form.protagonist.gender == nil {
            errors.add(GeneralFieldTarget(.protagonistGender), .genderRequired)
        }
        errors.check(form.protagonist.feature, GeneralFieldTarget(.protagonistFeature), required: true)
    }

    /// 주변 인물 이름은 주인공 이름과 앞 인물 이름과 겹치지 않아야 합니다.
    private static func checkSupporting(_ form: GeneralStoryForm, into errors: inout ErrorList) {
        if !(1...GeneralStoryForm.supportingMax).contains(form.supporting.count) {
            errors.add(GeneralFieldTarget(.supportingCount), .invalidCount)
        }
        let protagonistName = form.protagonist.name.trimmed
        var names: Set<String> = protagonistName.isEmpty ? [] : [protagonistName]
        for character in form.supporting {
            errors.check(character.name, .character(.characterName, character.id), required: true, taken: names)
            names.insert(character.name.trimmed)
            if character.gender == nil {
                errors.add(.character(.characterGender, character.id), .genderRequired)
            }
            errors.check(
                GeneralStoryRequest.singleLine(character.description),
                .character(.characterDescription, character.id),
                required: false
            )
            errors.check(character.feature, .character(.characterFeature, character.id), required: false)
        }
    }

    private static func checkStarts(_ form: GeneralStoryForm, into errors: inout ErrorList) {
        for start in form.startSettings {
            errors.check(start.name, .start(.startName, start.id), required: true)
            errors.check(start.prologue, .start(.prologue, start.id), required: true)
            errors.check(start.situation, .start(.situation, start.id), required: true)
            for (index, input) in start.suggestedInputs.enumerated() {
                errors.check(input, .start(.suggestedInput(index), start.id), required: true)
            }
            var endingNames: Set<String> = []
            for ending in start.endings {
                let target = { (field: GeneralField) in GeneralFieldTarget.ending(field, ending.id, startId: start.id) }
                errors.check(ending.name, target(.endingName), required: true, taken: endingNames)
                endingNames.insert(ending.name.trimmed)
                let turns = ending.minTurns.trimmed
                if turns.isEmpty {
                    errors.add(target(.minTurns), .required)
                } else if !(Int(turns).map { (0...maxTurns).contains($0) } ?? false) {
                    errors.add(target(.minTurns), .invalidNumber)
                }
                errors.check(ending.condition, target(.condition), required: true)
                errors.check(ending.epilogue, target(.epilogue), required: true)
            }
        }
    }

    private static func checkEvents(_ form: GeneralStoryForm, into errors: inout ErrorList) {
        var eventNames: Set<String> = []
        for event in form.mainEvents {
            errors.check(event.name, .event(.eventName, event.id), required: true, taken: eventNames)
            eventNames.insert(event.name.trimmed)
            errors.check(event.description, .event(.eventDescription, event.id), required: true)
            errors.check(event.keySentence, .event(.keySentence, event.id), required: true)
        }
    }

    private static func checkPublish(
        _ form: GeneralStoryForm,
        allowedGenres: Set<String>?,
        into errors: inout ErrorList
    ) {
        let genres = GeneralFieldTarget(.genres)
        if form.genres.isEmpty {
            errors.add(genres, .genreRequired)
        } else if form.genres.count > GeneralStoryForm.genreMax {
            errors.add(genres, .invalidCount)
        } else if form.genres.contains(where: { name in
            name.trimmed.isEmpty || name.count > genreNameMax || allowedGenres.map { !$0.contains(name) } == true
        }) {
            errors.add(genres, .invalidGenre)
        }
        errors.check(form.description, GeneralFieldTarget(.description), required: false)
    }

    /// 주인공 이름 칸 밖의 글에 이름 토큰이 있는지입니다.
    static func usesNameToken(_ form: GeneralStoryForm) -> Bool {
        var texts = [form.title, form.oneLineIntro, form.world, form.progression, form.description]
        texts.append(form.protagonist.feature)
        texts += form.genres
        for character in form.supporting {
            texts += [character.name, character.description, character.feature]
        }
        for start in form.startSettings {
            texts += [start.name, start.prologue, start.situation] + start.suggestedInputs
            for ending in start.endings {
                texts += [ending.name, ending.condition, ending.epilogue]
            }
        }
        for event in form.mainEvents {
            texts += [event.name, event.description, event.keySentence]
        }
        return texts.contains { $0.contains(nameToken) }
    }
}
