import ManyakDesignSystem
import Testing

@Suite("인물과 장면 이미지 주소 검사")
struct ManyakImageURLTests {
    private let generated = "https://cdn.manyak.app/characters/generated/watchmaker.png"
    private let original =
        "https://dev-cdn.manyak.app/characters/originals/cca6358a-0ef3-4709-88d1-100b9faeeca8/오만수_561c77ff.webp"
    private let realtime =
        "https://dev-cdn.manyak.app/chat-images/2f1c9a8e-7b3d-4c1a-9e2f-5d6a7b8c9d0e/3-1c2d3e4f-5a6b.webp"
    private let scene = "https://dev-cdn.manyak.app/scenes/originals/cca6358a/platform_1a2b3c4d.webp"

    @Test("운영과 개발 CDN의 생성, 오리지널, 업로드, 채팅, 장면 경로를 허용한다")
    func allowsKnownPaths() {
        let allowed = [
            generated,
            "https://dev-cdn.manyak.app/characters/generated/a.png",
            original,
            "https://cdn.manyak.app/characters/originals/a.png",
            "https://cdn.manyak.app/characters/uploaded/a.png",
            realtime,
            scene,
        ]
        for string in allowed {
            #expect(ManyakImageURL.characterImage(string) != nil, "\(string)")
        }
    }

    @Test("다른 호스트, 평문, 포트, 자격 증명, 다른 경로와 접두어만 있는 경로를 막는다")
    func rejectsEverythingElse() {
        let rejected = [
            "https://cdn.manyak.app.evil.example/characters/generated/a.png",
            "http://cdn.manyak.app/characters/generated/a.png",
            "https://cdn.manyak.app:8443/characters/generated/a.png",
            "https://cdn.manyak.app:443/characters/generated/a.png",
            "https://user:pw@cdn.manyak.app/characters/generated/a.png",
            "https://user@cdn.manyak.app/characters/generated/a.png",
            "https://cdn.manyak.app/covers/a.png",
            "https://cdn.manyak.app/characters/generated/",
            "https://cdn.manyak.app/characters/originals/",
            "https://cdn.manyak.app/chat-images/",
            "https://cdn.manyak.app/scenes/originals/",
            "주소가 아님",
            "",
        ]
        for string in rejected {
            #expect(ManyakImageURL.characterImage(string) == nil, "\(string)")
        }
    }

    @Test("장면 이미지는 허용한 주소 가운데 오리지널 장면 경로만이다")
    func detectsSceneImages() {
        #expect(ManyakImageURL.isSceneImage(scene))
        #expect(ManyakImageURL.isSceneImage("https://cdn.manyak.app/scenes/originals/s1/valley.webp"))
        #expect(!ManyakImageURL.isSceneImage("https://cdn.manyak.app/scenes/originals/"))
        #expect(!ManyakImageURL.isSceneImage("https://evil.example/scenes/originals/s1/valley.webp"))
        #expect(!ManyakImageURL.isSceneImage("https://cdn.manyak.app/scenes/generated/s1/valley.webp"))
        #expect(!ManyakImageURL.isSceneImage(generated))
        #expect(!ManyakImageURL.isSceneImage("주소가 아님"))
    }
}
