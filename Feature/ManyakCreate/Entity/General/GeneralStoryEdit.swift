import Foundation

/// 기존 스토리 수정 본문(`PATCH stories/{id}`)입니다. 빠진 키는 서버가 그대로 둡니다.
///
/// 폼을 연 시점의 값(`GeneralEditBase.baseline`)과 다른 필드만 싣습니다. 소개를 비우면 빈 글을 보내 지우고,
/// 주인공 이름을 비우면 싣지 않아 서버가 기존 이름을 둡니다.
struct GeneralStoryPatch: Encodable, Equatable, Sendable {
    struct StartSetting: Encodable, Equatable, Sendable {
        let id: String?
        let name: String
        let prologue: String
        let startSituation: String
        let suggestedInputs: [String]
        let endings: [GeneralStoryRequest.Ending]
    }

    struct Character: Encodable, Equatable, Sendable {
        let id: String?
        let name: String
        /// `nil`이면 기존 소개를 둡니다.
        let description: String?
        let images: [Image]
    }

    /// 서버에 있는 이미지는 ID만, 새로 올린 이미지는 object key와 이름을 보냅니다.
    struct Image: Encodable, Equatable, Sendable {
        var id: String?
        var objectKey: String?
        var imageName: String?
    }

    var title: String?
    var oneLineIntro: String?
    var description: String?
    var genres: [String]?
    var protagonistName: String?
    var storySettings: GeneralStoryRequest.StorySettings?
    var startSettings: [StartSetting]?
    var mainEvents: [GeneralStoryRequest.MainEvent]?
    var visibility: String?
    var thumbnailObjectKey: String?
    var characters: [Character]?

    var isEmpty: Bool { self == GeneralStoryPatch() }
}

/// 수정 폼을 연 시점의 기준입니다. 바뀐 필드를 고르고 폼 밖 서버 인물과 바꾸지 않은 이미지를 지킵니다.
public struct GeneralEditBase: Equatable, Sendable {
    struct Link: Equatable, Sendable {
        /// 짝지은 폼 주변 인물 ID입니다. 없으면 폼 밖 인물로 그대로 보냅니다.
        let formId: String?
        let source: GeneralStoryContent.Character
    }

    let storyId: String
    let characters: [Link]
    let startServerIds: [String: String]
    /// 연 시점의 폼입니다. 변경 여부와 표지 삭제를 이 값과 비교합니다.
    var originalForm: GeneralStoryForm
    var baseline: GeneralStoryPatch
    /// 반려나 실패한 수정 제출본이 있으면 다음 PATCH가 그 제출본을 덮어쓰므로 모든 필드를 보냅니다.
    var sendAll: Bool

    init(storyId: String, restored: GeneralRestoredForm, content: GeneralStoryContent, sendAll: Bool) {
        self.storyId = storyId
        characters = zip(restored.characterLinks, content.characters).map { Link(formId: $0, source: $1) }
        startServerIds = restored.startServerIds
        originalForm = restored.form
        self.sendAll = sendAll
        baseline = GeneralStoryPatch()
        baseline = candidate(restored.form)
    }

    /// 연 뒤로 바뀐 입력이 없어 요청 없이 돌아가도 되는지입니다.
    func isUnchanged(_ form: GeneralStoryForm) -> Bool { !sendAll && form == originalForm }

    /// 처음 표지가 있었는데 지금 없으면 PATCH 전에 표지를 따로 지웁니다.
    func deletesCover(_ form: GeneralStoryForm) -> Bool { originalForm.cover != nil && form.cover == nil }

    /// 표지를 지운 뒤의 기준입니다. 다시 시도할 때 표지를 또 지우지 않습니다.
    mutating func coverDeleted() {
        originalForm.cover = nil
        baseline.thumbnailObjectKey = nil
    }

    func patch(_ form: GeneralStoryForm) -> GeneralStoryPatch {
        let current = candidate(form)
        func changed<T: Equatable>(_ value: T?, _ original: T?) -> T? {
            sendAll || value != original ? value : nil
        }
        return GeneralStoryPatch(
            title: changed(current.title, baseline.title),
            oneLineIntro: changed(current.oneLineIntro, baseline.oneLineIntro),
            description: changed(current.description, baseline.description),
            genres: changed(current.genres, baseline.genres),
            protagonistName: changed(current.protagonistName, baseline.protagonistName),
            storySettings: changed(current.storySettings, baseline.storySettings),
            startSettings: changed(current.startSettings, baseline.startSettings),
            mainEvents: changed(current.mainEvents, baseline.mainEvents),
            visibility: changed(current.visibility, baseline.visibility),
            thumbnailObjectKey: changed(current.thumbnailObjectKey, baseline.thumbnailObjectKey),
            characters: changed(current.characters, baseline.characters)
        )
    }

    /// 보낼 필드에 걸린 오류만 남깁니다. 바꾸지 않은 기존 내용은 검증하지 않습니다.
    /// 주인공 이름 오류는 다른 칸 글의 이름 토큰에도 걸리므로 늘 남깁니다.
    func filter(_ errors: [GeneralFieldError], form: GeneralStoryForm) -> [GeneralFieldError] {
        guard !sendAll else { return errors }
        let patch = patch(form)
        return errors.filter { $0.target.field == .protagonistName || patch.sends($0.target.field) }
    }

    /// 폼 전체를 수정 본문 모양으로 만듭니다. 등록 본문과 같은 변환을 쓰고 서버 ID를 붙입니다.
    private func candidate(_ form: GeneralStoryForm) -> GeneralStoryPatch {
        let request = GeneralStoryRequest(form: form, draftId: nil)
        let starts = zip(form.startSettings, request.startSettings).map { start, item in
            GeneralStoryPatch.StartSetting(
                id: startServerIds[start.id],
                name: item.name,
                prologue: item.prologue,
                startSituation: item.startSituation,
                suggestedInputs: item.suggestedInputs,
                endings: item.endings ?? []
            )
        }
        let matched = form.supporting.map { character in
            Self.character(character, source: characters.first { $0.formId == character.id }?.source)
        }
        let outside = characters.filter { $0.formId == nil }.map { link in
            GeneralStoryPatch.Character(
                id: link.source.id,
                name: link.source.name,
                description: nil,
                images: link.source.images.map(Self.reference)
            )
        }
        return GeneralStoryPatch(
            title: request.title,
            oneLineIntro: request.oneLineIntro,
            description: request.description ?? "",
            genres: request.genres,
            protagonistName: request.protagonistName,
            storySettings: request.storySettings,
            startSettings: starts,
            mainEvents: request.mainEvents,
            visibility: request.visibility,
            thumbnailObjectKey: request.thumbnailObjectKey,
            characters: matched + outside
        )
    }

    /// 첫 이미지만 폼에서 바꾸고 나머지 이미지는 그대로 둡니다.
    private static func character(
        _ character: GeneralCharacter,
        source: GeneralStoryContent.Character?
    ) -> GeneralStoryPatch.Character {
        let name = character.name.trimmed
        let kept = source?.images.map(reference) ?? []
        let uploaded = character.image.flatMap { image in
            image.objectKey.isNotBlank && image.objectKey != source?.images.first?.objectKey ? image.objectKey : nil
        }
        let images: [GeneralStoryPatch.Image] =
            if let uploaded {
                [GeneralStoryPatch.Image(objectKey: uploaded, imageName: "\(name)_기본")] + kept.dropFirst()
            } else if character.image != nil {
                kept
            } else {
                Array(kept.dropFirst())
            }
        return GeneralStoryPatch.Character(
            id: source?.id,
            name: name,
            description: GeneralStoryRequest.singleLine(character.description).trimmed,
            images: images
        )
    }

    private static func reference(_ image: GeneralStoryContent.Image) -> GeneralStoryPatch.Image {
        if let id = image.id { return GeneralStoryPatch.Image(id: id) }
        return GeneralStoryPatch.Image(objectKey: image.objectKey, imageName: image.imageName)
    }
}

extension GeneralStoryPatch {
    /// 칸의 값이 이 본문에 실리는지입니다. 설정 글에 합치는 칸은 설정 글이 실리면 함께 실립니다.
    fileprivate func sends(_ field: GeneralField) -> Bool {
        switch field {
        case .title: title != nil
        case .intro: oneLineIntro != nil
        case .cover: thumbnailObjectKey != nil
        case .world, .progression, .protagonistName, .protagonistGender, .protagonistFeature, .characterGender,
            .characterFeature:
            storySettings != nil
        case .supportingCount, .characterName: storySettings != nil || characters != nil
        case .characterDescription, .characterImage: characters != nil
        case .startName, .prologue, .situation, .suggestedInput, .endingName, .minTurns, .condition, .epilogue:
            startSettings != nil
        case .eventName, .eventDescription, .keySentence: mainEvents != nil
        case .genres: genres != nil
        case .description: description != nil
        }
    }
}
