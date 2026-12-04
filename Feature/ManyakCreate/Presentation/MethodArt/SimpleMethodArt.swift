import ManyakDesignSystem
import SwiftUI

/// 간편 제작 그림입니다. 키워드 세 개를 누르고 스토리라인 단계로 넘어가 두 번째 탭을 봅니다(한 바퀴 약 11초).
struct SimpleMethodArt: View {
    @Environment(\.manyakTheme) private var theme
    @State private var targets: [SimpleArtTimeline.Target: CGPoint] = [:]

    private static let space = "simpleMethodArt"
    private let genres = CreateText.array("create_method_art_genres", count: 6)
    private let tabs = CreateText.array("create_storyline_tab_labels", count: 3)
    private let storylines = CreateText.array("create_method_art_storylines", count: 2)
    private let timeline: SimpleArtTimeline

    init() {
        let picked = CreateText.array("create_method_art_picked_genres", count: 3)
        timeline = SimpleArtTimeline(
            picks: picked.compactMap(genres.firstIndex(of:)),
            chipCount: genres.count,
            tabCount: tabs.count,
            wordCounts: storylines.map { $0.split(separator: " ").count }
        )
    }

    var body: some View {
        MethodArtSheet(loopMillis: timeline.loopMillis, stillMillis: timeline.stillMillis) { art, time in
            ZStack(alignment: .topLeading) {
                steps(art, time)
                ZStack(alignment: .topLeading) {
                    keywordPhase(art, time)
                    storylinePhase(art, time)
                }
                .padding(.top, art(9))
                .padding(.horizontal, art(5.5))
                .opacity(timeline.phaseAlpha.value(at: time))
                touch(art, time)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .coordinateSpace(.named(Self.space))
        }
    }

    private func steps(_ art: ArtScale, _ time: Double) -> some View {
        HStack(spacing: art(1.2)) {
            ForEach(0..<3, id: \.self) { step in
                let filled = step == 0 ? 1 : step == 1 ? timeline.secondStep.value(at: time) : 0
                Capsule()
                    .fill(theme.colors.border)
                    .overlay(alignment: .leading) {
                        GeometryReader { proxy in
                            Rectangle().fill(theme.colors.brand).frame(width: proxy.size.width * filled)
                        }
                    }
                    .clipShape(Capsule())
            }
        }
        .frame(height: art(0.9))
        .padding(.top, art(5))
        .padding(.horizontal, art(5.5))
    }

    private func keywordPhase(_ art: ArtScale, _ time: Double) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(CreateText.text("create_keyword_title"))
                .artText(art.text(.pretendardBold, size: 4.6, lineHeight: 1.35, letterSpacing: -0.02))
                .foregroundStyle(theme.colors.text)
                .modifier(KeywordPart(art: art, gone: timeline.keywordGone[0].value(at: time)))
            Text(CreateText.text("create_method_art_genre_label"))
                .artText(art.text(.pretendardMedium, size: 3.2))
                .foregroundStyle(theme.colors.textSubtlest)
                .padding(.top, art(4))
                .padding(.bottom, art(2))
                .modifier(KeywordPart(art: art, gone: timeline.keywordGone[1].value(at: time)))
            ManyakFlowLayout(horizontalSpacing: art(1.6), verticalSpacing: art(1.6)) {
                ForEach(genres.indices, id: \.self) { index in
                    ArtChip(art: art, label: genres[index], on: timeline.chipOn[index].value(at: time))
                        .onGeometryChange(for: CGPoint.self) { proxy in
                            let frame = proxy.frame(in: .named(Self.space))
                            return CGPoint(x: frame.midX, y: frame.midY)
                        } action: {
                            targets[.chip(index)] = $0
                        }
                        .scaleEffect(timeline.chipScale[index].value(at: time))
                }
            }
            .modifier(KeywordPart(art: art, gone: timeline.keywordGone[2].value(at: time)))
        }
    }

    private func storylinePhase(_ art: ArtScale, _ time: Double) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(CreateText.text("create_storyline_title"))
                .artText(art.text(.pretendardBold, size: 4.6, lineHeight: 1.35, letterSpacing: -0.02))
                .foregroundStyle(theme.colors.text)
                .modifier(storylinePart(art, time, 0))
            storylineTabs(art, time)
                .padding(.top, art(3.4))
                .modifier(storylinePart(art, time, 1))
            storylineText(art, time)
                .padding(.top, art(3.4))
                .modifier(storylinePart(art, time, 2))
        }
    }

    private func storylinePart(_ art: ArtScale, _ time: Double, _ part: Int) -> StorylinePart {
        StorylinePart(
            art: art,
            alpha: timeline.storylineAlpha[part].value(at: time),
            shift: timeline.storylineShift[part].value(at: time)
        )
    }

    private func storylineTabs(_ art: ArtScale, _ time: Double) -> some View {
        HStack(spacing: 0) {
            ForEach(tabs.indices, id: \.self) { index in
                Text(tabs[index])
                    .artText(art.text(.pretendardMedium, size: 3.4))
                    .foregroundStyle(
                        theme.colors.textSubtle.mix(with: theme.colors.text, by: timeline.tabOn[index].value(at: time))
                    )
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, art(1.8))
                    .onGeometryChange(for: CGPoint.self) { proxy in
                        let frame = proxy.frame(in: .named(Self.space))
                        return CGPoint(x: frame.midX, y: frame.midY)
                    } action: {
                        if index == 1 { targets[.secondTab] = $0 }
                    }
            }
        }
        .padding(.bottom, art(0.3))
        .overlay(alignment: .bottomLeading) {
            // 밑줄은 탭 아래 경계선을 덮고 위로 같은 두께만큼 올라옵니다.
            GeometryReader { proxy in
                let tab = proxy.size.width / CGFloat(tabs.count)
                ZStack(alignment: .bottomLeading) {
                    Rectangle().fill(theme.colors.border).frame(height: art(0.3))
                    Rectangle()
                        .fill(theme.colors.text)
                        .frame(width: tab, height: art(0.6))
                        .offset(x: tab * timeline.tabPosition.value(at: time))
                }
                .frame(maxHeight: .infinity, alignment: .bottomLeading)
            }
        }
    }

    /// 스토리라인을 어절 단위로 나눠 생성되듯 차례로 번지게 합니다.
    private func storylineText(_ art: ArtScale, _ time: Double) -> some View {
        let style = art.text(.maruBuriRegular, size: 4.1, lineHeight: 1.75, letterSpacing: -0.02)
        let writing = timeline.writing(at: time)
        let words = writing.map { storylines[$0.storyline].split(separator: " ").map(String.init) } ?? []
        let elapsed = writing?.elapsed ?? 0
        return ManyakFlowLayout(horizontalSpacing: style.space, verticalSpacing: 0) {
            ForEach(words.indices, id: \.self) { index in
                let since = elapsed - Double(index) * ArtWords.staggerMillis
                let fade = ArtCurve.easeOut(since / ArtWords.fadeMillis)
                let rise = ArtCurve.easeOut(since / ArtWords.riseMillis)
                Text(words[index])
                    .artText(style)
                    .foregroundStyle(theme.colors.text)
                    .fixedSize()
                    .opacity(fade)
                    .offset(y: art(4.1) * 0.25 * (1 - rise))
                    .blur(radius: 3 * (1 - fade))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func touch(_ art: ArtScale, _ time: Double) -> some View {
        if let move = timeline.touch(at: time), let to = targets[move.to] {
            let from = targets[move.from] ?? to
            ArtTouch(
                art: art,
                center: CGPoint(
                    x: from.x + (to.x - from.x) * move.progress,
                    y: from.y + (to.y - from.y) * move.progress
                ),
                alpha: timeline.touchAlpha.value(at: time),
                scale: timeline.touchScale.value(at: time)
            )
        }
    }
}

/// 키워드 단계의 한 묶음이 왼쪽으로 흐려지며 빠지는 정도입니다.
private struct KeywordPart: ViewModifier {
    let art: ArtScale
    let gone: Double

    func body(content: Content) -> some View {
        content
            .opacity(1 - gone)
            .offset(x: -art(5) * gone)
            .blur(radius: 2 * gone)
    }
}

/// 스토리라인 단계의 한 묶음이 오른쪽에서 밀려 들어오는 정도입니다.
private struct StorylinePart: ViewModifier {
    let art: ArtScale
    let alpha: Double
    let shift: Double

    func body(content: Content) -> some View {
        content
            .opacity(alpha)
            .offset(x: art(7) * shift)
    }
}
