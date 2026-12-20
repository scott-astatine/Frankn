import 'package:flutter/material.dart';

/// Soft light-pink accent used consistently for active dock dots and glows.
const Color kDockAccent = Color(0xFFF9A8D4);
const Color kDockAccentGlow = Color(0xFFF472B6);

class FloatingPillDock extends StatelessWidget {
  final bool doheeEnabled;
  final bool hasActiveSsh;
  final bool hasCameraAvailable;
  final VoidCallback onDoheeTap;
  final VoidCallback onTerminalTap;
  final VoidCallback onTrackpadTap;
  final VoidCallback onCameraTap;

  const FloatingPillDock({
    super.key,
    required this.doheeEnabled,
    required this.hasActiveSsh,
    required this.hasCameraAvailable,
    required this.onDoheeTap,
    required this.onTerminalTap,
    required this.onTrackpadTap,
    required this.onCameraTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 74,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF171821), Color(0xFF0B0C11)],
        ),
        borderRadius: BorderRadius.circular(37),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.12),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.65),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(37),
        child: Row(
          children: [
            Expanded(
              child: _DockItem(
                icon: Icons.auto_awesome_rounded,
                label: 'DOHEE',
                isActive: doheeEnabled,
                isDisabled: !doheeEnabled,
                showDot: false,
                onTap: doheeEnabled ? onDoheeTap : null,
              ),
            ),
            Expanded(
              child: _DockItem(
                icon: Icons.terminal_rounded,
                label: 'TERMINAL',
                isActive: hasActiveSsh,
                showDot: hasActiveSsh,
                onTap: onTerminalTap,
              ),
            ),
            Expanded(
              child: _DockItem(
                icon: Icons.mouse_outlined,
                label: 'TRACKPAD',
                isActive: false,
                showDot: false,
                onTap: onTrackpadTap,
              ),
            ),
            Expanded(
              child: _DockItem(
                icon: Icons.camera_alt_outlined,
                label: 'CAMERA',
                isActive: hasCameraAvailable,
                showDot: hasCameraAvailable,
                onTap: onCameraTap,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DockItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final bool isDisabled;
  final bool showDot;
  final VoidCallback? onTap;

  const _DockItem({
    required this.icon,
    required this.label,
    required this.isActive,
    this.isDisabled = false,
    required this.showDot,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fgColor = isDisabled
        ? Colors.white.withValues(alpha: 0.22)
        : isActive
            ? kDockAccent
            : Colors.white.withValues(alpha: 0.72);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (isActive && !isDisabled)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0, -0.15),
                      radius: 0.9,
                      colors: [
                        kDockAccentGlow.withValues(alpha: 0.18),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(icon, size: 25, color: fgColor),
                    if (showDot)
                      Positioned(
                        top: -3,
                        right: -5,
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: kDockAccent,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: kDockAccentGlow.withValues(alpha: 0.85),
                                blurRadius: 8,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: fgColor,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
