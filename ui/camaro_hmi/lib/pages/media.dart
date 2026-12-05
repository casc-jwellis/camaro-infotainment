import 'package:flutter/material.dart';

import '../services/app_state.dart';
import '../services/hmi.dart';
import '../services/media.dart';
import '../theme.dart';
import '../widgets/common.dart';

class MediaPage extends StatelessWidget {
  const MediaPage({super.key});

  @override
  Widget build(BuildContext context) {
    final media = Hmi.of(context).media;
    return ListenableBuilder(
      listenable: media,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 64,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (s, icon, label) in const [
                  (MediaSource.bluetooth, Icons.bluetooth_audio_rounded, 'Phone'),
                  (MediaSource.library, Icons.library_music_rounded, 'Library'),
                  (MediaSource.video, Icons.movie_rounded, 'Video'),
                ]) ...[
                  Expanded(
                    child: _SourceTab(
                      icon: icon,
                      label: label,
                      selected: media.source == s,
                      onTap: () => media.setSource(s),
                    ),
                  ),
                  if (s != MediaSource.video) const SizedBox(width: 12),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 11,
                  child: media.source == MediaSource.video ? const _VideoPanel() : const NowPlayingCard(),
                ),
                const SizedBox(width: 12),
                const Expanded(flex: 9, child: _QueueList()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SourceTab extends StatelessWidget {
  const _SourceTab({required this.icon, required this.label, required this.selected, required this.onTap});
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final fg = selected ? Theme.of(context).colorScheme.onPrimary : HmiColors.text;
    return Material(
      color: selected ? accent : HmiColors.surface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: fg),
            const SizedBox(width: 10),
            Text(
              label,
              style: TextStyle(color: fg, fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

/// Album art, title, progress and transport controls. Used on Home (compact) and Media.
class NowPlayingCard extends StatelessWidget {
  const NowPlayingCard({super.key, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final hmi = Hmi.of(context);
    final media = hmi.media;
    final accent = Theme.of(context).colorScheme.primary;
    return Panel(
      padding: const EdgeInsets.all(20),
      onTap: compact ? () => hmi.app.go(HmiPage.media) : null,
      child: ListenableBuilder(
        listenable: media,
        builder: (context, _) {
          final t = media.current;
          if (t == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    media.source == MediaSource.bluetooth ? Icons.bluetooth_rounded : Icons.music_off_rounded,
                    size: 48,
                    color: HmiColors.textDim,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    media.statusMessage ?? 'Nothing playing',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: HmiColors.textDim, fontSize: 20),
                  ),
                ],
              ),
            );
          }
          final sourceLabel = switch (media.source) {
            MediaSource.bluetooth => '${media.btDeviceName ?? 'Phone'} · Bluetooth',
            MediaSource.library => 'Library',
            MediaSource.video => 'Video',
          };
          final info = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                sourceLabel.toUpperCase(),
                style: TextStyle(color: accent, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.2),
              ),
              const SizedBox(height: 4),
              Text(
                t.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: compact ? 24 : 30, fontWeight: FontWeight.w700),
              ),
              Text(
                '${t.artist} — ${t.album}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: compact ? 16 : 19, color: HmiColors.textDim),
              ),
            ],
          );
          final progress = _Progress(
            position: media.position,
            length: t.length,
            onSeek: media.canSeek ? media.seek : null,
          );
          final controls = Row(
            mainAxisAlignment: compact ? MainAxisAlignment.start : MainAxisAlignment.center,
            children: [
              RoundButton(icon: Icons.skip_previous_rounded, size: compact ? 60 : 72, onTap: media.previous),
              SizedBox(width: compact ? 12 : 24),
              RoundButton(
                icon: media.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: compact ? 68 : 88,
                color: accent,
                foreground: Theme.of(context).colorScheme.onPrimary,
                onTap: media.playPause,
              ),
              SizedBox(width: compact ? 12 : 24),
              RoundButton(icon: Icons.skip_next_rounded, size: compact ? 60 : 72, onTap: media.next),
            ],
          );
          if (compact) {
            return Row(
              children: [
                ArtTile(seed: t.album, size: 150),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [info, progress, controls],
                  ),
                ),
              ],
            );
          }
          return Column(
            children: [
              Expanded(
                child: Row(
                  children: [
                    ArtTile(seed: t.album, size: 190),
                    const SizedBox(width: 24),
                    Expanded(child: info),
                  ],
                ),
              ),
              progress,
              const SizedBox(height: 12),
              controls,
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.volume_down_rounded, color: HmiColors.textDim),
                  Expanded(
                    child: Slider(
                      value: media.volume.clamp(0.0, 1.0),
                      onChanged: media.hasVolume
                          ? (v) {
                              Hmi.of(context).volumes.userAdjusted();
                              media.setVolume(v);
                            }
                          : null,
                    ),
                  ),
                  const Icon(Icons.volume_up_rounded, color: HmiColors.textDim),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.position, required this.length, required this.onSeek});
  final Duration position;
  final Duration length;
  final ValueChanged<Duration>? onSeek; // null: progress only (Bluetooth can't seek)

  @override
  Widget build(BuildContext context) {
    final known = length.inMilliseconds > 0;
    final frac = known ? position.inMilliseconds / length.inMilliseconds : 0.0;
    return Column(
      children: [
        IgnorePointer(
          ignoring: onSeek == null,
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 6,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
              overlayShape: SliderComponentShape.noOverlay,
            ),
            child: Slider(
              value: frac.clamp(0.0, 1.0),
              onChanged: (v) => onSeek?.call(Duration(milliseconds: (v * length.inMilliseconds).round())),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Text(fmtDuration(position), style: const TextStyle(color: HmiColors.textDim, fontSize: 14)),
            const Spacer(),
            if (known)
              Text(
                '-${fmtDuration(length - position)}',
                style: const TextStyle(color: HmiColors.textDim, fontSize: 14),
              ),
          ],
        ),
      ],
    );
  }
}

class _QueueList extends StatelessWidget {
  const _QueueList();

  @override
  Widget build(BuildContext context) {
    final media = Hmi.of(context).media;
    final accent = Theme.of(context).colorScheme.primary;
    final title = switch (media.source) {
      MediaSource.bluetooth => 'Phone',
      MediaSource.library => 'Music on the car',
      MediaSource.video => 'Videos on the car',
    };
    return Panel(
      padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(padding: const EdgeInsets.only(left: 12), child: SectionTitle(title)),
          Expanded(
            child: media.queue.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        media.source == MediaSource.bluetooth
                            ? 'Playing from ${media.btDeviceName ?? 'your phone'}.\n'
                                  'Pick songs and playlists on the phone.'
                            : 'Nothing here yet.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 17, color: HmiColors.textDim),
                      ),
                    ),
                  )
                : ListView.builder(
                    itemCount: media.queue.length,
                    itemBuilder: (context, i) {
                      final t = media.queue[i];
                      final current = i == media.index;
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => media.select(i),
                        child: Container(
                          height: 68,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: current ? accent.withValues(alpha: 0.14) : null,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              ArtTile(
                                seed: t.album,
                                size: 48,
                                icon: media.source == MediaSource.video ? Icons.movie_rounded : Icons.music_note,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      t.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w600,
                                        color: current ? accent : HmiColors.text,
                                      ),
                                    ),
                                    Text(
                                      t.artist,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 14, color: HmiColors.textDim),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                fmtDuration(t.length),
                                style: const TextStyle(fontSize: 14, color: HmiColors.textDim),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Video area. Real playback is GStreamer in the AGL build; video is blocked while moving.
class _VideoPanel extends StatelessWidget {
  const _VideoPanel();

  @override
  Widget build(BuildContext context) {
    final hmi = Hmi.of(context);
    final media = hmi.media;
    final t = media.current;
    return Panel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: ListenableBuilder(
                listenable: hmi.vehicle,
                builder: (context, _) {
                  final moving = hmi.vehicle.speedMph > 3;
                  return Container(
                    color: Colors.black,
                    alignment: Alignment.center,
                    child: moving
                        ? const Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.do_not_disturb_on_rounded, size: 48, color: HmiColors.warn),
                              SizedBox(height: 8),
                              Text(
                                'Video is paused while driving',
                                style: TextStyle(fontSize: 18, color: HmiColors.textDim),
                              ),
                            ],
                          )
                        : Icon(
                            media.playing ? Icons.pause_circle_rounded : Icons.play_circle_rounded,
                            size: 88,
                            color: Colors.white.withValues(alpha: 0.8),
                          ),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(t?.title ?? '', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          Text(
            t == null ? '' : '${t.artist} · ${fmtDuration(t.length)}',
            style: const TextStyle(fontSize: 15, color: HmiColors.textDim),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              RoundButton(
                icon: Icons.replay_10_rounded,
                size: 60,
                onTap: () => media.seek(media.position - const Duration(seconds: 10)),
              ),
              const SizedBox(width: 20),
              RoundButton(
                icon: media.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: 72,
                color: Theme.of(context).colorScheme.primary,
                foreground: Theme.of(context).colorScheme.onPrimary,
                onTap: media.playPause,
              ),
              const SizedBox(width: 20),
              RoundButton(
                icon: Icons.forward_10_rounded,
                size: 60,
                onTap: () => media.seek(media.position + const Duration(seconds: 10)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
