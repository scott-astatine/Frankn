import 'dart:async';

import 'package:flutter/material.dart';
import 'package:frankn/generated/l10n/app_localizations.dart';
import 'package:frankn/services/rtc_thin_client.dart';
import 'package:frankn/utils/dc_msg_util.dart';
import 'package:frankn/utils/utils.dart';
import 'package:frankn/widgets/cyber_alert_dialog.dart';

void showWifiManagerDialog(BuildContext context, RtcThinClient client) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => WifiManagerDialog(client: client),
  );
}

class WifiManagerDialog extends StatefulWidget {
  final RtcThinClient client;

  const WifiManagerDialog({super.key, required this.client});

  @override
  State<WifiManagerDialog> createState() => _WifiManagerDialogState();
}

class _WifiManagerDialogState extends State<WifiManagerDialog> {
  List<Map<String, dynamic>> _networks = [];
  bool _isLoading = true;
  StreamSubscription? _sub;

  @override
  void initState() {
    super.initState();
    _sub = widget.client.genDcMsgStream.listen(_handleMessage);
    _fetchNetworks();
  }

  void _handleMessage(dynamic message) {
    if (!mounted) return;
    Map<String, dynamic>? data;
    if (message is HostMsgResponse && message.data is Map) {
      data = Map<String, dynamic>.from(message.data as Map);
    } else if (message is HostMsgUnknown) {
      data = message.raw;
    }
    final rawNetworks = data?['networks'];
    if (rawNetworks is! List) return;
    setState(() {
      _networks = rawNetworks
          .whereType<Map>()
          .map((network) => Map<String, dynamic>.from(network))
          .toList();
      _isLoading = false;
    });
  }

  void _fetchNetworks() {
    setState(() => _isLoading = true);
    widget.client.sendDcMsg(const DcMsgListWifiNetworks());
  }

  bool _isOpenNetwork(String security) =>
      security.isEmpty || security == '--' || security.toUpperCase() == 'NONE';

  Future<void> _connect(String ssid, String security) async {
    if (_isOpenNetwork(security)) {
      widget.client.sendDcMsg(DcMsgConnectWifi(ssid: ssid));
      Navigator.pop(context);
      return;
    }

    final credentials = await showDialog<MapEntry<String, String?>>(
      context: context,
      builder: (_) =>
          _WifiCredentialsDialog(initialSsid: ssid, allowSsidEdit: false),
    );
    if (!mounted || credentials == null) return;
    widget.client.sendDcMsg(
      DcMsgConnectWifi(ssid: credentials.key, password: credentials.value),
    );
    Navigator.pop(context);
  }

  Future<void> _addNetwork() async {
    final credentials = await showDialog<MapEntry<String, String?>>(
      context: context,
      builder: (_) => const _WifiCredentialsDialog(allowSsidEdit: true),
    );
    if (!mounted || credentials == null) return;
    widget.client.sendDcMsg(
      DcMsgConnectWifi(ssid: credentials.key, password: credentials.value),
    );
    Navigator.pop(context);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final active = _networks
        .where((network) => network['in_use'] == true)
        .toList();
    final available = _networks
        .where((network) => network['in_use'] != true)
        .toList();
    final currentName = active.isEmpty
        ? 'Not connected'
        : (active.first['ssid'] ?? 'Connected').toString();

    return SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.70,
            maxWidth: 620,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF141419),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black54,
                    blurRadius: 32,
                    offset: Offset(0, -8),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const _SheetHandle(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 14, 14),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.wifi_rounded,
                          color: AppColors.accentPrimary,
                          size: 24,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.wifiNetworks.toUpperCase(),
                                style: _titleStyle,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _isLoading
                                    ? 'Refreshing networks…'
                                    : 'Connected to $currentName · Scan complete',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: _subtitleStyle,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Refresh networks',
                          onPressed: _fetchNetworks,
                          icon: const Icon(
                            Icons.refresh_rounded,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFF292A31)),
                  Flexible(
                    fit: FlexFit.loose,
                    child: _isLoading && _networks.isEmpty
                        ? const Center(
                            child: CircularProgressIndicator(
                              color: AppColors.accentPrimary,
                            ),
                          )
                        : ListView(
                            shrinkWrap: true,
                            padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
                            children: [
                              _sectionLabel('CONNECTED NETWORK'),
                              const SizedBox(height: 10),
                              if (active.isEmpty)
                                _emptyLine('No active Wi-Fi connection')
                              else
                                ...active.map(_activeNetworkCard),
                              const SizedBox(height: 18),
                              _sectionLabel('AVAILABLE NETWORKS'),
                              const SizedBox(height: 6),
                              if (_isLoading && _networks.isNotEmpty)
                                const LinearProgressIndicator(
                                  minHeight: 2,
                                  color: AppColors.accentPrimary,
                                  backgroundColor: Colors.white12,
                                ),
                              if (available.isEmpty && !_isLoading)
                                _emptyLine('No other networks found')
                              else
                                ...available.map(_availableNetworkTile),
                              const SizedBox(height: 8),
                              OutlinedButton.icon(
                                onPressed: _addNetwork,
                                icon: const Icon(Icons.add),
                                label: const Text('ADD NETWORK MANUALLY'),
                                style: OutlinedButton.styleFrom(
                                  alignment: Alignment.centerLeft,
                                  foregroundColor: AppColors.textSecondary,
                                  side: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.10),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
                    child: _closeButton(l10n.close, context),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _activeNetworkCard(Map<String, dynamic> network) {
    final secured = !_isOpenNetwork((network['security'] ?? '').toString());
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF10251D),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF248A52)),
      ),
      child: Row(
        children: [
          const Icon(Icons.wifi_rounded, color: Color(0xFF35C978), size: 25),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (network['ssid'] ?? 'Connected').toString(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Connected · ${secured ? 'Secured' : 'Open'}',
                  style: const TextStyle(
                    color: Color(0xFF35C978),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '${_signal(network)}%',
            style: const TextStyle(
              color: Color(0xFF35C978),
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _availableNetworkTile(Map<String, dynamic> network) {
    final security = (network['security'] ?? '').toString();
    final secured = !_isOpenNetwork(security);
    return InkWell(
      onTap: () => _connect((network['ssid'] ?? '').toString(), security),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
        child: Row(
          children: [
            const Icon(Icons.wifi_outlined, color: Colors.white70, size: 20),
            const SizedBox(width: 10),
            if (secured) ...[
              const Icon(
                Icons.lock_outline,
                color: AppColors.textSecondary,
                size: 16,
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(
                (network['ssid'] ?? 'Unknown network').toString(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
            Text('${_signal(network)}%', style: _subtitleStyle),
          ],
        ),
      ),
    );
  }

  int _signal(Map<String, dynamic> network) =>
      (network['signal'] as num?)?.toInt().clamp(0, 100).toInt() ?? 0;
}

class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 9),
    child: Container(
      width: 40,
      height: 5,
      decoration: BoxDecoration(
        color: Colors.white24,
        borderRadius: BorderRadius.circular(8),
      ),
    ),
  );
}

const _titleStyle = TextStyle(
  color: AppColors.accentPrimary,
  fontSize: 15,
  fontWeight: FontWeight.w800,
  letterSpacing: 1.2,
);
const _subtitleStyle = TextStyle(color: AppColors.textSecondary, fontSize: 11);

Widget _sectionLabel(String text) => Text(
  text,
  style: const TextStyle(
    color: AppColors.textSecondary,
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.8,
  ),
);

Widget _emptyLine(String text) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
  child: Text(
    text,
    style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
  ),
);

Widget _closeButton(String label, BuildContext context) => SizedBox(
  width: double.infinity,
  child: OutlinedButton(
    onPressed: () => Navigator.pop(context),
    style: OutlinedButton.styleFrom(
      foregroundColor: Colors.white,
      side: const BorderSide(color: Color(0xFF35363E)),
      padding: const EdgeInsets.symmetric(vertical: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    child: Text(
      label.toUpperCase(),
      style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.4),
    ),
  ),
);

class _WifiCredentialsDialog extends StatefulWidget {
  final String? initialSsid;
  final bool allowSsidEdit;

  const _WifiCredentialsDialog({this.initialSsid, required this.allowSsidEdit});

  @override
  State<_WifiCredentialsDialog> createState() => _WifiCredentialsDialogState();
}

class _WifiCredentialsDialogState extends State<_WifiCredentialsDialog> {
  late final TextEditingController _ssidController;
  late final TextEditingController _passwordController;

  @override
  void initState() {
    super.initState();
    _ssidController = TextEditingController(text: widget.initialSsid ?? '');
    _passwordController = TextEditingController();
  }

  @override
  void dispose() {
    _ssidController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CyberAlertDialog(
      title: widget.allowSsidEdit
          ? 'ADD NETWORK MANUALLY'
          : 'CONNECT TO ${widget.initialSsid}',
      icon: Icons.wifi_rounded,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.allowSsidEdit)
            TextField(
              controller: _ssidController,
              autofocus: true,
              style: const TextStyle(color: Colors.white),
              decoration: cyberDialogInputDecoration(
                labelText: 'Network name (SSID)',
              ),
            ),
          if (widget.allowSsidEdit) const SizedBox(height: 8),
          TextField(
            controller: _passwordController,
            autofocus: !widget.allowSsidEdit,
            obscureText: true,
            style: const TextStyle(color: Colors.white),
            decoration: cyberDialogInputDecoration(
              labelText: widget.allowSsidEdit
                  ? 'Password (optional)'
                  : 'Wi-Fi password',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            'CANCEL',
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ),
        TextButton(
          onPressed: () {
            final ssid = widget.allowSsidEdit
                ? _ssidController.text.trim()
                : (widget.initialSsid ?? '').trim();
            if (ssid.isEmpty) return;
            final password = _passwordController.text;
            Navigator.pop(
              context,
              MapEntry(ssid, password.isEmpty ? null : password),
            );
          },
          child: const Text(
            'CONNECT',
            style: TextStyle(color: AppColors.accentPrimary),
          ),
        ),
      ],
    );
  }
}
