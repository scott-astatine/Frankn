import 'dart:async';

import 'package:flutter/material.dart';
import 'package:frankn/generated/l10n/app_localizations.dart';
import 'package:frankn/services/rtc_thin_client.dart';
import 'package:frankn/utils/dc_msg_util.dart';
import 'package:frankn/utils/utils.dart';

void showBluetoothManagerDialog(BuildContext context, RtcThinClient client) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => BluetoothManagerDialog(client: client),
  );
}

class BluetoothManagerDialog extends StatefulWidget {
  final RtcThinClient client;

  const BluetoothManagerDialog({super.key, required this.client});

  @override
  State<BluetoothManagerDialog> createState() => _BluetoothManagerDialogState();
}

class _BluetoothManagerDialogState extends State<BluetoothManagerDialog> {
  List<Map<String, dynamic>> _devices = [];
  bool _isLoading = true;
  StreamSubscription? _sub;

  @override
  void initState() {
    super.initState();
    _sub = widget.client.genDcMsgStream.listen(_handleMessage);
    _fetchDevices();
  }

  void _handleMessage(dynamic message) {
    if (!mounted) return;
    Map<String, dynamic>? data;
    if (message is HostMsgResponse && message.data is Map) {
      data = Map<String, dynamic>.from(message.data as Map);
    } else if (message is HostMsgUnknown) {
      data = message.raw;
    }

    final rawDevices = data?['devices'];
    if (rawDevices is! List) return;
    setState(() {
      _devices = rawDevices
          .whereType<Map>()
          .map((device) => Map<String, dynamic>.from(device))
          .toList();
      _isLoading = false;
    });
  }

  void _fetchDevices() {
    setState(() => _isLoading = true);
    widget.client.sendDcMsg(const DcMsgListBluetoothDevices());
  }

  void _connect(Map<String, dynamic> device) {
    final mac = (device['mac'] ?? '').toString();
    if (mac.isEmpty) return;
    widget.client.sendDcMsg(DcMsgConnectBluetooth(mac: mac));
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
    final connected = _devices
        .where((device) => device['connected'] == true)
        .toList();
    final available = _devices
        .where((device) => device['connected'] != true)
        .toList();
    final maxHeight = MediaQuery.sizeOf(context).height * 0.70;

    return SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight, maxWidth: 620),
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
                          Icons.bluetooth,
                          color: AppColors.accentPrimary,
                          size: 24,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.bluetoothDevices.toUpperCase(),
                                style: _titleStyle,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${connected.length} connected · ${_devices.length} devices total',
                                style: _subtitleStyle,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Refresh devices',
                          onPressed: _fetchDevices,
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
                    child: _isLoading && _devices.isEmpty
                        ? const Center(
                            child: CircularProgressIndicator(
                              color: AppColors.accentPrimary,
                            ),
                          )
                        : ListView(
                            shrinkWrap: true,
                            padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
                            children: [
                              _sectionLabel('CONNECTED DEVICES'),
                              const SizedBox(height: 10),
                              if (connected.isEmpty)
                                _emptyLine('No connected Bluetooth devices')
                              else
                                ...connected.map(
                                  (device) => _deviceTile(device, true),
                                ),
                              const SizedBox(height: 18),
                              _sectionLabel('PAIRED & AVAILABLE DEVICES'),
                              const SizedBox(height: 8),
                              if (_isLoading && _devices.isNotEmpty)
                                const LinearProgressIndicator(
                                  minHeight: 2,
                                  color: AppColors.accentPrimary,
                                  backgroundColor: Colors.white12,
                                ),
                              if (available.isEmpty && !_isLoading)
                                _emptyLine('No paired or discovered devices')
                              else
                                ...available.map(
                                  (device) => _deviceTile(device, false),
                                ),
                              const SizedBox(height: 8),
                              OutlinedButton.icon(
                                onPressed: _fetchDevices,
                                icon: const Icon(Icons.add),
                                label: const Text('SCAN FOR DEVICES'),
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
                              const Padding(
                                padding: EdgeInsets.only(top: 8, left: 4),
                                child: Text(
                                  'Scanning starts when you open this list. Tap a discovered device to pair and connect.',
                                  style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 11,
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

  Widget _deviceTile(Map<String, dynamic> device, bool isConnected) {
    final name = (device['name'] ?? 'Unknown device').toString();
    final mac = (device['mac'] ?? '').toString();
    final connectedColor = const Color(0xFF35C978);
    final radius = BorderRadius.circular(12);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: isConnected ? const Color(0xFF10251D) : const Color(0xFF141419),
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: isConnected
                ? const Color(0xFF248A52)
                : const Color(0xFF292A31),
          ),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: isConnected ? null : () => _connect(device),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Icon(
                  isConnected ? Icons.bluetooth_connected : Icons.bluetooth,
                  color: isConnected ? connectedColor : AppColors.textSecondary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        isConnected ? 'Connected' : mac,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isConnected
                              ? connectedColor
                              : AppColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isConnected)
                  const Icon(
                    Icons.check_circle,
                    color: Color(0xFF35C978),
                    size: 18,
                  )
                else
                  const Icon(
                    Icons.chevron_right,
                    color: AppColors.textSecondary,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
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
