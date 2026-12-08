import Foundation

/// 서버 입력을 폼으로 푼 결과입니다. 서버 항목과 폼 항목의 짝을 함께 둡니다.
public struct GeneralRestoredForm: Equatable, Sendable {
    var form: GeneralStoryForm
    /// 서버 인물 순서마다 짝지은 폼 주변 인물 ID입니다. 짝이 없으면 `nil`입니다.
    var characterLinks: [String?]
    /// 폼 시작 상황 ID마다 서버 시작 상황 ID입니다.
    var startServerIds: [String: String]
}

/// 서버 설정 글(`storySettings`)을 폼 칸으로 나눕니다. 쓰는 쪽은 `GeneralStoryRequest`이고 같은 제목 절을 읽습니다.
///
/// 아는 제목 절만 칸으로 옮기고 나머지 글은 가까운 칸의 본문에 남겨 잃지 않습니다.
enum GeneralStoryRestore {
    static func restore(_ content: GeneralStoryContent, matchByPosition: Bool) -> GeneralRestoredForm {
        var form = GeneralStoryForm()
        form.title = content.title
        form.oneLineIntro = content.oneLineIntro
        let world = sections(content.storySettings.worldSetting, headings: ["세계관"])
        form.world = world[0]
        let rules = sections(content.storySettings.ruleSetting, headings: ["전개 규칙", "분량 배분"])
        let ratio = parseRatio(rules[1])
        form.descriptionRatio = ratio.value
        form.progression = [rules[0], ratio.rest].filter(\.isNotBlank).joined(separator: "\n\n")
        form.protagonist = protagonist(content.storySettings.userRoleSetting)
        form.protagonist.name = content.protagonistName ?? ""

        var parsed = supporting(content.storySettings.characterSetting)
        if parsed.isEmpty {
            parsed = content.characters.map { source in
                var character = GeneralCharacter()
                character.name = source.name
                return character
            }
        }
        if parsed.isEmpty { parsed = [GeneralCharacter()] }
        var links: [String?] = Array(repeating: nil, count: content.characters.count)
        for index in parsed.indices {
            let name = parsed[index].name.trimmed
            var match = content.characters.indices.first {
                links[$0] == nil && content.characters[$0].name.trimmed == name
            }
            if match == nil, matchByPosition, content.characters.indices.contains(index), links[index] == nil {
                match = index
            }
            guard let match else { continue }
            links[match] = parsed[index].id
            let source = content.characters[match]
            parsed[index].description = source.description ?? ""
            parsed[index].image = source.images.first.map {
                GeneralStoryImage(objectKey: $0.objectKey ?? "", previewURL: $0.imageUrl.flatMap(URL.init(string:)))
            }
        }
        form.supporting = parsed

        var startIds: [String: String] = [:]
        let starts = content.startSettings.map { source in
            var start = GeneralStartSetting()
            start.name = source.name
            start.prologue = source.prologue
            start.situation = source.startSituation
            start.suggestedInputs = (0..<GeneralStoryForm.suggestedInputCount).map {
                source.suggestedInputs[safe: $0] ?? ""
            }
            start.endings = source.endings.map { item in
                var ending = GeneralEnding()
                ending.name = item.name
                ending.minTurns = item.minTurns.map(String.init) ?? ""
                ending.condition = item.achievementCondition
                ending.epilogue = item.epilogue
                return ending
            }
            if let id = source.id { startIds[start.id] = id }
            return start
        }
        form.startSettings = starts.isEmpty ? [GeneralStartSetting()] : starts
        form.mainEvents = content.mainEvents.map { source in
            var event = GeneralMainEvent()
            event.name = source.name
            event.description = source.description
            event.keySentence = source.keySentence
            return event
        }
        form.genres = content.genres
        form.description = content.description ?? ""
        form.isPublic = content.visibility == "PUBLIC"
        if content.thumbnailUrl != nil || content.thumbnailObjectKey?.isEmpty == false {
            form.cover = GeneralStoryImage(
                objectKey: content.thumbnailObjectKey ?? "",
                previewURL: content.thumbnailUrl.flatMap(URL.init(string:))
            )
        }
        return GeneralRestoredForm(form: form, characterLinks: links, startServerIds: startIds)
    }

    // MARK: 설정 글

    /// 제목 절 순서대로 본문을 나눕니다. 첫 제목 앞의 글은 첫 절에 둡니다.
    static func sections(_ text: String, headings: [String]) -> [String] {
        var bodies = Array(repeating: [String](), count: headings.count)
        var current = 0
        var nextAllowed = 0
        for line in text.components(separatedBy: "\n") {
            if let found = headings.indices.first(where: { $0 >= nextAllowed && line.trimmed == "# \(headings[$0])" }) {
                current = found
                nextAllowed = found + 1
            } else {
                bodies[current].append(line)
            }
        }
        return bodies.map { $0.joined(separator: "\n").trimmed }
    }

    /// `묘사 n : 대사 m`을 묘사 비중으로 바꿉니다. 나머지 글은 전개 방식에 남깁니다.
    static func parseRatio(_ text: String) -> (value: Int, rest: String) {
        guard let match = text.firstMatch(of: /묘사\s*(\d+)\s*:\s*대사\s*(\d+)/),
            let description = Double(match.1), let dialogue = Double(match.2), description + dialogue > 0
        else {
            return (GeneralStoryForm.defaultRatio, text)
        }
        let total = Double(GeneralStoryForm.ratioTotal)
        let value = Int((description / (description + dialogue) * total).rounded())
        var rest = text
        rest.removeSubrange(match.range)
        return (
            min(max(value, GeneralStoryForm.ratioRange.lowerBound), GeneralStoryForm.ratioRange.upperBound),
            rest.trimmed
        )
    }

    /// 주인공 글에서 성별 절만 칸으로 옮깁니다. 예전 글의 호칭 절은 특징 본문 앞에 그대로 남깁니다.
    static func protagonist(_ text: String) -> GeneralCharacter {
        let lines = dropLeadingHeading(text.components(separatedBy: "\n"), "# 주인공")
        let afterHonorific = takeLeadingSection(lines, "## 호칭").rest
        let honorific = Array(lines.dropLast(afterHonorific.count))
        let (gender, rest) = takeGender(afterHonorific, heading: "## 성별")
        var character = GeneralCharacter()
        character.gender = gender
        character.feature = (honorific + rest).joined(separator: "\n").trimmed
        return character
    }

    /// 등장인물 글을 `## 이름` 절마다 인물로 나눕니다. 절이 없으면 글 전체를 한 인물의 특징으로 둡니다.
    static func supporting(_ text: String) -> [GeneralCharacter] {
        let lines = dropLeadingHeading(text.components(separatedBy: "\n"), "# 등장인물")
        var preamble: [String] = []
        var blocks: [(name: String, body: [String])] = []
        for line in lines {
            if let heading = line.trimmed.wholeMatch(of: /## (?!#)(.*)/) {
                blocks.append((String(heading.1).trimmed, []))
            } else if blocks.isEmpty {
                preamble.append(line)
            } else {
                blocks[blocks.count - 1].body.append(line)
            }
        }
        guard !blocks.isEmpty else {
            let feature = preamble.joined(separator: "\n").trimmed
            guard !feature.isEmpty else { return [] }
            var character = GeneralCharacter()
            character.feature = feature
            return [character]
        }
        return blocks.enumerated().map { index, block in
            let (gender, rest) = takeGender(block.body, heading: "### 성별")
            var character = GeneralCharacter()
            character.name = block.name
            character.gender = gender
            character.feature = (index == 0 ? preamble + [""] + rest : rest).joined(separator: "\n").trimmed
            return character
        }
    }

    private static func dropLeadingHeading(_ lines: [String], _ heading: String) -> [String] {
        guard let first = lines.firstIndex(where: \.isNotBlank), lines[first].trimmed == heading else { return lines }
        return Array(lines[(first + 1)...])
    }

    private static func takeLeadingSection(_ lines: [String], _ heading: String) -> (value: String?, rest: [String]) {
        guard let first = lines.firstIndex(where: \.isNotBlank), lines[first].trimmed == heading,
            first + 1 < lines.count
        else { return (nil, lines) }
        return (lines[first + 1], Array(lines[(first + 2)...]))
    }

    private static func takeGender(_ lines: [String], heading: String) -> (CharacterGender?, [String]) {
        let (value, rest) = takeLeadingSection(lines, heading)
        let gender: CharacterGender? =
            switch value?.trimmed {
            case "남성": .male
            case "여성": .female
            default: nil
            }
        return gender == nil ? (nil, lines) : (gender, rest)
    }
}
