import 'package:flutter/material.dart';

import '../services/contact_search.dart';
import '../services/hmi.dart';
import '../services/phone.dart';
import '../theme.dart';
import '../widgets/common.dart';

class PhonePage extends StatefulWidget {
  const PhonePage({super.key});

  @override
  State<PhonePage> createState() => _PhonePageState();
}

enum _List { recents, favorites, contacts }

class _PhonePageState extends State<PhonePage> {
  _List _list = _List.recents;
  String _number = '';
  String _query = '';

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
                          for (final (i, (l, label)) in const [
                            (_List.recents, 'Recents'),
                            (_List.favorites, 'Favorites'),
                            (_List.contacts, 'Contacts'),
                          ].indexed) ...[
                            if (i > 0) const SizedBox(width: 8),
                            Expanded(
                              child: _Tab(label: label, selected: _list == l, onTap: () => setState(() => _list = l)),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: switch (_list) {
                        _List.recents => _recents(phone),
                        _List.favorites => _favorites(phone, accent),
                        _List.contacts => _contacts(phone),
                      },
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
                // Contacts tab: a letter keyboard to search (the dial pad stays during a call for tones).
                child: _list == _List.contacts && !inCall
                    ? _searchPad()
                    : Column(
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
                                    label: const Text('Hang up', style: TextStyle(fontSize: 20, color: Colors.white)),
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

  static Widget _empty(String text) => Padding(
    padding: const EdgeInsets.all(24),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 17, color: HmiColors.textDim),
    ),
  );

  static String _numberLine(Contact c) => c.label == null ? c.number : '${c.label} · ${c.number}';

  Widget _recents(PhoneService phone) {
    final callers = recentCallers(phone.recents);
    if (callers.isEmpty) return ListView(children: [_empty('No calls yet.')]);
    return ListView.builder(
      key: const PageStorageKey('recents'),
      itemCount: callers.length,
      itemBuilder: (context, i) {
        final (:last, :count) = callers[i];
        final r = last;
        final missed = r.direction == CallDirection.missed;
        return _ContactRow(
          title: count > 1 ? '${r.contact.name} ($count)' : r.contact.name,
          subtitle: r.contact.label == null ? _ago(r.when) : '${r.contact.label} · ${_ago(r.when)}',
          icon: switch (r.direction) {
            CallDirection.incoming => Icons.call_received_rounded,
            CallDirection.outgoing => Icons.call_made_rounded,
            CallDirection.missed => Icons.call_missed_rounded,
          },
          iconColor: missed ? HmiColors.danger : HmiColors.textDim,
          titleColor: missed ? HmiColors.danger : null,
          onTap: () => phone.dial(r.contact),
        );
      },
    );
  }

  Widget _favorites(PhoneService phone, Color accent) {
    final favs = phone.favorites;
    if (favs.isEmpty) {
      return ListView(children: [_empty(phone.contactsStatus ?? 'Your starred and most called contacts show here.')]);
    }
    return ListView(
      children: [
        for (final c in favs)
          _ContactRow(
            title: c.name,
            subtitle: _numberLine(c),
            icon: Icons.star_rounded,
            iconColor: accent,
            onTap: () => phone.dial(c),
          ),
      ],
    );
  }

  Widget _contacts(PhoneService phone) {
    if (phone.contacts.isEmpty) {
      return ListView(children: [_empty(phone.contactsStatus ?? 'No contacts on the phone.')]);
    }
    final contacts = searchContacts(phone.contacts, _query);
    if (contacts.isEmpty) return ListView(children: [_empty('No contacts match "$_query".')]);
    return Scrollbar(
      child: ListView.builder(
        key: PageStorageKey('contacts:$_query'),
        itemCount: contacts.length,
        itemExtent: 68,
        itemBuilder: (context, i) {
          final c = contacts[i];
          final first = i == 0 || contacts[i - 1].name != c.name;
          return _ContactRow(
            title: first ? c.name : '',
            subtitle: _numberLine(c),
            icon: Icons.person_rounded,
            iconColor: first ? HmiColors.textDim : Colors.transparent,
            onTap: () => phone.dial(c),
          );
        },
      ),
    );
  }

  static const _letterRows = ['ABCDEF', 'GHIJKL', 'MNOPQR', 'STUVWX'];

  Widget _searchPad() {
    void type(String s) => setState(() => _query += s);
    Widget row(List<Widget> keys) => Expanded(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, k) in keys.indexed) ...[if (i > 0) const SizedBox(width: 8), k],
        ],
      ),
    );
    return Column(
      children: [
        SizedBox(
          height: 56,
          child: Row(
            children: [
              const SizedBox(width: 8),
              const Icon(Icons.search_rounded, size: 30, color: HmiColors.textDim),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _query.isEmpty ? 'Search contacts' : _query,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w600,
                    color: _query.isEmpty ? HmiColors.textDim : HmiColors.text,
                  ),
                ),
              ),
              SizedBox(
                width: 56,
                child: _query.isEmpty
                    ? null
                    : IconButton(
                        iconSize: 30,
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => setState(() => _query = ''),
                      ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Column(
            children: [
              for (final letters in _letterRows) ...[
                row([
                  for (final l in letters.split(''))
                    Expanded(
                      child: _TextKey(label: l, onTap: () => type(l.toLowerCase())),
                    ),
                ]),
                const SizedBox(height: 8),
              ],
              row([
                Expanded(
                  child: _TextKey(label: 'Y', onTap: () => type('y')),
                ),
                Expanded(
                  child: _TextKey(label: 'Z', onTap: () => type('z')),
                ),
                Expanded(
                  flex: 2,
                  child: _TextKey(label: 'Space', onTap: _query.isEmpty ? null : () => type(' ')),
                ),
                Expanded(
                  flex: 2,
                  child: _TextKey(
                    icon: Icons.backspace_outlined,
                    tooltip: 'Delete',
                    onTap: _query.isEmpty
                        ? null
                        : () => setState(() => _query = _query.substring(0, _query.length - 1)),
                  ),
                ),
              ]),
            ],
          ),
        ),
      ],
    );
  }

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'Just now';
    if (d.inMinutes < 60) return '${d.inMinutes} min ago';
    if (d.inHours < 24) return '${d.inHours} h ago';
    if (d.inDays == 1) return 'Yesterday';
    if (d.inDays < 7) return '${d.inDays} days ago';
    return fmtDate(t);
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
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: selected ? accent : HmiColors.text),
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

class _TextKey extends StatelessWidget {
  const _TextKey({this.label, this.icon, this.tooltip, required this.onTap});
  final String? label;
  final IconData? icon;
  final String? tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final key = Material(
      color: HmiColors.surfaceHi,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Center(
          child: icon != null
              ? Icon(icon, size: 28, color: onTap == null ? HmiColors.textDim : HmiColors.text)
              : Text(
                  label!,
                  style: TextStyle(
                    fontSize: label!.length == 1 ? 26 : 18,
                    fontWeight: FontWeight.w600,
                    color: onTap == null ? HmiColors.textDim : HmiColors.text,
                  ),
                ),
        ),
      ),
    );
    return tooltip == null ? key : Tooltip(message: tooltip!, child: key);
  }
}
