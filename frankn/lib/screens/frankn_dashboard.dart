import 'package:flutter/material.dart';
import 'package:frankn/screens/camera_screen.dart';
import 'package:frankn/screens/dohee_chat_screen.dart';
import 'package:frankn/screens/file_browser_screen.dart';
import 'package:frankn/screens/process_manager_screen.dart';
import 'package:frankn/screens/ssh_screen.dart';
import 'package:frankn/screens/syslog_screen.dart';
import 'package:frankn/screens/trackpad_screen.dart';
import 'package:frankn/services/client_rtc/rtc.dart';
import 'package:frankn/services/dashboard_controller.dart';
import 'package:frankn/services/live_log_controller.dart';
import 'package:frankn/services/rtc_thin_client.dart';
import 'package:frankn/services/settings_service.dart';
import 'package:frankn/widgets/dashboard/floating_pill_dock.dart';
import 'package:frankn/widgets/dashboard/media_deck_card.dart';
import 'package:frankn/widgets/dashboard/quick_controls_card.dart';
import 'package:frankn/widgets/dashboard/telemetry_strip.dart';
import 'package:frankn/widgets/dohee_chat/model_selector_dialog.dart';

class FranknDashboard extends StatefulWidget {
  final RtcThinClient client;
  final DashboardController controller;
  final LiveLogController logController;

  const FranknDashboard({
    super.key,
    required this.client,
    required this.controller,
    required this.logController,
  });

  @override
  State<FranknDashboard> createState() => _FranknDashboardState();
}

class _FranknDashboardState extends State<FranknDashboard> {
  DashboardController get _controller => widget.controller;

  Future<void> _openDoheeChat() async {
    final model = SettingsService().llmDefaultModel;
    if (model.isEmpty) {
      final selected = await showDialog<String>(
        context: context,
        builder: (_) => ModelSelectorDialog(client: widget.client),
      );
      if (selected != null && mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                ChatScreen(client: widget.client, modelPath: selected),
          ),
        );
      }
      return;
    }

    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(client: widget.client, modelPath: model),
      ),
    );
  }

  Future<void> _openTerminal() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SShScreen(client: widget.client)),
    );
    _controller.refreshDockStatus();
  }

  void _openCamera() {
    final providerId = RtcClient().findProviderForCapability('camera');
    final entry = providerId != null
        ? RtcClient().capabilityInventory.find('camera', providerId)
        : null;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CameraScreen(
          nodeId: providerId,
          nodeName:
              entry?.provider.displayName ??
              widget.client.currentHostName ??
              'CAMERA',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_controller, widget.logController]),
      builder: (context, _) {
        final bottomInset = MediaQuery.of(context).padding.bottom;
        final isLogHidden = widget.logController.isHidden;
        final dockBottom = (isLogHidden ? 14.0 : 94.0) + bottomInset;
        // Reserve room for the pinned dock (74px) + its bottom margin + breathing room.
        final scrollBottom = dockBottom + 74.0 + (isLogHidden ? 46.0 : 18.0);

        return Stack(
          children: [
            SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(14, 6, 14, scrollBottom),
              child: Column(
                children: [
                  TelemetryStrip(controller: _controller),
                  const SizedBox(height: 14),
                  MediaDeckCard(controller: _controller),
                  const SizedBox(height: 14),
                  QuickControlsCard(controller: _controller),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _UtilityTile(
                          icon: Icons.folder_outlined,
                          label: 'FILES',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  FileBrowserScreen(client: widget.client),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _UtilityTile(
                          icon: Icons.show_chart_rounded,
                          label: 'PROCESSES',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  ProcessManagerScreen(client: widget.client),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _UtilityTile(
                          icon: Icons.description_outlined,
                          label: 'SYS LOG',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  SyslogScreen(client: widget.client),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            AnimatedPositioned(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              left: 14,
              right: 14,
              bottom: dockBottom,
              child: FloatingPillDock(
                doheeEnabled: _controller.doheeEnabled,
                hasActiveSsh: _controller.hasActiveSsh,
                hasCameraAvailable: _controller.hasCameraAvailable,
                onDoheeTap: _openDoheeChat,
                onTerminalTap: _openTerminal,
                onTrackpadTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => TrackpadScreen(client: widget.client),
                  ),
                ),
                onCameraTap: _openCamera,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _UtilityTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _UtilityTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          decoration: BoxDecoration(
            color: const Color(0xFF0C0D12),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white.withValues(alpha: 0.78), size: 24),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
