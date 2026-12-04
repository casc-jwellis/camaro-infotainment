import 'package:flutter/material.dart';

import '../services/hmi.dart';
import '../services/phone.dart';
import '../theme.dart';
import '../widgets/common.dart';

class PhonePage extends StatefulWidget {
  const PhonePage({super.key});

  @override
  State<PhonePage> createState() => _PhonePageState();
}

class _PhonePageState extends State<PhonePage> {
  bool _showFavorites = false;
  String _number = '';

  static const _keys = [
    ('1', ''),
    ('2', 'ABC'),
    ('3', 'DEF'),
    ('4', 'GHI'),
    ('5', 'JKL'),
    ('6', 'MNO'),
    ('7', 'PQRS'),
    ('8', 'TUV'),
    ('9', 'WXYZ'),
    ('*', ''),
    ('0', '+'),
    ('#', ''),
  ];

  @override
  Widget build(BuildContext context) {
    final phone = Hmi.of(context).phone;
    final accent = Theme.of(context).colorScheme.primary;
    return ListenableBuilder(
      listenable: phone,
      builder: (context, _) {
        if (!phone.connected) {
          return Panel(
            child: Center(
              child: Text(
                phone.unavailableReason ?? 'No phone connected.\nPair one in Settings → Bluetooth.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 22, color: HmiColors.textDim),
              ),
            ),
          );
        }
        final inCall = phone.state != CallState.idle;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 9,
              child: Panel(
                padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 56,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: _Tab(
                              label: 'Recents',
                              selected: !_showFavorites,
                              onTap: () => setState(() => _showFavorites = false),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _Tab(
                              label: 'Favorites',
                              selected: _showFavorites,
                              onTap: () => setState(() => _showFavorites = true),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: _showFavorites
                          ? ListView(
                              children: [
                                if (phone.favorites.isEmpty)
                                  const Padding(
                                    padding: EdgeInsets.all(24),
                                    child: Text(
                                      'Contacts from your phone are coming in a later update.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(fontSize: 17, color: HmiColors.textDim),
                                    ),
                                  ),
                                for (final c in phone.favorites)
                                  _ContactRow(
                                    title: c.name,
                                    subtitle: c.number,
                                    icon: Icons.star_rounded,
                                    iconColor: accent,
                                    onTap: () => phone.dial(c),
                                  ),
                              ],
                            )
                          : ListView(
                              children: [
                                if (phone.recents.isEmpty)
                                  const Padding(
                                    padding: EdgeInsets.all(24),
                                    child: Text(
                                      'No calls yet.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(fontSize: 17, color: HmiColors.textDim),
                                    ),
                                  ),
                                for (final r in phone.recents)
                                  _ContactRow(
                                    title: r.contact.name,
                                    subtitle: _ago(r.when),
                                    icon: switch (r.direction) {
                                      CallDirection.incoming => Icons.call_received_rounded,
                                      CallDirection.outgoing => Icons.call_made_rounded,
                                      CallDirection.missed => Icons.call_missed_rounded,
                                    },
                                    iconColor: r.direction == CallDirection.missed
                                        ? HmiColors.danger
                                        : HmiColors.textDim,
                                    titleColor: r.direction == CallDirection.missed ? HmiColors.danger : null,
                                    onTap: () => phone.dial(r.contact),
                                  ),
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 11,
              child: Panel(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    SizedBox(
                      height: 56,
                      child: Row(
                        children: [
                          const SizedBox(width: 56),
                          Expanded(
                            child: Text(
                              _number.isEmpty ? (inCall ? 'Keypad' : 'Enter number') : _number,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.w600,
                                color: _number.isEmpty ? HmiColors.textDim : HmiColors.text,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 56,
                            child: _number.isEmpty
                                ? null
                                : IconButton(
                                    iconSize: 30,
                                    icon: const Icon(Icons.backspace_outlined),
                                    onPressed: () =>
                                        setState(() => _number = _number.substring(0, _number.length - 1)),
                                  ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: GridView.count(
                        crossAxisCount: 3,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 2.4,
                        physics: const NeverScrollableScrollPhysics(),
                        children: [
                          for (final (digit, letters) in _keys)
                            _Key(
                              digit: digit,
                              letters: letters,
                              onTap: () {
                                setState(() => _number += digit);
                                if (inCall) phone.sendDtmf(digit);
                              },
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      height: 64,
                      child: inCall
                          ? FilledButton.icon(
                              style: FilledButton.styleFrom(backgroundColor: HmiColors.danger),
                              onPressed: phone.hangUp,
                              icon: const Icon(Icons.call_end_rounded, size: 30, color: Colors.white),
                              label: const Text(
                                'Hang up',
                                style: TextStyle(fontSize: 20, color: Colors.white),
                              ),
                            )
                          : FilledButton.icon(
                              style: FilledButton.styleFrom(backgroundColor: HmiColors.ok),
                              onPressed: _number.isEmpty ? null : () => phone.dial(Contact(_number, _number)),
                              icon: const Icon(Icons.call_rounded, size: 30, color: Colors.white),
                              label: const Text('Call', style: TextStyle(fontSize: 20, color: Colors.white)),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'Just now';
    if (d.inMinutes < 60) return '${d.inMinutes} min ago';
    if (d.inHours < 24) return '${d.inHours} h ago';
    if (d.inDays == 1) return 'Yesterday';
    return '${d.inDays} days ago';
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Material(
      color: selected ? accent.withValues(alpha: 0.2) : HmiColors.surfaceHi,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: selected ? accent : HmiColors.text,
            ),
          ),
        ),
      ),
    );
  }
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconColor,
    required this.onTap,
    this.titleColor,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconColor;
  final Color? titleColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(12),
    onTap: onTap,
    child: SizedBox(
      height: 68,
      child: Row(
        children: [
          const SizedBox(width: 12),
          Icon(icon, color: iconColor, size: 26),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600, color: titleColor),
                ),
                Text(subtitle, style: const TextStyle(fontSize: 14, color: HmiColors.textDim)),
              ],
            ),
          ),
          const Icon(Icons.call_rounded, color: HmiColors.ok, size: 26),
          const SizedBox(width: 12),
        ],
      ),
    ),
  );
}

class _Key extends StatelessWidget {
  const _Key({required this.digit, required this.letters, required this.onTap});
  final String digit;
  final String letters;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: HmiColors.surfaceHi,
    borderRadius: BorderRadius.circular(14),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(digit, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w600)),
          if (letters.isNotEmpty) ...[
            const SizedBox(width: 8),
            Text(letters, style: const TextStyle(fontSize: 12, color: HmiColors.textDim, letterSpacing: 1)),
          ],
        ],
      ),
    ),
  );
}
