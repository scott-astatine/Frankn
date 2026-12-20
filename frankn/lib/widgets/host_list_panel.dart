import 'dart:async';

import 'package:flutter/material.dart';
import 'package:frankn/services/rtc_thin_client.dart';
import 'package:frankn/services/settings_service.dart';
import 'package:frankn/utils/utils.dart';
import 'package:frankn/widgets/host_auth_sheet.dart';
import 'package:frankn/widgets/host_pairing_sheet.dart';

class HostListPanel extends StatefulWidget {
  final RtcThinClient client;
  final VoidCallback? onOpenConnectedHost;

  const HostListPanel({
    super.key,
    required this.client,
    this.onOpenConnectedHost,
  });

  @override
  State<HostListPanel> createState() => _HostListPanelState();
}

class _HostListPanelState extends State<HostListPanel> {
  static const Color _pink = Color(0xFFEC4899);
  static const Color _green = Color(0xFF22C55E);
  static const Color _amber = Color(0xFFF59E0B);
  static const Color _cardBg = Color(0xFF111218);

  StreamSubscription? _peerSub;
  StreamSubscription? _hostSub;
  StreamSubscription? _sigSub;
  StreamSubscription? _hostStateSub;

  @override
  void initState() {
    super.initState();
    _peerSub = widget.client.peerStatusStream.listen((_) {
      if (mounted) setState(() {});
    });
    _hostSub = widget.client.hostListStream.listen((_) {
      if (mounted) setState(() {});
    });
    _sigSub = widget.client.connectionStateStream.listen((_) {
      if (mounted) setState(() {});
    });
    _hostStateSub = widget.client.hostStateStream.listen((_) {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.client.requestHostList();
      widget.client.subscribeHosts();
    });
  }

  @override
  void dispose() {
    _peerSub?.cancel();
    _hostSub?.cancel();
    _sigSub?.cancel();
    _hostStateSub?.cancel();
    super.dispose();
  }

  bool _isConnectedHost(String id) {
    return widget.client.currentHostState ==
            HostConnectionState.authenticated &&
        widget.client.currentHostId == id;
  }

  String _truncateHostId(String id) {
    if (id.length <= 16) return id;
    return '${id.substring(0, 10)}...${id.substring(id.length - 4)}';
  }

  String _parseSignalingHost() {
    final raw = SettingsService().signalingUrl;
    final uri = Uri.tryParse(raw);
    if (uri != null && uri.host.isNotEmpty) {
      return uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
    }
    return raw;
  }

  String? _formatLastConnected(String? rawMs) {
    if (rawMs == null) return null;
    final ms = int.tryParse(rawMs);
    if (ms == null) return null;
    final diff = DateTime.now().difference(
      DateTime.fromMillisecondsSinceEpoch(ms),
    );
    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  Future<void> _openPairingSheet() async {
    final result = await showHostPairingSheet(context);
    if (result == true && mounted) {
      widget.client.subscribeHosts();
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final savedHosts = SettingsService().savedHosts;
    final discoveredHosts = widget.client.currentHosts
        .where((h) => !savedHosts.any((s) => s['id'] == h['host_id']))
        .toList();
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(14, 10, 14, 100 + bottomInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSignalingStatusCard(),
          const SizedBox(height: 22),

          _buildSectionHeader(
            icon: Icons.key_rounded,
            title: 'SIGNED HOSTS',
            onRefresh: () {
              widget.client.requestHostList();
              widget.client.subscribeHosts();
            },
          ),
          const SizedBox(height: 10),
          if (savedHosts.isEmpty)
            _buildEmptyState('No signed hosts paired yet')
          else
            ...savedHosts.map((h) {
              final id = h['id'] ?? '';
              final name = h['name'] ?? 'Host';
              final isOnline = widget.client.onlineHostIds.contains(id);
              final lastConn = _formatLastConnected(h['last_connected']);
              return _buildSignedHostCard(
                id: id,
                name: name,
                isOnline: isOnline,
                lastConnectedLabel: lastConn,
              );
            }),

          const SizedBox(height: 18),
          _buildSectionHeader(
            icon: Icons.public_rounded,
            title: 'PUBLIC HOSTS (SIGNALING DIRECTORY)',
            onRefresh: () => widget.client.requestHostList(),
          ),
          const SizedBox(height: 10),
          if (discoveredHosts.isEmpty)
            _buildEmptyState('No public hosts currently visible')
          else
            ...discoveredHosts.map((h) {
              final id = (h['host_id'] ?? '').toString();
              final name = (h['display_name'] ?? 'Host').toString();
              return _buildPublicHostCard(id: id, name: name);
            }),

          const SizedBox(height: 14),
          _buildPairNewHostCard(),
        ],
      ),
    );
  }

  Widget _buildSignalingStatusCard() {
    final state = widget.client.sigState;
    final String statusLabel;
    final Color statusColor;
    switch (state) {
      case SignalConnectionState.connected:
        statusLabel = 'Connected';
        statusColor = _green;
        break;
      case SignalConnectionState.connecting:
        statusLabel = 'Connecting';
        statusColor = _amber;
        break;
      case SignalConnectionState.disconnected:
        statusLabel = 'Disconnected';
        statusColor = const Color(0xFFEF4444);
        break;
      case SignalConnectionState.failed:
        statusLabel = 'Failed';
        statusColor = const Color(0xFFEF4444);
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: Icon(
              Icons.dns_outlined,
              size: 19,
              color: Colors.white.withValues(alpha: 0.72),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SIGNALING SERVER',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.42),
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _parseSignalingHost(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    fontFamily: 'JetBrainsMonoNerdFont',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: statusColor,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: statusColor.withValues(alpha: 0.75),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Text(
                statusLabel,
                style: TextStyle(
                  color: statusColor,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader({
    required IconData icon,
    required String title,
    required VoidCallback onRefresh,
  }) {
    return Row(
      children: [
        Icon(icon, size: 13, color: Colors.white.withValues(alpha: 0.48)),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.56),
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
            ),
          ),
        ),
        _HeaderRefreshButton(onPressed: onRefresh),
      ],
    );
  }

  Widget _buildEmptyState(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      decoration: BoxDecoration(
        color: _cardBg.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Center(
        child: Text(
          message,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.34),
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  Widget _buildSignedHostCard({
    required String id,
    required String name,
    required bool isOnline,
    String? lastConnectedLabel,
  }) {
    final isConnected = _isConnectedHost(id);
    final statusParts = <String>[
      isConnected ? 'CONNECTED' : (isOnline ? 'ONLINE' : 'OFFLINE'),
      if (lastConnectedLabel != null) 'Last connected: $lastConnectedLabel',
    ];

    final card = _HostCardShell(
      icon: Icons.monitor_outlined,
      iconColor: (isOnline || isConnected)
          ? Colors.white.withValues(alpha: 0.85)
          : Colors.white.withValues(alpha: 0.45),
      dotColor: (isOnline || isConnected)
          ? _green
          : Colors.white.withValues(alpha: 0.35),
      name: name,
      badgeLabel: 'SIGNED',
      badgeColor: _pink,
      statusDotColor: (isOnline || isConnected)
          ? _green
          : Colors.white.withValues(alpha: 0.35),
      statusText: statusParts.join(' · '),
      statusTextColor: (isOnline || isConnected)
          ? _green
          : Colors.white.withValues(alpha: 0.46),
      subtitle: 'Host ID: ${_truncateHostId(id)}',
      buttonLabel: isConnected
          ? 'CONNECTED'
          : (isOnline ? 'CONNECT' : 'OFFLINE'),
      buttonPrimary: isOnline && !isConnected,
      isConnected: isConnected,
      onConnect: isConnected
          ? () => widget.onOpenConnectedHost?.call()
          : () => showHostAuthSheet(
                context,
                client: widget.client,
                hostId: id,
                hostName: name,
              ),
    );

    if (isConnected) {
      return Padding(padding: const EdgeInsets.only(bottom: 10), child: card);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Dismissible(
        key: Key('host_card_$id'),
        direction: DismissDirection.endToStart,
        onDismissed: (_) async {
          await SettingsService().forgetHost(id);
          widget.client.subscribeHosts();
          if (mounted) setState(() {});
        },
        background: const SizedBox.shrink(),
        secondaryBackground: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          alignment: Alignment.centerRight,
          decoration: BoxDecoration(
            color: const Color(0xFFEF4444).withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: const Color(0xFFEF4444).withValues(alpha: 0.45),
            ),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.delete_outline_rounded,
                color: Color(0xFFEF4444),
                size: 19,
              ),
              SizedBox(width: 6),
              Text(
                'FORGET',
                style: TextStyle(
                  color: Color(0xFFEF4444),
                  fontWeight: FontWeight.w800,
                  fontSize: 10.5,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
        ),
        child: card,
      ),
    );
  }

  Widget _buildPublicHostCard({
    required String id,
    required String name,
  }) {
    final isConnected = _isConnectedHost(id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _HostCardShell(
        icon: Icons.public_rounded,
        iconColor: Colors.white.withValues(alpha: 0.82),
        dotColor: _green,
        name: name,
        badgeLabel: 'PUBLIC',
        badgeColor: _green,
        statusDotColor: _green,
        statusText: isConnected
            ? 'CONNECTED · Active Session'
            : 'ONLINE · Signaling Directory',
        statusTextColor: _green,
        subtitle: 'Host ID: ${_truncateHostId(id)}',
        buttonLabel: isConnected ? 'CONNECTED' : 'CONNECT',
        buttonPrimary: !isConnected,
        isConnected: isConnected,
        onConnect: isConnected
            ? () => widget.onOpenConnectedHost?.call()
            : () => showHostAuthSheet(
                  context,
                  client: widget.client,
                  hostId: id,
                  hostName: name,
                ),
      ),
    );
  }

  Widget _buildPairNewHostCard() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _openPairingSheet,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: _cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _pink.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _pink.withValues(alpha: 0.25)),
                ),
                child: const Icon(
                  Icons.add_rounded,
                  color: _pink,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pair New Host',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Scan QR code or enter Host ID',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.48),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: Colors.white.withValues(alpha: 0.42),
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HostCardShell extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color dotColor;
  final String name;
  final String badgeLabel;
  final Color badgeColor;
  final Color statusDotColor;
  final String statusText;
  final Color statusTextColor;
  final String subtitle;
  final String buttonLabel;
  final bool buttonPrimary;
  final bool isConnected;
  final VoidCallback onConnect;

  const _HostCardShell({
    required this.icon,
    required this.iconColor,
    required this.dotColor,
    required this.name,
    required this.badgeLabel,
    required this.badgeColor,
    required this.statusDotColor,
    required this.statusText,
    required this.statusTextColor,
    required this.subtitle,
    required this.buttonLabel,
    required this.buttonPrimary,
    this.isConnected = false,
    required this.onConnect,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = isConnected
        ? const Color(0xFF22C55E).withValues(alpha: 0.35)
        : buttonPrimary
            ? Colors.white.withValues(alpha: 0.09)
            : Colors.white.withValues(alpha: 0.05);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
      decoration: BoxDecoration(
        color: const Color(0xFF111218),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.07),
                  ),
                ),
                child: Icon(icon, size: 22, color: iconColor),
              ),
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFF111218),
                      width: 2,
                    ),
                    boxShadow: (buttonPrimary || isConnected)
                        ? [
                            BoxShadow(
                              color: dotColor.withValues(alpha: 0.65),
                              blurRadius: 6,
                            ),
                          ]
                        : null,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 7),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          color: badgeColor.withValues(alpha: 0.38),
                        ),
                      ),
                      child: Text(
                        badgeLabel,
                        style: TextStyle(
                          color: badgeColor,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: statusDotColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        statusText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: statusTextColor,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.42),
                    fontSize: 10,
                    fontFamily: 'JetBrainsMonoNerdFont',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onConnect,
              borderRadius: BorderRadius.circular(999),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: isConnected
                      ? const Color(0xFF22C55E).withValues(alpha: 0.14)
                      : buttonPrimary
                          ? const Color(0xFFEC4899)
                          : Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(999),
                  border: buttonPrimary
                      ? null
                      : Border.all(
                          color: isConnected
                              ? const Color(0xFF22C55E).withValues(alpha: 0.45)
                              : Colors.white.withValues(alpha: 0.1),
                        ),
                  boxShadow: buttonPrimary
                      ? [
                          BoxShadow(
                            color: const Color(0xFFEC4899)
                                .withValues(alpha: 0.35),
                            blurRadius: 10,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  buttonLabel,
                  style: TextStyle(
                    color: isConnected
                        ? const Color(0xFF22C55E)
                        : buttonPrimary
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.48),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderRefreshButton extends StatefulWidget {
  final VoidCallback onPressed;
  const _HeaderRefreshButton({required this.onPressed});

  @override
  State<_HeaderRefreshButton> createState() => _HeaderRefreshButtonState();
}

class _HeaderRefreshButtonState extends State<_HeaderRefreshButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: Tween(begin: 0.0, end: 1.0).animate(_controller),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () {
          _controller.forward(from: 0.0);
          widget.onPressed();
        },
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(
            Icons.refresh_rounded,
            size: 16,
            color: Colors.white.withValues(alpha: 0.46),
          ),
        ),
      ),
    );
  }
}
