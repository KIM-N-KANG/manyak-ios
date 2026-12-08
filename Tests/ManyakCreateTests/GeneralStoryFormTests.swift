import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import ManyakCreate

@Suite("일반 제작 폼 검증과 변환")
struct GeneralStoryFormTests {
    @Test("빈 폼은 탭 순서로 필수 오류를 쌓고 주요 사건 탭에는 오류가 없다")
    func emptyFormErrors() {
        let form = GeneralStoryForm()
        let errors = GeneralStoryValidation.errors(form, allowedGenres: nil)
        #expect(errors.first?.target == GeneralFieldTarget(.title))
        #expect(errors.first?.reason == .required)
        let tabs = errors.map(\.target.tab)
        #expect(tabs == tabs.sorted())
        #expect(!tabs.contains(.events))
        #expect(errors.contains { $0.target == GeneralFieldTarget(.protagonistGender) && $0.reason == .genderRequired })
        #expect(errors.contains { $0.target == GeneralFieldTarget(.genres) && $0.reason == .genreRequired })
        // 선택 칸인 주변 인물 소개와 특징, 주요 내용은 비어도 오류가 아닙니다.
        #expect(!errors.contains { $0.target.field == .characterDescription || $0.target.field == .description })
    }

    @Test("한 글자는 최소 길이 오류이고 이름 중복이 먼저다")
    func shortAndDuplicate() {
        var form = GeneralStoryForm()
        form.title = " 가 "
        form.protagonist.name = "해솔"
        form.supporting[0].name = "해솔"
        var second = GeneralCharacter()
        second.name = "하"
        form.supporting.append(second)
        let errors = Dictionary(
            GeneralStoryValidation.errors(form, allowedGenres: nil).map { ($0.target, $0.reason) },
            uniquingKeysWith: { first, _ in first }
        )
        #expect(errors[GeneralFieldTarget(.title)] == .tooShort)
        #expect(errors[.character(.characterName, form.supporting[0].id)] == .duplicate)
        #expect(errors[.character(.characterName, second.id)] == .tooShort)
    }

    @Test("이름 토큰을 쓰면 주인공 이름이 필요하다")
    func nameToken() {
        var form = GeneralStoryForm()
        form.startSettings[0].prologue = "{username}은 잠에서 깼다"
        #expect(GeneralStoryValidation.errors(form, allowedGenres: nil).contains { $0.reason == .nameTokenNeedsName })
        form.protagonist.name = "윤해솔"
        #expect(!GeneralStoryValidation.errors(form, allowedGenres: nil).contains { $0.reason == .nameTokenNeedsName })
    }

    @Test("제공 장르가 아니면 오류이고 카탈로그가 없으면 확인을 건너뛴다")
    func genres() {
        var form = GeneralStoryForm()
        form.genres = ["없는 장르"]
        let genre = GeneralFieldTarget(.genres)
        #expect(
            GeneralStoryValidation.errors(form, allowedGenres: ["괴담"]).contains {
                $0.target == genre && $0.reason == .invalidGenre
            }
        )
        #expect(!GeneralStoryValidation.errors(form, allowedGenres: nil).contains { $0.target == genre })
    }

    @Test("최소 턴 수는 숫자 두 자리까지 받고 50을 넘으면 50으로 맞춘다")
    func minTurnsInput() {
        #expect(GeneralField.minTurns.accept("7a5") == "50")
        #expect(GeneralField.minTurns.accept("12") == "12")
        #expect(GeneralField.minTurns.accept("abc") == "")
        #expect(GeneralField.title.accept("가\n나\t다") == "가 나 다")
        #expect(GeneralField.characterName.accept(String(repeating: "가", count: 40)).count == 30)
    }

    @Test("오류 문구는 칸 이름의 받침에 맞춰 조사를 고른다")
    func particles() {
        #expect(GeneralText.hasFinalConsonant("제목"))
        #expect(!GeneralText.hasFinalConsonant("한 줄 소개"))
        #expect(GeneralText.error(.required, field: .title) == "제목을 입력해 주세요")
        #expect(GeneralText.error(.required, field: .intro) == "한 줄 소개를 입력해 주세요")
        #expect(GeneralText.error(.tooShort, field: .prologue) == "프롤로그는 2자 이상 입력해 주세요")
        #expect(GeneralText.error(.required, field: .suggestedInput(1)) == "추천 입력을 모두 채워 주세요")
    }

    @Test("항목에 입력이 있으면 지우기 전에 확인하고 첫 시작 상황과 마지막 주변 인물은 지우지 않는다")
    func removal() {
        var form = GeneralStoryForm()
        let first = form.startSettings[0].id
        form.remove(.start(first))
        #expect(form.startSettings.count == 1)
        form.remove(.supporting(form.supporting[0].id))
        #expect(form.supporting.count == 1)
        #expect(!form.hasInput(.supporting(form.supporting[0].id)))
        form.supporting[0].name = "도하람"
        #expect(form.hasInput(.supporting(form.supporting[0].id)))
    }

    // MARK: 등록 요청

    @Test("등록 요청은 설정 글을 마크다운으로 합치고 빈 선택 값은 키를 뺀다")
    func request() throws {
        var form = GeneralStoryForm()
        form.title = " 노선도에 없는 역 "
        form.world = "유실역"
        form.progression = ""
        form.descriptionRatio = 7
        form.protagonist.name = "윤해솔"
        form.protagonist.gender = .female
        form.protagonist.feature = "회사원"
        form.supporting[0].name = "도하람"
        form.supporting[0].gender = .male
        form.supporting[0].description = "관리인\n무뚝뚝함"
        form.supporting[0].image = GeneralStoryImage(objectKey: "k1")
        form.genres = ["괴담"]
        let json = try encoded(GeneralStoryRequest(form: form, draftId: "d1"))
        #expect(json["title"] as? String == "노선도에 없는 역")
        #expect(json["description"] == nil)
        #expect(json["thumbnailObjectKey"] == nil)
        #expect(json["visibility"] as? String == "PRIVATE")
        #expect(json["protagonistName"] as? String == "윤해솔")
        #expect(json["draftId"] as? String == "d1")
        let settings = try #require(json["storySettings"] as? [String: String])
        #expect(settings["worldSetting"] == "# 세계관\n유실역")
        #expect(settings["userRoleSetting"] == "# 주인공\n## 성별\n여성\n회사원")
        #expect(settings["characterSetting"] == "# 등장인물\n\n## 도하람\n### 성별\n남성")
        #expect(settings["ruleSetting"] == "# 분량 배분\n묘사 7 : 대사 3")
        let characters = try #require(json["characters"] as? [[String: Any]])
        #expect(characters.first?["description"] as? String == "관리인 무뚝뚝함")
        let images = try #require(characters.first?["images"] as? [[String: String]])
        #expect(images == [["objectKey": "k1", "imageName": "도하람_기본"]])
        let starts = try #require(json["startSettings"] as? [[String: Any]])
        #expect(starts.first?["endings"] == nil)
    }

    private func encoded(_ request: GeneralStoryRequest) throws -> [String: Any] {
        let data = try JSONEncoder().encode(request)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    // MARK: 초안 payload

    @Test("초안 payload는 쓴 폼을 그대로 다시 읽고 장르는 이름 항목으로 쓴다")
    func payloadRoundTrip() throws {
        var form = GeneralStoryForm()
        form.title = "제목"
        form.descriptionRatio = 3
        form.protagonist.gender = .male
        form.supporting[0].image = GeneralStoryImage(objectKey: "k1")
        var ending = GeneralEnding()
        ending.minTurns = "20"
        form.startSettings[0].endings = [ending]
        form.mainEvents = [GeneralMainEvent()]
        form.genres = ["괴담", "로맨스"]
        form.isPublic = true
        let json = GeneralDraftPayload.json(form)
        let data = try JSONEncoder().encode(json)
        let decoded = try JSONDecoder().decode(LenientJSON.self, from: data)
        let payload = GeneralDraftPayload(json: decoded, imageURLs: ["k1": "https://example.com/k1.jpg"])
        #expect(payload.genres == [.name("괴담"), .name("로맨스")])
        let resolved = try #require(payload.resolvedForm(catalog: nil))
        var expected = form
        // 주인공은 하나라 payload에 화면 식별자를 남기지 않습니다.
        expected.protagonist.id = resolved.protagonist.id
        expected.supporting[0].image?.previewURL = URL(string: "https://example.com/k1.jpg")
        #expect(resolved == expected)
    }

    @Test("제공 장르 ID 항목은 카탈로그로 이름을 찾고 카탈로그가 없으면 열지 않는다")
    func payloadTagGenres() {
        let json = LenientJSON.object([
            "genres": .object([
                "selected": .array([
                    .object(["kind": .string("tag"), "id": .number(4)]),
                    .object(["kind": .string("custom"), "id": .string("c1")]),
                ]),
                "customTags": .array([.object(["id": .string("c1"), "name": .string("직접")])]),
            ])
        ])
        let payload = GeneralDraftPayload(json: json, imageURLs: [:])
        #expect(payload.needsCatalog)
        #expect(payload.resolvedForm(catalog: nil) == nil)
        let catalog = GenreCatalog(genres: [Genre(id: 4, name: "괴담")], featured: [])
        #expect(payload.resolvedForm(catalog: catalog)?.genres == ["괴담", "직접"])
    }

    // MARK: 이미지

    @Test("이미지 형식은 바이트로 확인하고 5MB를 넘으면 받지 않는다")
    func imageFormat() throws {
        let jpeg = try #require(Self.jpeg(width: 400, height: 300))
        #expect(GeneralImageProcessing.format(of: jpeg) == .jpeg)
        #expect(GeneralImageProcessing.format(of: Data("RIFF0000WEBP".utf8)) == .webP)
        #expect(GeneralImageProcessing.format(of: Data("GIF89a".utf8)) == nil)
        #expect(GeneralImageProcessing.prepare(jpeg, kind: .cover)?.pixelSize == CGSize(width: 400, height: 300))
        var large = jpeg
        large.append(Data(count: GeneralImageProcessing.maxBytes))
        #expect(GeneralImageProcessing.prepare(large, kind: .cover) == nil)
    }

    @Test("자르기 창은 이미지 안에 머물고 결과는 비율 단위 크기다")
    func cropGeometry() throws {
        let image = CGSize(width: 1200, height: 900)
        let ratio = GeneralImageKind.cover.ratio
        #expect(GeneralCropGeometry.baseSize(image: image, ratio: ratio) == CGSize(width: 675, height: 900))
        let rect = GeneralCropGeometry.cropRect(image: image, ratio: ratio, zoom: 2, center: CGPoint(x: 0, y: 0))
        #expect(rect.minX == 0 && rect.minY == 0)
        #expect(rect.size == CGSize(width: 337.5, height: 450))
        #expect(GeneralCropGeometry.outputSize(for: rect.size, ratio: ratio) == CGSize(width: 336, height: 448))
        #expect(
            GeneralCropGeometry.outputSize(
                for: CGSize(width: 4000, height: 3000),
                ratio: GeneralImageKind.character.ratio
            )
                == CGSize(width: 1440, height: 1080)
        )
        let jpeg = try #require(Self.jpeg(width: 1200, height: 900))
        let source = try #require(GeneralImageProcessing.prepare(jpeg, kind: .cover))
        let cropped = try #require(GeneralImageProcessing.crop(source, rect: rect))
        #expect(GeneralImageProcessing.format(of: cropped) == .jpeg)
    }

    static func jpeg(width: Int, height: Int) -> Data? {
        guard
            let context = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            )
        else { return nil }
        context.setFillColor(CGColor(red: 0.3, green: 0.4, blue: 0.5, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        guard let image = context.makeImage() else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }
}
