import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 마이 맨 위의 프로필 행입니다. 행 전체가 프로필 수정으로 가는 버튼이고 안쪽 연동 버튼은 자기 동작을 합니다.
/// 게스트에게는 같은 자리에 게스트 표시와 로그인 버튼을 둡니다.
///
/// 아바타 왼쪽은 아래 묶음 상자의 왼쪽 끝과 맞춰 좌우 여백을 두지 않고 위아래만 8pt 여백을 둡니다. 행 전체가
/// 눌림 영역입니다. SwiftUI는 버튼 안의 버튼을 따로 받지 못하므로 같은 배치를 두 번 그립니다. 아래 층은 행 전체
/// 버튼이고 연동 칩 자리를 비워 둡니다. 위 층은 같은 자리에 연동 칩만 그립니다.
struct MyProfileHeader: View {
    @Environment(\.manyakTheme) private var theme

    let model: MyProfileHeaderModel
    let onLogin: () -> Void
    let onEdit: () -> Void
    let onRetry: () -> Void
    let onLink: (AuthProvider) -> Void

    var body: some View {
        switch model {
        case .guest:
            MyProfileHeaderGuest(onLogin: onLogin)
        case .loaded(let profile):
            ZStack(alignment: .topLeading) {
                Button(action: onEdit) {
                    MyProfileHeaderLayout(profile: profile, layer: .row, onLink: onLink)
                }
                .buttonStyle(.manyakPressable(Rectangle()))
                .accessibilityLabel(profile.nickname)
                .accessibilityHint(MyText.profileEditAction)
                // 칩 층이 위에 그려져도 VoiceOver는 닉네임을 먼저 읽습니다.
                .accessibilitySortPriority(1)
                MyProfileHeaderLayout(profile: profile, layer: .chips, onLink: onLink)
            }
            .accessibilityElement(children: .contain)
        case .loading:
            MyProfileHeaderLoading()
        case .failed:
            MyProfileHeaderFailed(onRetry: onRetry)
        }
    }
}

/// 두 층이 같은 크기와 위치를 갖도록 한 배치로 그립니다. 각 층은 자기 몫이 아닌 부분을 숨깁니다.
private struct MyProfileHeaderLayout: View {
    enum Layer {
        /// 행 전체 버튼의 모양입니다. 연동 칩은 자리만 차지합니다.
        case row
        /// 연동 칩만 보이고 누를 수 있습니다.
        case chips
    }

    @Environment(\.manyakTheme) private var theme

    let profile: MemberProfile
    let layer: Layer
    let onLink: (AuthProvider) -> Void

    var body: some View {
        HStack(spacing: theme.spacing.gutter) {
            MyProfileAvatar(profile: profile)
                .shown(layer == .row)
            VStack(alignment: .leading, spacing: theme.spacing.inline) {
                MyNicknameRow(nickname: profile.nickname)
                    .shown(layer == .row)
                if !profile.linkedProviders.isEmpty {
                    MyLinkedAccountRow(linked: profile.linkedProviders, onLink: onLink)
                        .shown(layer == .chips)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, theme.spacing.compact)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// 자리는 그대로 두고 숨깁니다. 숨긴 부분은 그리지 않고 터치와 VoiceOver도 받지 않습니다.
    @ViewBuilder fileprivate func shown(_ isShown: Bool) -> some View {
        if isShown {
            self
        } else {
            hidden()
        }
    }
}

/// 로그인하지 않았습니다. 회원의 프로필 행과 같은 자리에 심벌을 넣은 빈 원과 "게스트"를 두고 오른쪽에 로그인 버튼을 둡니다.
/// 큰 글자로 한 줄에 들어가지 않으면 버튼을 아래 줄로 내려 폭을 채웁니다.
private struct MyProfileHeaderGuest: View {
    @Environment(\.manyakTheme) private var theme

    let onLogin: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: theme.spacing.gutter) {
                identity
                Spacer(minLength: 0)
                ManyakButton(MyText.login, controlSize: .regular, action: onLogin)
            }
            VStack(alignment: .leading, spacing: theme.spacing.component) {
                identity
                ManyakButton(MyText.login, fillsWidth: true, controlSize: .regular, action: onLogin)
            }
        }
        .padding(.vertical, theme.spacing.compact)
    }

    private var identity: some View {
        HStack(spacing: theme.spacing.gutter) {
            MyProfileAvatar(profile: nil)
                .overlay {
                    Image(ManyakIcon.manyakSymbol)
                        .resizable()
                        .scaledToFit()
                        .frame(width: theme.sizes.placeholderSymbol, height: theme.sizes.placeholderSymbol)
                        .foregroundStyle(theme.colors.textDisabled)
                        .accessibilityHidden(true)
                }
            Text(MyText.guest)
                .manyakTextStyle(theme.typography.titleMediumStrong)
                .foregroundStyle(theme.colors.text)
        }
    }
}

/// 닉네임 바로 뒤 4pt에 꺾쇠를 붙입니다. 긴 닉네임은 말줄임하고 꺾쇠는 남깁니다.
private struct MyNicknameRow: View {
    @Environment(\.manyakTheme) private var theme

    let nickname: String

    var body: some View {
        HStack(spacing: theme.spacing.inline) {
            Text(nickname)
                .manyakTextStyle(theme.typography.titleMediumStrong)
                .foregroundStyle(theme.colors.text)
                .lineLimit(1)
                .truncationMode(.tail)
            Image(ManyakIcon.chevronRight)
                .resizable()
                .renderingMode(.template)
                .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.titleMediumStrong)
                .foregroundStyle(theme.colors.textSubtlest)
                .layoutPriority(1)
        }
    }
}

/// 인라인 썸네일을 먼저 깔고 원본을 받으면 덮습니다. 둘 다 없으면 빈 원입니다.
struct MyProfileAvatar: View {
    @Environment(\.manyakTheme) private var theme

    let profile: MemberProfile?
    var side: CGFloat?

    var body: some View {
        let side = side ?? theme.sizes.profileAvatar
        ZStack {
            // 묶음 목록 바탕(surfaceGrouped) 위에서도 빈 원이 보이게 묶음 행 색으로 칠합니다.
            theme.colors.surfaceGroupedRow
            if let data = profile?.profileThumbnail, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            }
            if let url = profile?.profileImageURL {
                ManyakRemoteImage(url: url)
            }
        }
        .frame(width: side, height: side)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

/// 연동된 제공자는 실선 칩, 아직 아닌 제공자는 같은 모양의 점선 버튼입니다. 둘 다 연동하면 버튼이 사라집니다.
/// 큰 글자에서 한 줄에 들어가지 않으면 다음 줄로 넘깁니다.
private struct MyLinkedAccountRow: View {
    @Environment(\.manyakTheme) private var theme

    let linked: [AuthProvider]
    let onLink: (AuthProvider) -> Void

    var body: some View {
        MyChipFlow(spacing: theme.spacing.inline) {
            ForEach(linked, id: \.self) { provider in
                MyProviderChip(provider: provider, label: MyText.providerName(provider))
                    .overlay {
                        Capsule().strokeBorder(theme.colors.border, lineWidth: theme.sizes.borderWidth)
                    }
                    // 연동된 칩은 누를 수 없는 표시라 아래 층의 프로필 행 버튼이 그 자리의 탭을 받게 합니다.
                    .allowsHitTesting(false)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(MyText.providerName(provider))
            }
            ForEach(AuthProvider.allCases.filter { !linked.contains($0) }, id: \.self) { provider in
                Button {
                    onLink(provider)
                } label: {
                    MyProviderChip(provider: provider, label: MyText.linkButton(provider))
                        .overlay {
                            // 점선은 잉크가 절반만 닿아 실선 칩 옆에서 같은 색으로는 연하게 읽혀 한 단계 진한 색을 씁니다.
                            Capsule()
                                .inset(by: theme.sizes.borderWidth / 2)
                                .stroke(
                                    theme.colors.borderStrong,
                                    style: StrokeStyle(
                                        lineWidth: theme.sizes.borderWidth,
                                        dash: [theme.sizes.accountChipDash, theme.sizes.accountChipDash]
                                    )
                                )
                        }
                }
                .buttonStyle(.manyakPressable(Capsule()))
                .accessibilityLabel(MyText.linkButton(provider))
            }
        }
    }
}

private struct MyProviderChip: View {
    @Environment(\.manyakTheme) private var theme

    let provider: AuthProvider
    let label: String

    var body: some View {
        HStack(spacing: theme.spacing.dense) {
            logo
                .manyakIconFrame(theme.sizes.iconTiny, scaledLike: theme.typography.labelSmall)
            Text(label)
                .manyakTextStyle(theme.typography.labelSmall)
                .foregroundStyle(theme.colors.textSubtle)
                // 접근성 크기에서 커진 로고 옆 "연동하기"가 말줄임으로 사라지지 않게 줄을 바꿉니다.
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, theme.spacing.compact)
        .padding(.vertical, theme.spacing.hairline)
        .frame(minHeight: theme.sizes.accountChip)
    }

    /// Google은 공식 색을 그대로 두고 카카오와 Apple은 이 칩 안에서만 컨테이너 없이 글자색 한 가지로 칠합니다.
    /// Apple 로고는 로그인 버튼과 같은 그림이며 세로로 길어 칸 안에 비율대로 맞춥니다.
    @ViewBuilder private var logo: some View {
        switch provider {
        case .google:
            Image(ManyakIcon.logoGoogle)
                .resizable()
        case .kakao:
            Image(ManyakIcon.logoKakao)
                .resizable()
                .renderingMode(.template)
                .foregroundStyle(theme.colors.text)
        case .apple:
            Image(ManyakIcon.logoApple)
                .resizable()
                .scaledToFit()
                .foregroundStyle(theme.colors.text)
        }
    }
}

/// 받아 둔 프로필이 없는 첫 조회 중입니다. 닉네임 줄과 칩은 실제 부품의 크기로 그려 불러온 뒤 같은 자리에 놓입니다.
/// 회원은 가입한 계정 하나가 늘 연동돼 있어 첫 칩은 연동된 칩, 나머지는 연동 버튼의 폭입니다.
private struct MyProfileHeaderLoading: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        HStack(spacing: theme.spacing.gutter) {
            MyProfileAvatar(profile: nil)
            ManyakSkeleton {
                VStack(alignment: .leading, spacing: theme.spacing.inline) {
                    Text(verbatim: "닉네임 자리")
                        .manyakTextStyle(theme.typography.titleMediumStrong)
                        .lineLimit(1)
                    MyChipFlow(spacing: theme.spacing.inline) {
                        ForEach(AuthProvider.allCases, id: \.self) { provider in
                            let label =
                                provider == AuthProvider.allCases.first
                                ? MyText.providerName(provider) : MyText.linkButton(provider)
                            MyProviderChip(provider: provider, label: label)
                                .manyakSkeletonShape(Capsule())
                        }
                    }
                }
                .manyakSkeletonPlaceholder()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, theme.spacing.compact)
    }
}

/// 받아 둔 프로필 없이 조회가 실패했습니다. 프로필 영역 안에서 안내와 다시 시도를 둡니다.
private struct MyProfileHeaderFailed: View {
    @Environment(\.manyakTheme) private var theme

    let onRetry: () -> Void

    var body: some View {
        HStack(spacing: theme.spacing.gutter) {
            MyProfileAvatar(profile: nil)
            VStack(alignment: .leading, spacing: 0) {
                Text(MyText.profileLoadFailed)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textSubtle)
                ManyakTextButton(MyText.retry, tone: .brand, action: onRetry)
                    .padding(.horizontal, -theme.spacing.component)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, theme.spacing.compact)
    }
}

/// 칩을 왼쪽부터 늘어놓고 줄에 들어가지 않으면 다음 줄로 넘깁니다.
private struct MyChipFlow: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(
            width: frames.map(\.maxX).max() ?? 0,
            height: frames.map(\.maxY).max() ?? 0
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, arrange(subviews, width: bounds.width)) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + size.width > width {
                x = 0
                y += lineHeight + spacing
                lineHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
        return frames
    }
}
