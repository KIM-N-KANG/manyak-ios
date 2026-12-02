import Foundation

/// 일반 제작 서버 초안 payload v1입니다. 형식의 정본은 웹의 일반 제작 스냅숏이고 Android와 같은 키를 씁니다.
///
/// 쓸 때는 폼 값을 그대로 담고 장르는 이름 항목(`kind: custom`)으로 씁니다. 읽을 때는 빠지거나 타입이 다른 값을
/// 새 폼의 기본값으로 채우고, 웹이 쓴 제공 장르 ID 항목(`kind: tag`)도 읽습니다.
struct GeneralDraftPayload: Equatable, Sendable {
    /// 저장된 장르 항목입니다.
    enum Genre: Equatable, Sendable {
        case tag(Int64)
        case name(String)
    }

    /// 장르를 뺀 폼입니다. 장르는 `genres`에서 카탈로그로 풀어 채웁니다.
    var form: GeneralStoryForm
    var genres: [Genre]

    /// 제공 장르 ID 항목이 있어 카탈로그가 있어야 열 수 있는지입니다.
    var needsCatalog: Bool {
        genres.contains { if case .tag = $0 { true } else { false } }
    }

    /// 장르를 이름으로 풀어 폼을 돌려줍니다. 제공 장르 ID가 있는데 카탈로그가 없으면 `nil`입니다.
    /// 이름을 찾지 못한 항목은 버리고 중복은 뺍니다.
    func resolvedForm(catalog: GenreCatalog?) -> GeneralStoryForm? {
        if needsCatalog && catalog == nil { return nil }
        var form = form
        var names: [String] = []
        for genre in genres {
            let name: String? =
                switch genre {
                case .tag(let id): catalog?.genre(id)?.name
                case .name(let name): name
                }
            if let name, !name.isEmpty, !names.contains(name) { names.append(name) }
        }
        form.genres = names
        return form
    }

    // MARK: 쓰기

    static func json(_ form: GeneralStoryForm) -> LenientJSON {
        func image(_ image: GeneralStoryImage?) -> LenientJSON {
            image.map { .object(["objectKey": .string($0.objectKey)]) } ?? .null
        }
        func gender(_ gender: CharacterGender?) -> LenientJSON {
            gender.map { .string($0.rawValue) } ?? .null
        }
        let supporting: [LenientJSON] = form.supporting.map {
            .object([
                "id": .string($0.id), "name": .string($0.name), "gender": gender($0.gender),
                "feature": .string($0.feature), "description": .string($0.description), "image": image($0.image),
            ])
        }
        let starts: [LenientJSON] = form.startSettings.map { start in
            .object([
                "id": .string(start.id), "name": .string(start.name), "prologue": .string(start.prologue),
                "situation": .string(start.situation),
                "suggestedInputs": .array(start.suggestedInputs.map(LenientJSON.string)),
                "endings": .array(
                    start.endings.map {
                        .object([
                            "id": .string($0.id), "name": .string($0.name), "minTurns": .string($0.minTurns),
                            "condition": .string($0.condition), "epilogue": .string($0.epilogue),
                        ])
                    }
                ),
            ])
        }
        let events: [LenientJSON] = form.mainEvents.map {
            .object([
                "id": .string($0.id), "name": .string($0.name), "description": .string($0.description),
                "keySentence": .string($0.keySentence),
            ])
        }
        return .object([
            "texts": .object([
                "title": .string(form.title), "oneLineIntro": .string(form.oneLineIntro),
                "world": .string(form.world), "progression": .string(form.progression),
            ]),
            "cover": image(form.cover),
            "descriptionRatio": .number(Double(form.descriptionRatio)),
            "protagonist": .object([
                "name": .string(form.protagonist.name), "gender": gender(form.protagonist.gender),
                "feature": .string(form.protagonist.feature),
            ]),
            "supporting": .array(supporting),
            "startSettings": .array(starts),
            "mainEvents": .array(events),
            "genres": .object([
                "selected": .array(form.genres.map { .object(["kind": .string("custom"), "id": .string($0)]) }),
                "customTags": .array(form.genres.map { .object(["id": .string($0), "name": .string($0)]) }),
            ]),
            "description": .string(form.description),
            "visibility": .string(form.isPublic ? "PUBLIC" : "PRIVATE"),
        ])
    }

    // MARK: 읽기

    /// `imageURLs`는 상세 응답의 objectKey별 미리보기 주소입니다.
    init(json: LenientJSON, imageURLs: [String: String]) {
        var form = GeneralStoryForm()
        func image(_ value: LenientJSON?) -> GeneralStoryImage? {
            guard let key = value?["objectKey"]?.string, !key.isEmpty else { return nil }
            return GeneralStoryImage(objectKey: key, previewURL: imageURLs[key].flatMap(URL.init(string:)))
        }
        func gender(_ value: LenientJSON?) -> CharacterGender? {
            value?.string.flatMap(CharacterGender.init(rawValue:))
        }
        let texts = json["texts"]
        form.title = texts?["title"]?.string ?? ""
        form.oneLineIntro = texts?["oneLineIntro"]?.string ?? ""
        form.world = texts?["world"]?.string ?? ""
        form.progression = texts?["progression"]?.string ?? ""
        form.cover = image(json["cover"])
        if let ratio = json["descriptionRatio"]?.int, GeneralStoryForm.ratioRange.contains(ratio) {
            form.descriptionRatio = ratio
        }
        let protagonist = json["protagonist"]
        form.protagonist.name = protagonist?["name"]?.string ?? ""
        form.protagonist.gender = gender(protagonist?["gender"])
        form.protagonist.feature = protagonist?["feature"]?.string ?? ""
        // 다른 클라이언트가 상한보다 많이 남겼으면 앞에서부터 상한만큼만 엽니다.
        let supporting: [GeneralCharacter] = (json["supporting"]?.array ?? []).prefix(GeneralStoryForm.supportingMax)
            .map { item in
                var character = GeneralCharacter()
                if let id = item["id"]?.string, !id.isEmpty { character.id = id }
                character.name = item["name"]?.string ?? ""
                character.gender = gender(item["gender"])
                character.feature = item["feature"]?.string ?? ""
                character.description = item["description"]?.string ?? ""
                character.image = image(item["image"])
                return character
            }
        if !supporting.isEmpty { form.supporting = supporting }
        let starts: [GeneralStartSetting] = (json["startSettings"]?.array ?? []).prefix(GeneralStoryForm.startMax)
            .map(Self.start)
        if !starts.isEmpty { form.startSettings = starts }
        form.mainEvents = (json["mainEvents"]?.array ?? []).prefix(GeneralStoryForm.eventMax).map { item in
            var event = GeneralMainEvent()
            if let id = item["id"]?.string, !id.isEmpty { event.id = id }
            event.name = item["name"]?.string ?? ""
            event.description = item["description"]?.string ?? ""
            event.keySentence = item["keySentence"]?.string ?? ""
            return event
        }
        form.description = json["description"]?.string ?? ""
        form.isPublic = json["visibility"]?.string == "PUBLIC"
        self.form = form
        genres = Self.genres(json["genres"])
    }

    private static func start(_ item: LenientJSON) -> GeneralStartSetting {
        var start = GeneralStartSetting()
        if let id = item["id"]?.string, !id.isEmpty { start.id = id }
        start.name = item["name"]?.string ?? ""
        start.prologue = item["prologue"]?.string ?? ""
        start.situation = item["situation"]?.string ?? ""
        let inputs = (item["suggestedInputs"]?.array ?? []).map { $0.string ?? "" }
        start.suggestedInputs = (0..<GeneralStoryForm.suggestedInputCount).map { inputs[safe: $0] ?? "" }
        start.endings = (item["endings"]?.array ?? []).prefix(GeneralStoryForm.endingMax).map { value in
            var ending = GeneralEnding()
            if let id = value["id"]?.string, !id.isEmpty { ending.id = id }
            ending.name = value["name"]?.string ?? ""
            ending.minTurns = value["minTurns"]?.string ?? value["minTurns"]?.int.map(String.init) ?? ""
            ending.condition = value["condition"]?.string ?? ""
            ending.epilogue = value["epilogue"]?.string ?? ""
            return ending
        }
        return start
    }

    private static func genres(_ value: LenientJSON?) -> [Genre] {
        var customNames: [String: String] = [:]
        for tag in value?["customTags"]?.array ?? [] {
            if let id = tag["id"]?.string, let name = tag["name"]?.string { customNames[id] = name }
        }
        return (value?["selected"]?.array ?? []).compactMap { item in
            switch item["kind"]?.string {
            case "tag":
                item["id"]?.int64.map(Genre.tag)
            case "custom":
                item["id"]?.string.map { Genre.name(customNames[$0] ?? $0) }
            default:
                nil
            }
        }
    }
}

/// 해석 규칙을 코드가 정하는 JSON 값입니다. 서버가 해석하지 않는 초안 payload를 관대하게 읽고 그대로 씁니다.
enum LenientJSON: Equatable, Sendable, Codable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([LenientJSON])
    case object([String: LenientJSON])

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([LenientJSON].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: LenientJSON].self))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .number(let value):
            if value.rounded() == value, abs(value) < 1e15 {
                try container.encode(Int64(value))
            } else {
                try container.encode(value)
            }
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    subscript(key: String) -> LenientJSON? {
        if case .object(let object) = self { object[key] } else { nil }
    }

    var string: String? { if case .string(let value) = self { value } else { nil } }
    var array: [LenientJSON]? { if case .array(let value) = self { value } else { nil } }

    var int64: Int64? {
        switch self {
        case .number(let value) where value.rounded() == value: Int64(exactly: value)
        case .string(let value): Int64(value)
        default: nil
        }
    }

    var int: Int? { if case .number(let value) = self, value.rounded() == value { Int(exactly: value) } else { nil } }
}
