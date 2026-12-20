import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:frankn/services/live_log_controller.dart';
import 'package:frankn/services/logging/frankn_log_frame.dart';
import 'package:frankn/utils/utils.dart';

class CollapsibleLiveLog extends StatefulWidget {
  final LiveLogController controller;
  final double hiddenBottomOffset;

  const CollapsibleLiveLog({
    super.key,
    required this.controller,
    this.hiddenBottomOffset = 14,
  });

  @override
  State<CollapsibleLiveLog> createState() => _CollapsibleLiveLogState();
}

class _CollapsibleLiveLogState extends State<CollapsibleLiveLog> {
  double _dragDelta = 0;

  LiveLogSheetMode get _mode => widget.controller.sheetMode;
  void _setMode(LiveLogSheetMode mode) => widget.controller.setSheetMode(mode);

  static const Color _pinkAccent = Color(0xFFEC4899);
  static const Color _onlineGreen = Color(0xFF22C55E);

  String _formatTime(int ts) {
    final dt = DateTime.fromMillisecondsSinceEpoch(ts);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.hour)}:${two(dt.minute)}:${two(dt.second)}';
  }

  String _formatLine(FranknLogFrame frame) {
    final cat = frame.category.code;
    return '[${_formatTime(frame.timestampMs)}] [$cat] ${frame.message}';
  }

  Color _levelColor(LogLevel level) {
    switch (level) {
      case LogLevel.error:
      case LogLevel.fatal:
        return AppColors.accentError;
      case LogLevel.warn:
        return AppColors.accentWarning;
      case LogLevel.debug:
      case LogLevel.trace:
        return const Color(0xFF71717A);
      case LogLevel.info:
        return const Color(0xFFD4D4D8);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => _buildSheet(context),
    );
  }

  Widget _buildSheet(BuildContext context) {
    final c = widget.controller;
    final screenH = MediaQuery.of(context).size.height;
    final expandedHeight = (screenH * 0.80).clamp(340.0, 760.0);

    if (_mode == LiveLogSheetMode.hidden) {
      return Align(
        alignment: Alignment.bottomRight,
        child: Padding(
          padding: EdgeInsets.only(
            right: 16,
            bottom:
                widget.hiddenBottomOffset +
                MediaQuery.of(context).padding.bottom,
          ),
          child: TweenAnimationBuilder<double>(
            duration: const Duration(milliseconds: 220),
            tween: Tween(begin: 0.7, end: 1.0),
            curve: Curves.easeOutBack,
            builder: (context, scale, child) =>
                Transform.scale(scale: scale, child: child),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => _setMode(LiveLogSheetMode.collapsed),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF101219),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.6),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: _onlineGreen,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: _onlineGreen.withValues(alpha: 0.8),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.terminal_rounded,
                        size: 14,
                        color: _pinkAccent,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final isExpanded = _mode == LiveLogSheetMode.expanded;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final targetHeight = (isExpanded ? expandedHeight : 82.0) + bottomInset;
    final frames = c.filteredLogFrames;
    final latestLine = frames.isNotEmpty
        ? _formatLine(frames.first)
        : '[IDLE] Listening for neural signals...';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      height: targetHeight,
      width: double.infinity,
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: BoxDecoration(
        color: const Color(0xFF0A0B10),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.7),
            blurRadius: 20,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: Column(
        children: [
          // Drag handle + header row
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _setMode(
              isExpanded
                  ? LiveLogSheetMode.collapsed
                  : LiveLogSheetMode.expanded,
            ),
            onVerticalDragStart: (_) => _dragDelta = 0,
            onVerticalDragUpdate: (details) => _dragDelta += details.delta.dy,
            onVerticalDragEnd: (_) {
              if (_dragDelta < -30) {
                _setMode(LiveLogSheetMode.expanded);
              } else if (_dragDelta > 40) {
                _setMode(
                  isExpanded
                      ? LiveLogSheetMode.collapsed
                      : LiveLogSheetMode.hidden,
                );
              }
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 10, 4),
              child: Column(
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Text(
                        'LIVE LOG',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.4,
                          color: _pinkAccent,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: c.logsPaused
                              ? const Color(0xFFF59E0B)
                              : _onlineGreen,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color:
                                  (c.logsPaused
                                          ? const Color(0xFFF59E0B)
                                          : _onlineGreen)
                                      .withValues(alpha: 0.7),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (isExpanded)
                        Text(
                          '${frames.length}',
                          style: const TextStyle(
                            fontFamily: 'JetBrainsMonoNerdFont',
                            fontSize: 10,
                            color: Colors.white38,
                          ),
                        ),
                      const Spacer(),
                      if (isExpanded) ...[
                        _CompactLogBtn(
                          tooltip: c.logsPaused ? 'Resume logs' : 'Pause logs',
                          icon: c.logsPaused
                              ? Icons.play_arrow_rounded
                              : Icons.pause_rounded,
                          size: 17,
                          onTap: c.toggleLogsPaused,
                        ),
                        const SizedBox(width: 2),
                        _CompactLogBtn(
                          tooltip: 'Copy logs',
                          icon: Icons.copy_rounded,
                          size: 15,
                          onTap: () {
                            final text = frames.map(_formatLine).join('\n');
                            Clipboard.setData(ClipboardData(text: text));
                          },
                        ),
                        const SizedBox(width: 2),
                        _CompactLogBtn(
                          tooltip: 'Clear logs',
                          icon: Icons.delete_outline_rounded,
                          size: 16,
                          onTap: c.clearLogs,
                        ),
                        const SizedBox(width: 2),
                      ],
                      _CompactLogBtn(
                        tooltip: isExpanded ? 'Collapse' : 'Expand',
                        icon: isExpanded
                            ? Icons.keyboard_arrow_down_rounded
                            : Icons.keyboard_arrow_up_rounded,
                        size: 20,
                        onTap: () => _setMode(
                          isExpanded
                              ? LiveLogSheetMode.collapsed
                              : LiveLogSheetMode.expanded,
                        ),
                      ),
                      const SizedBox(width: 2),
                      _CompactLogBtn(
                        tooltip: 'Hide log bar',
                        icon: Icons.close_rounded,
                        size: 16,
                        onTap: () => _setMode(LiveLogSheetMode.hidden),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          if (!isExpanded)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '> $latestLine',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'JetBrainsMonoNerdFont',
                      fontSize: 11,
                      color: Color(0xFFA1A1AA),
                    ),
                  ),
                ),
              ),
            )
          else ...[
            // Category filter pills right inside the sheet
            SizedBox(
              height: 32,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  _FilterChipPill(
                    label: 'ALL',
                    selected: c.selectedLogCategory == null,
                    onTap: () => c.setLogCategory(null),
                  ),
                  for (final cat in LogCategory.values)
                    _FilterChipPill(
                      label: cat.code,
                      selected: c.selectedLogCategory == cat,
                      onTap: () => c.setLogCategory(cat),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF050608),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.06),
                  ),
                ),
                child: frames.isEmpty
                    ? const Center(
                        child: Text(
                          '[IDLE] Listening for neural signals...',
                          style: TextStyle(
                            fontFamily: 'JetBrainsMonoNerdFont',
                            fontSize: 11,
                            color: Colors.white24,
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: frames.length,
                        itemBuilder: (context, index) {
                          final frame = frames[index];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: Text(
                              '> ${_formatLine(frame)}',
                              style: TextStyle(
                                fontFamily: 'JetBrainsMonoNerdFont',
                                fontSize: 10.5,
                                height: 1.35,
                                color: _levelColor(frame.level),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChipPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: selected
                  ? const Color(0xFFEC4899).withValues(alpha: 0.16)
                  : const Color(0xFF14161E),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected
                    ? const Color(0xFFEC4899).withValues(alpha: 0.7)
                    : Colors.white.withValues(alpha: 0.1),
              ),
            ),
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: 'JetBrainsMonoNerdFont',
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: selected
                      ? const Color(0xFFF9A8D4)
                      : Colors.white.withValues(alpha: 0.6),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactLogBtn extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final double size;
  final VoidCallback onTap;

  const _CompactLogBtn({
    required this.tooltip,
    required this.icon,
    required this.size,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: 28,
            height: 28,
            child: Icon(
              icon,
              size: size,
              color: Colors.white.withValues(alpha: 0.68),
            ),
          ),
        ),
      ),
    );
  }
}
