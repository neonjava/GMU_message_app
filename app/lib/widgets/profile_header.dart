import 'package:flutter/material.dart';
import 'package:gmu_protocol/gmu_protocol.dart';

import '../theme/app_theme.dart';
import '../theme/palettes.dart';
import 'avatar.dart';
import 'motion.dart';

/// A person at a glance. Also the live preview while filling in a profile, so
/// empty fields show what will appear there.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader(this.user, {super.key, this.isOnline, this.heroId});

  final User user;
  final bool? isOnline;
  final String? heroId;

  @override
  Widget build(BuildContext context) {
    final hasName = user.displayName.trim().isNotEmpty;
    final soft = context.palette.inkSoft;
    return Column(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              if (!context.palette.isDark)
                BoxShadow(
                  color: avatarColours[user.colour % avatarColours.length].$1
                      .withValues(alpha: 0.45),
                  blurRadius: 36,
                  offset: const Offset(0, 12),
                ),
            ],
          ),
          child: AvatarHero(
            id: heroId,
            child: PersonAvatar(user, size: 108, isOnline: isOnline),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          user.isDeleted
              ? 'Deleted account'
              : hasName
              ? user.displayName.trim()
              : 'Your name',
          textAlign: TextAlign.center,
          style: context.text.headlineMedium?.copyWith(
            fontSize: 28,
            color: hasName || user.isDeleted ? null : soft,
          ),
        ),
        if (!user.isDeleted) ...[
          const SizedBox(height: 2),
          Text(
            '@${user.username.isEmpty ? 'username' : user.username}',
            style: context.text.bodyMedium?.copyWith(color: soft),
          ),
          if (user.headline.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              user.headline.trim(),
              textAlign: TextAlign.center,
              style: context.text.titleMedium,
            ),
          ],
          if (user.about.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              user.about,
              textAlign: TextAlign.center,
              style: context.text.bodyMedium,
            ),
          ],
        ],
      ],
    );
  }
}
