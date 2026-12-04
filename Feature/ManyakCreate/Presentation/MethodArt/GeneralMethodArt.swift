import ManyakDesignSystem
import SwiftUI

/// 일반 제작 그림입니다. 제목과 한 줄 소개를 한 글자씩 입력하고 장르와 인물을 하나씩 띄웁니다.
struct GeneralMethodArt: View {
    @Environment(\.manyakTheme) private var theme

    private let texts = [CreateText.text("create_method_art_title"), CreateText.text("create_method_art_intro")]
    private let genres = CreateText.array("create_method_art_picked_genres", count: 3)
    private let avatars = CreateText.array("create_method_art_character_avatars", count: 2)
    private let names = CreateText.array("create_method_art_character_names", count: 2)
    private let labels = [
        CreateText.text("create_method_art_title_label"), CreateText.text("create_method_art_intro_label"),
        CreateText.text("create_method_art_genre_label"), CreateText.text("create_method_art_characters_label"),
    ]
    private let timeline: GeneralArtTimeline

    init() {
        timeline = GeneralArtTimeline(texts: texts, popCounts: [genres.count, names.count])
    }

    var body: some View {
        MethodArtSheet(
            loopMillis: timeline.loopMillis,
            stillMillis: timeline.stillMillis,
            startDelay: GeneralArtTimeline.startDelay
        ) { art, time in
            VStack(alignment: .leading, spacing: art(1.8)) {
                textField(art, time, field: 0)
                textField(art, time, field: 1)
                popField(art, time, field: 2, gap: 1.6) {
                    index in
                    ArtChip(art: art, label: genres[index], on: 1)
                }
                popField(art, time, field: 3, gap: 3) {
                    index in
                    character(art, index)
                }
            }
            .padding(.top, art(5))
            .padding(.horizontal, art(5.5))
            .opacity(timeline.formAlpha.value(at: time))
        }
    }

    private func label(_ art: ArtScale, _ time: Double, field: Int, _ text: String) -> some View {
        Text(text)
            .artText(art.text(.pretendardMedium, size: 3.2))
            .foregroundStyle(
                theme.colors.textSubtlest.mix(with: theme.colors.textBrand, by: timeline.hint[field].value(at: time))
            )
            .padding(.bottom, art(1))
    }

    /// 입력 칸입니다. 입력 중인 칸은 포커스 테두리를 두르고, 비어 있는 동안은 자리 표시 막대를 둡니다.
    private func textField(_ art: ArtScale, _ time: Double, field: Int) -> some View {
        let typing = timeline.typings[field]
        let typed = typing.typedCount(at: time)
        let caret = typing.charTimes.first.map { time >= $0 && time < typing.caretEnd } ?? false
        let focus = timeline.ring[field].value(at: time)
        let isActive = timeline.active[field].contains(time)
        return VStack(alignment: .leading, spacing: 0) {
            label(art, time, field: field, labels[field])
            ZStack(alignment: .leading) {
                if typed > 0 || caret {
                    TrailingOverflowLayout {
                        HStack(alignment: .center, spacing: art(0.4)) {
                            Text(String(texts[field].prefix(typed)))
                                .artText(art.text(.pretendardRegular, size: 3.6))
                                .foregroundStyle(theme.colors.text)
                                .lineLimit(1)
                                .fixedSize()
                            if caret {
                                Rectangle()
                                    .fill(theme.colors.brand)
                                    .frame(width: art(0.5), height: art(3.6))
                                    .opacity(typing.caretVisible(at: time) ? 1 : 0)
                            }
                        }
                    }
                } else if !isActive {
                    placeholder(art, height: 3.6 * 0.7)
                }
            }
            .padding(.horizontal, art(3.6))
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: art(10.3))
            .clipped()
            .background {
                ZStack {
                    let glow = art(0.5) * focus
                    if glow > 0 {
                        // 입력 중인 칸 바깥에 두르는 반투명 테두리입니다. 포커스가 풀리면 두께와 함께 사라집니다.
                        RoundedRectangle(cornerRadius: art(3.6) + glow / 2)
                            .stroke(theme.colors.borderInput.opacity(focus / 2), lineWidth: glow)
                            .padding(-glow / 2)
                    }
                    ArtControl(
                        art: art,
                        fill: theme.colors.surfaceRaised,
                        ring: theme.colors.border.mix(with: theme.colors.borderInput, by: focus)
                    )
                }
            }
        }
    }

    /// 장르와 인물처럼 항목이 하나씩 떠오르는 칸입니다. 비어 있는 동안은 자리 표시 막대를 둡니다.
    private func popField<Item: View>(
        _ art: ArtScale,
        _ time: Double,
        field: Int,
        gap: CGFloat,
        @ViewBuilder item: @escaping (Int) -> Item
    ) -> some View {
        let group = timeline.pops[field - timeline.typings.count]
        return VStack(alignment: .leading, spacing: 0) {
            label(art, time, field: field, labels[field])
            ZStack(alignment: .leading) {
                placeholder(art, height: 2.6)
                    .opacity(group.placeholder.value(at: time))
                ManyakFlowLayout(horizontalSpacing: art(gap), verticalSpacing: art(gap)) {
                    ForEach(group.fade.indices, id: \.self) { index in
                        let fade = group.fade[index].value(at: time)
                        let rise = group.rise[index].value(at: time)
                        item(index)
                            .opacity(fade)
                            .offset(y: art(1.6) * (1 - rise))
                            .scaleEffect(0.88 + 0.12 * rise)
                            .blur(radius: 2 * (1 - fade))
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: art(6.4), alignment: .leading)
        }
    }

    /// 첫 인물이 주인공이라 아바타를 브랜드 색으로 구분합니다.
    private func character(_ art: ArtScale, _ index: Int) -> some View {
        let isLead = index == 0
        return HStack(spacing: art(1.4)) {
            Text(avatars[index])
                .artText(art.text(.pretendardBold, size: 2.8))
                .foregroundStyle(isLead ? theme.colors.textBrand : theme.colors.textSubtle)
                .frame(width: art(6.4), height: art(6.4))
                .background(isLead ? theme.colors.backgroundBrandSubtle : theme.colors.backgroundNeutral, in: Circle())
            Text(names[index])
                .artText(art.text(.pretendardMedium, size: 3.4))
                .foregroundStyle(theme.colors.text)
                .lineLimit(1)
                .fixedSize()
        }
    }

    private func placeholder(_ art: ArtScale, height: CGFloat) -> some View {
        GeometryReader { proxy in
            RoundedRectangle(cornerRadius: art(1))
                .fill(theme.colors.backgroundNeutral)
                .frame(width: proxy.size.width * 0.4, height: art(height))
                .frame(maxHeight: .infinity)
        }
        .frame(height: art(height))
    }
}

/// 입력한 글과 커서입니다. 칸보다 긴 글은 실제 입력창처럼 앞이 밀려 끝부분이 보입니다.
private struct TrailingOverflowLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let line = subviews.first?.sizeThatFits(.unspecified) ?? .zero
        return CGSize(width: proposal.width ?? line.width, height: line.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let line = subviews.first else { return }
        let size = line.sizeThatFits(.unspecified)
        line.place(
            at: CGPoint(x: bounds.minX + min(0, bounds.width - size.width), y: bounds.minY),
            proposal: ProposedViewSize(size)
        )
    }
}
