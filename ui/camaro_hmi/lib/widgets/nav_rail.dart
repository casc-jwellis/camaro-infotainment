import 'package:flutter/material.dart';

import '../services/app_state.dart';
import '../services/hmi.dart';
import '../theme.dart';

class NavRail extends StatelessWidget {
  const NavRail({super.key});

  static const _items = [
    (HmiPage.home, Icons.home_rounded, 'Home'),
    (HmiPage.media, Icons.music_note_rounded, 'Media'),
    (HmiPage.phone, Icons.phone_rounded, 'Phone'),
    (HmiPage.vehicle, Icons.speed_rounded, 'Vehicle'),
    (HmiPage.camera, Icons.videocam_rounded, 'Camera'),
    (HmiPage.settings, Icons.settings_rounded, 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    final app = Hmi.of(context).app;
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      width: 96,
      color: HmiColors.surface,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ListenableBuilder(
        listenable: app,
        builder: (context, _) => Column(
          children: [
            for (final (page, icon, label) in _items)
              Expanded(
                child: _NavItem(
                  icon: icon,
                  label: label,
                  selected: app.page == page,
                  accent: accent,
                  onTap: () => app.go(page),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? accent : HmiColors.textDim;
    return InkWell(
      onTap: onTap,
      child: Stack(
        children: [
          if (selected)
            Positioned(
              left: 0,
              top: 14,
              bottom: 14,
              child: Container(
                width: 4,
                decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(2)),
              ),
            ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: fg, size: 32),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: TextStyle(
                    color: fg,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
