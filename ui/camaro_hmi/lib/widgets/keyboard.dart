import 'package:flutter/material.dart';

import '../theme.dart';

/// An on-screen keyboard for searching: numbers, letters in ABC order (like the phone's contact
/// search), comma, space and delete. Big keys for using it in the car.
class SearchKeyboard extends StatelessWidget {
  const SearchKeyboard({super.key, required this.onKey, required this.onDelete, this.empty = true});

  /// A key was pressed: one character (lower case), ' ' or ','.
  final ValueChanged<String> onKey;
  final VoidCallback onDelete;

  /// Nothing typed yet: space, comma and delete do nothing.
  final bool empty;

  static const _rows = ['1234567890', 'ABCDEFG', 'HIJKLMN', 'OPQRSTU', 'VWXYZ'];

  @override
  Widget build(BuildContext context) {
    Widget row(List<Widget> keys) => Expanded(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, k) in keys.indexed) ...[if (i > 0) const SizedBox(width: 6), k],
        ],
      ),
    );
    return Column(
      children: [
        for (final (i, keys) in _rows.indexed) ...[
          if (i > 0) const SizedBox(height: 6),
          row([
            for (final k in keys.split(''))
              Expanded(
                child: KeyCap(label: k, onTap: () => onKey(k.toLowerCase())),
              ),
            if (i == _rows.length - 1) ...[
              Expanded(child: KeyCap(label: ',', onTap: empty ? null : () => onKey(','))),
              Expanded(
                child: KeyCap(icon: Icons.backspace_outlined, tooltip: 'Delete', onTap: empty ? null : onDelete),
              ),
            ],
          ]),
        ],
        const SizedBox(height: 6),
        row([
          Expanded(child: KeyCap(label: 'Space', onTap: empty ? null : () => onKey(' '))),
        ]),
      ],
    );
  }
}

/// One key.
class KeyCap extends StatelessWidget {
  const KeyCap({super.key, this.label, this.icon, this.tooltip, required this.onTap});
  final String? label;
  final IconData? icon;
  final String? tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = onTap == null ? HmiColors.textDim : HmiColors.text;
    final key = Material(
      color: HmiColors.surfaceHi,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Center(
          child: icon != null
              ? Icon(icon, size: 26, color: fg)
              : Text(
                  label!,
                  style: TextStyle(fontSize: label!.length == 1 ? 24 : 18, fontWeight: FontWeight.w600, color: fg),
                ),
        ),
      ),
    );
    return tooltip == null ? key : Tooltip(message: tooltip!, child: key);
  }
}
