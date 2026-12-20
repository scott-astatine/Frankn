import 'dart:async';

import 'package:flutter/material.dart';
import 'package:frankn/generated/l10n/app_localizations.dart';
import 'package:frankn/screens/frankn_dashboard.dart';
import 'package:frankn/screens/settings_screen.dart';
import 'package:frankn/services/dashboard_controller.dart';
import 'package:frankn/services/live_log_controller.dart';
import 'package:frankn/services/rtc_thin_client.dart';
import 'package:frankn/services/settings_service.dart';
import 'package:frankn/utils/utils.dart';
import 'package:frankn/widgets/dashboard/collapsible_live_log.dart';
import 'package:frankn/widgets/dashboard/power_modal_sheet.dart';
import 'package:frankn/widgets/host_list_panel.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final RtcThinClient _client = RtcThinClient();
  late final LiveLogController _logController;
  DashboardController? _dashboardController;
  String? _dashboardHostId;
  StreamSubscription<HostConnectionState>? _hostStateSub;
  bool _showingHostList = false;
  HostConnectionState? _lastState;

  void _syncDashboardController(HostConnectionState state) {
    if (state == HostConnectionState.authenticated) {
      final hostId = _client.currentHostId;
      if (_dashboardController == null || _dashboardHostId != hostId) {
        _dashboardController?.dispose();
        _dashboardHostId = hostId;
        _dashboardController = DashboardController(_client);
      }
    } else if (_dashboardController != null) {
      _dashboardController?.dispose();
      _dashboardController = null;
      _dashboardHostId = null;
    }
  }

  @override
  void initState() {
    super.initState();
    _logController = LiveLogController(_client);
    _lastState = _client.currentHostState;
    _syncDashboardController(_client.currentHostState);
    _hostStateSub = _client.hostStateStream.listen((state) {
      _syncDashboardController(state);
      if (state == HostConnectionState.authenticated &&
          _lastState != HostConnectionState.authenticated) {
        final hostId = _client.currentHostId;
        if (hostId != null && hostId.isNotEmpty) {
          SettingsService().recordHostConnected(hostId);
        }
        if (mounted && _showingHostList) {
          setState(() => _showingHostList = false);
        }
      }
      _lastState = state;
    });
  }

  @override
  void dispose() {
    _hostStateSub?.cancel();
    _dashboardController?.dispose();
    _logController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<HostConnectionState>(
      stream: _client.hostStateStream,
      initialData: _client.currentHostState,
      builder: (context, snapshot) {
        final state = snapshot.data ?? HostConnectionState.disconnected;
        final isAuthenticated = state == HostConnectionState.authenticated;
        final showDashboard =
            isAuthenticated &&
            !_showingHostList &&
            _dashboardController != null;

        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: _buildAppBar(context, _client, isAuthenticated),
          body: Stack(
            children: [
              Positioned.fill(
                child: showDashboard
                    ? FranknDashboard(
                        client: _client,
                        controller: _dashboardController!,
                        logController: _logController,
                      )
                    : HostListPanel(
                        client: _client,
                        onOpenConnectedHost: () =>
                            setState(() => _showingHostList = false),
                      ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: CollapsibleLiveLog(
                  controller: _logController,
                  hiddenBottomOffset: showDashboard ? 98 : 14,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context,
    RtcThinClient client,
    bool isAuthenticated,
  ) {
    final l10n = AppLocalizations.of(context)!;

    return PreferredSize(
      preferredSize: const Size.fromHeight(62),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 10, 6),
          child: Row(
            children: [
              if (!isAuthenticated)
                Text(
                  l10n.appName,
                  style: const TextStyle(
                    color: Color(0xFFEC4899),
                    fontWeight: FontWeight.w800,
                    fontSize: 22,
                    letterSpacing: 0.4,
                  ),
                )
              else
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () =>
                        setState(() => _showingHostList = !_showingHostList),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0C0D12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            l10n.appName,
                            style: const TextStyle(
                              color: Color(0xFFEC4899),
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                              letterSpacing: 0.8,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 7),
                            child: Text(
                              ':',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.35),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 140),
                            child: Text(
                              client.currentHostName ?? 'Host',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            _showingHostList
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                            size: 18,
                            color: Colors.white.withValues(alpha: 0.7),
                          ),
                          const SizedBox(width: 6),
                          StreamBuilder<SignalConnectionState>(
                            stream: client.connectionStateStream,
                            initialData: client.sigState,
                            builder: (context, snapshot) {
                              final connected =
                                  snapshot.data ==
                                  SignalConnectionState.connected;
                              final dotColor = connected
                                  ? const Color(0xFF22C55E)
                                  : const Color(0xFFF59E0B);
                              return Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  color: dotColor,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: dotColor.withValues(alpha: 0.75),
                                      blurRadius: 8,
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              const Spacer(),
              if (isAuthenticated)
                IconButton(
                  tooltip: 'Power Controls',
                  icon: const Icon(
                    Icons.power_settings_new_rounded,
                    color: Color(0xFFEF4444),
                    size: 22,
                  ),
                  onPressed: () => PowerModalSheet.show(context, client),
                ),
              IconButton(
                tooltip: 'Settings',
                icon: Icon(
                  Icons.settings_outlined,
                  color: Colors.white.withValues(alpha: 0.72),
                  size: 22,
                ),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
