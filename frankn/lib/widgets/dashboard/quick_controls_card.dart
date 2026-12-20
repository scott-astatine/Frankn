import 'package:flutter/material.dart';
import 'package:frankn/services/dashboard_controller.dart';
import 'package:frankn/widgets/bluetooth_manager_dialog.dart';
import 'package:frankn/widgets/volume_mixer_dialog.dart';
import 'package:frankn/widgets/wifi_manager_dialog.dart';

class QuickControlsCard extends StatelessWidget {
  final DashboardController controller;

  const QuickControlsCard({super.key, required this.controller});

  static const Color _activeBorder = Color(0xFFEC4899);
  static const Color _boostColor = Color(0xFFF43F5E);

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final volPct = (c.volume * 100).round();
    final isBoost = c.volume > 1.005;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0C0D12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Toggle pills: WI-FI (tap: dialog, long-press: toggle),
          // BLUETOOTH (tap: dialog, long-press: toggle),
          // LOCK (tap: toggle lock/unlock directly)
          Row(
            children: [
              Expanded(
                child: _PillButton(
                  icon: c.wifiEnabled
                      ? Icons.wifi_rounded
                      : Icons.wifi_off_rounded,
                  label: 'WI-FI',
                  isActive: c.wifiEnabled,
                  onTap: () {
                    showDialog(
                      context: context,
                      builder: (_) => WifiManagerDialog(client: c.client),
                    );
                  },
                  onLongPress: c.toggleWifi,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _PillButton(
                  icon: c.bluetoothEnabled
                      ? Icons.bluetooth_rounded
                      : Icons.bluetooth_disabled_rounded,
                  label: 'BLUETOOTH',
                  isActive: c.bluetoothEnabled,
                  onTap: () {
                    showDialog(
                      context: context,
                      builder: (_) => BluetoothManagerDialog(client: c.client),
                    );
                  },
                  onLongPress: c.toggleBluetooth,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _PillButton(
                  icon: c.isLocked
                      ? Icons.lock_open_outlined
                      : Icons.lock_outline_rounded,
                  label: c.isLocked ? 'UNLOCK' : 'LOCK',
                  isActive: c.isLocked,
                  onTap: c.toggleLock,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Volume slider (0% .. 150% boost)
          Row(
            children: [
              IconButton(
                constraints: const BoxConstraints(),
                padding: const EdgeInsets.all(4),
                onPressed: c.toggleMute,
                icon: Icon(
                  c.volume <= 0.01
                      ? Icons.volume_off_rounded
                      : c.volume < 0.5
                      ? Icons.volume_down_rounded
                      : Icons.volume_up_rounded,
                  color: c.volume <= 0.01
                      ? Colors.white38
                      : Colors.white.withValues(alpha: 0.85),
                  size: 20,
                ),
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 5,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 7,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 14,
                    ),
                    activeTrackColor: isBoost ? _boostColor : _activeBorder,
                    inactiveTrackColor: Colors.white.withValues(alpha: 0.14),
                    thumbColor: Colors.white,
                  ),
                  child: Slider(
                    value: c.volume.clamp(0.0, 1.5),
                    min: 0.0,
                    max: 1.5,
                    onChanged: c.onVolumeChanged,
                    onChangeEnd: c.onVolumeChangeEnd,
                  ),
                ),
              ),
              SizedBox(
                width: 44,
                child: Text(
                  '$volPct%',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isBoost
                        ? _boostColor
                        : Colors.white.withValues(alpha: 0.85),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          // Active audio output selector row
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => showVolumeMixerDialog(context, c.client),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF14161E),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.headphones_rounded,
                      size: 16,
                      color: Colors.white.withValues(alpha: 0.65),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        c.activeSinkName?.isNotEmpty == true
                            ? c.activeSinkName!
                            : 'Default Audio Output',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: Colors.white.withValues(alpha: 0.86),
                        ),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: Colors.white.withValues(alpha: 0.45),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _PillButton({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = isActive
        ? QuickControlsCard._activeBorder.withValues(alpha: 0.78)
        : Colors.white.withValues(alpha: 0.14);
    final bgColor = isActive
        ? QuickControlsCard._activeBorder.withValues(alpha: 0.14)
        : const Color(0xFF14161E);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: borderColor, width: isActive ? 1.2 : 1),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: QuickControlsCard._activeBorder.withValues(
                        alpha: 0.18,
                      ),
                      blurRadius: 10,
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: isActive
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.72),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: isActive
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.78),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
