import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:frankn/services/dashboard_controller.dart';
import 'package:frankn/utils/dc_msg_util.dart';
import 'package:frankn/widgets/player_selector_dialog.dart';

class MediaDeckCard extends StatefulWidget {
  final DashboardController controller;

  const MediaDeckCard({super.key, required this.controller});

  @override
  State<MediaDeckCard> createState() => _MediaDeckCardState();
}

class _MediaDeckCardState extends State<MediaDeckCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _waveController;

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    if (widget.controller.mediaIsPlaying) {
      _waveController.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant MediaDeckCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncWaveAnimation();
  }

  void _syncWaveAnimation() {
    if (widget.controller.mediaIsPlaying) {
      if (!_waveController.isAnimating) _waveController.repeat();
    } else {
      if (_waveController.isAnimating) _waveController.stop();
    }
  }

  @override
  void dispose() {
    _waveController.dispose();
    super.dispose();
  }

  String _formatDuration(double microseconds) {
    final duration = Duration(
      microseconds: microseconds.clamp(0, 1e12).toInt(),
    );
    final h = duration.inHours;
    final m = duration.inMinutes.remainder(60);
    final s = duration.inSeconds.remainder(60);
    String two(int n) => n.toString().padLeft(2, '0');
    return h > 0 ? '${two(h)}:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }

  Widget _buildAlbumArt(String? art) {
    if (art == null || art.isEmpty) {
      return Container(
        color: const Color(0xFF171923),
        child: const Icon(
          Icons.music_note_rounded,
          color: Colors.white24,
          size: 32,
        ),
      );
    }
    if (art.startsWith('http://') || art.startsWith('https://')) {
      return Image.network(
        art,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const Icon(
          Icons.music_note_rounded,
          color: Colors.white24,
          size: 32,
        ),
      );
    }
    if (art.startsWith('file://')) {
      return Image.file(
        File(art.replaceFirst('file://', '')),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const Icon(
          Icons.music_note_rounded,
          color: Colors.white24,
          size: 32,
        ),
      );
    }
    try {
      return Image.memory(
        base64Decode(art),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const Icon(
          Icons.music_note_rounded,
          color: Colors.white24,
          size: 32,
        ),
      );
    } catch (_) {
      return const Icon(
        Icons.music_note_rounded,
        color: Colors.white24,
        size: 32,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    _syncWaveAnimation();
    final c = widget.controller;
    final ambient = c.ambientColor;
    final maxLen = c.mediaLength > 0 ? c.mediaLength : 1.0;
    final clampedPos = c.mediaPosition.clamp(0.0, maxLen);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: const Color(0xFF0C0D12),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // Ambient glow bleeding from album art behind text and controls
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.0, -0.35),
                    radius: 0.85,
                    colors: [
                      ambient.withValues(alpha: c.mediaIsPlaying ? 0.34 : 0.16),
                      ambient.withValues(alpha: c.mediaIsPlaying ? 0.08 : 0.03),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.0, 0.72),
                    radius: 0.65,
                    colors: [
                      ambient.withValues(alpha: c.mediaIsPlaying ? 0.24 : 0.09),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Art + Metadata + top-right player selector
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 74,
                      height: 74,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: const Color(0xFF171923),
                        boxShadow: [
                          BoxShadow(
                            color: ambient.withValues(alpha: 0.28),
                            blurRadius: 18,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      foregroundDecoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: ambient.withValues(alpha: 0.45),
                          width: 1,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(1),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(13),
                          child: SizedBox.expand(
                            child: _buildAlbumArt(c.mediaArtData),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c.mediaTitle?.isNotEmpty == true
                                  ? c.mediaTitle!
                                  : 'No Media',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              c.mediaArtist?.isNotEmpty == true
                                  ? c.mediaArtist!
                                  : (c.mediaPlayerName ?? 'Idle'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.white.withValues(alpha: 0.62),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'Switch player',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      padding: EdgeInsets.zero,
                      onPressed: () =>
                          showPlayerSelectorDialog(context, c.client),
                      icon: Icon(
                        Icons.desktop_windows_outlined,
                        color: Colors.white.withValues(alpha: 0.72),
                        size: 20,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Scrubber + timestamps
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 4,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 6,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 12,
                    ),
                    activeTrackColor: const Color(0xFFEC4899),
                    inactiveTrackColor: Colors.white.withValues(alpha: 0.14),
                    thumbColor: const Color(0xFFF472B6),
                  ),
                  child: Slider(
                    value: clampedPos,
                    min: 0.0,
                    max: maxLen,
                    onChanged: c.onScrubChanged,
                    onChangeEnd: c.onScrubEnd,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _formatDuration(clampedPos),
                        style: TextStyle(
                          fontSize: 11,
                          fontFamily: 'JetBrainsMonoNerdFont',
                          color: Colors.white.withValues(alpha: 0.6),
                        ),
                      ),
                      Text(
                        _formatDuration(maxLen),
                        style: TextStyle(
                          fontSize: 11,
                          fontFamily: 'JetBrainsMonoNerdFont',
                          color: Colors.white.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),

                // Subtle simulated waveform bars
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: AnimatedBuilder(
                    animation: _waveController,
                    builder: (context, _) {
                      return CustomPaint(
                        size: const Size(116, 22),
                        painter: _WaveformPainter(
                          progress: _waveController.value,
                          isPlaying: c.mediaIsPlaying,
                          color: ambient,
                        ),
                      );
                    },
                  ),
                ),

                // Transport controls
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      tooltip: 'Replay 10s',
                      onPressed: () => c.seekRelative(-10),
                      icon: Icon(
                        Icons.replay_10_rounded,
                        color: Colors.white.withValues(alpha: 0.78),
                        size: 22,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Previous',
                      onPressed: () =>
                          c.client.sendDcMsg(const DcMsgPlayPreviousTrack()),
                      icon: const Icon(
                        Icons.skip_previous_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                    GestureDetector(
                      onTap: () =>
                          c.client.sendDcMsg(const DcMsgTogglePlayPause()),
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFFEC4899), Color(0xFFBE185D)],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(
                                0xFFEC4899,
                              ).withValues(alpha: 0.45),
                              blurRadius: 18,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                        child: Icon(
                          c.mediaIsPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 32,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Next',
                      onPressed: () =>
                          c.client.sendDcMsg(const DcMsgPlayNextTrack()),
                      icon: const Icon(
                        Icons.skip_next_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Forward 10s',
                      onPressed: () => c.seekRelative(10),
                      icon: Icon(
                        Icons.forward_10_rounded,
                        color: Colors.white.withValues(alpha: 0.78),
                        size: 22,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  final double progress;
  final bool isPlaying;
  final Color color;

  static const int _bars = 19;

  _WaveformPainter({
    required this.progress,
    required this.isPlaying,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = (_bars - 1) / 2.0;
    final step = size.width / _bars;
    final paint = Paint()
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;

    for (int i = 0; i < _bars; i++) {
      final dist = (i - center).abs() / center;
      final envelope = 1.0 - (dist * dist * 0.65);
      final wave = isPlaying
          ? (0.35 +
                0.65 * (0.5 + 0.5 * math.sin(progress * math.pi * 2 + i * 0.9)))
          : 0.16;
      final h = (size.height * envelope * wave).clamp(3.0, size.height);
      final x = i * step + step / 2;
      final top = (size.height - h) / 2;

      paint.color = Color.lerp(
        Colors.white.withValues(alpha: isPlaying ? 0.5 : 0.18),
        color.withValues(alpha: isPlaying ? 0.85 : 0.2),
        1.0 - dist,
      )!;
      canvas.drawLine(Offset(x, top), Offset(x, top + h), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.isPlaying != isPlaying ||
        oldDelegate.color != color;
  }
}
