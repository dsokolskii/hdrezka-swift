import SwiftUI

struct ProfileAvatarView: View {
    let userProfile: RezkaUserProfile?
    let size: CGFloat

    var body: some View {
        if let avatarURL = userProfile?.avatarURL {
            CacheAsyncImage(
                url: avatarURL,
                targetSize: CGSize(width: size * 2, height: size * 2),
                requestHeaders: [ApiConstants.userAgentKey: ApiConstants.userAgent]
            ) { phase in
                switch phase {
                case .success(let image):
                    platformImageView(image)
                        .resizable()
                        .scaledToFill()
                default:
                    fallbackProfileAvatar
                }
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
        } else {
            fallbackProfileAvatar
        }
    }

    private var fallbackProfileAvatar: some View {
        Image(systemName: "person.fill")
            .font(.system(size: size * 0.62, weight: .semibold))
            .foregroundStyle(.primary)
            .frame(width: size, height: size)
    }
}

struct ProfileIdentityView: View {
    let userProfile: RezkaUserProfile?
    let fallbackDisplayName: String
    let showsAvatar: Bool
    let avatarImageSize: CGFloat
    let avatarSlotSize: CGFloat

    init(
        userProfile: RezkaUserProfile?,
        fallbackDisplayName: String,
        showsAvatar: Bool = true,
        avatarImageSize: CGFloat = 40,
        avatarSlotSize: CGFloat = 56
    ) {
        self.userProfile = userProfile
        self.fallbackDisplayName = fallbackDisplayName
        self.showsAvatar = showsAvatar
        self.avatarImageSize = avatarImageSize
        self.avatarSlotSize = avatarSlotSize
    }

    var body: some View {
        HStack(spacing: 14) {
            Group {
                if showsAvatar {
                    ProfileAvatarView(userProfile: userProfile, size: avatarImageSize)
                } else {
                    Color.clear
                }
            }
            .frame(width: avatarSlotSize, height: avatarSlotSize)

            Text(displayName)
                .font(.headline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.68)
        }
    }

    private var displayName: String {
        let normalizedName = userProfile?.displayName
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if normalizedName.isEmpty || normalizedName == "Профиль" {
            return fallbackDisplayName
        }

        return normalizedName
    }
}
