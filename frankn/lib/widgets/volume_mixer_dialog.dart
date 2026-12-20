import 'dart:async';

import 'package:flutter/material.dart';
import 'package:frankn/generated/l10n/app_localizations.dart';
import 'package:frankn/services/rtc_thin_client.dart';
import 'package:frankn/utils/dc_msg_util.dart';
import 'package:frankn/utils/utils.dart';

void showVolumeMixerDialog(BuildContext context, RtcThinClient client) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => VolumeMixerDialog(client: client),
  );
}

class VolumeMixerDialog extends StatefulWidget {
  final RtcThinClient client;

  const VolumeMixerDialog({super.key, required this.client});

  @override
  State<VolumeMixerDialog> createState() => _VolumeMixerDialogState();
}

class _VolumeMixerDialogState extends State<VolumeMixerDialog> {
  List<Map<String, dynamic>> _devices = [];
  bool _isLoading = true;
  String? _initialActiveId;
  Timer? _debounceTimer;
  StreamSubscription? _sub;

  @override
  void initState() {
    super.initState();
    _sub = widget.client.genDcMsgStream.listen(_handleMessage);
    _refresh();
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

    final devices = rawDevices
        .whereType<Map>()
        .map((device) => Map<String, dynamic>.from(device))
        .toList();
    setState(() {
      _devices = devices;
      _initialActiveId ??= _activeDeviceId(devices);
      _isLoading = false;
    });
  }

  String? _activeDeviceId(List<Map<String, dynamic>> devices) {
    for (final device in devices) {
      if (device['is_active'] == true) return device['id']?.toString();
    }
    return null;
  }

  void _refresh() {
    setState(() => _isLoading = true);
    widget.client.sendDcMsg(const DcMsgGetAudioDevices());
  }

  void _updateVolume(String id, double volume) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 80), () {
      widget.client.sendDcMsg(
        DcMsgSetDeviceVolume(targetId: id, volume: volume),
      );
    });
  }

  void _setActiveDevice(String id) {
    widget.client.sendDcMsg(DcMsgSetDefaultAudioDevice(targetId: id));
    setState(() {
      for (final device in _devices) {
        device['is_active'] = device['id']?.toString() == id;
      }
    });
  }

  void _muteAll() {
    _debounceTimer?.cancel();
    for (final device in _devices) {
      final id = device['id']?.toString();
      if (id == null || id.isEmpty) continue;
      widget.client.sendDcMsg(DcMsgSetDeviceVolume(targetId: id, volume: 0));
      device['volume'] = 0.0;
    }
    setState(() {});
  }

  void _resetDefault() {
    if (_initialActiveId != null) _setActiveDevice(_initialActiveId!);
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final active = _devices
        .where((device) => device['is_active'] == true)
        .firstOrNull;
    final available = _devices
        .where((device) => device['is_active'] != true)
        .toList();

    return SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.70,
            maxWidth: 680,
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
                          Icons.tune_rounded,
                          color: AppColors.accentPrimary,
                          size: 24,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.audioMatrix.toUpperCase(),
                                style: _titleStyle,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Audio output devices · ${_devices.length} available',
                                style: _subtitleStyle,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Refresh audio devices',
                          onPressed: _refresh,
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
                            padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
                            children: [
                              _sectionLabel('ACTIVE OUTPUT'),
                              const SizedBox(height: 10),
                              if (active == null && !_isLoading)
                                _emptyLine('No audio output is available')
                              else if (active != null)
                                _activeOutputCard(active),
                              if (_isLoading && _devices.isNotEmpty)
                                const LinearProgressIndicator(
                                  minHeight: 2,
                                  color: AppColors.accentPrimary,
                                  backgroundColor: Colors.white12,
                                ),
                              const SizedBox(height: 18),
                              _sectionLabel('AVAILABLE OUTPUTS'),
                              const SizedBox(height: 6),
                              if (available.isEmpty)
                                _emptyLine('No other outputs available')
                              else
                                ...available.map(_availableOutputTile),
                            ],
                          ),
                  ),
                  const Divider(height: 1, color: Color(0xFF292A31)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        TextButton.icon(
                          onPressed: _devices.isEmpty ? null : _muteAll,
                          icon: const Icon(Icons.volume_off_rounded, size: 18),
                          label: const Text('Mute All'),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 18),
                        TextButton(
                          onPressed: _initialActiveId == null
                              ? null
                              : _resetDefault,
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.textSecondary,
                          ),
                          child: const Text('Reset Default'),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 4, 18, 14),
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

  Widget _activeOutputCard(Map<String, dynamic> device) {
    final id = device['id']?.toString() ?? '';
    final name = (device['name'] ?? 'Audio output').toString();
    final volume = ((device['volume'] as num?)?.toDouble() ?? 0)
        .clamp(0.0, 1.5)
        .toDouble();
    final isOverdrive = volume > 1;
    final accent = isOverdrive
        ? AppColors.accentError
        : AppColors.accentPrimary;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: const Color(0xFF1B1720),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.65)),
        boxShadow: [
          BoxShadow(color: accent.withValues(alpha: 0.10), blurRadius: 18),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.radio_button_checked, color: accent, size: 21),
              const SizedBox(width: 10),
              const Icon(
                Icons.headphones_rounded,
                color: Colors.white,
                size: 24,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  'ACTIVE · AUDIO',
                  style: TextStyle(
                    color: accent,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Icon(
                Icons.volume_up_rounded,
                color: Colors.white,
                size: 21,
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderThemeData(
                    activeTrackColor: accent,
                    inactiveTrackColor: Colors.white12,
                    thumbColor: Colors.white,
                    overlayColor: accent.withValues(alpha: 0.12),
                    trackHeight: 4,
                  ),
                  child: Slider(
                    value: volume,
                    max: 1.5,
                    onChanged: id.isEmpty
                        ? null
                        : (value) {
                            setState(() => device['volume'] = value);
                            _updateVolume(id, value);
                          },
                  ),
                ),
              ),
              SizedBox(
                width: 48,
                child: Text(
                  '${(volume * 100).round()}%',
                  textAlign: TextAlign.right,
                  style: TextStyle(color: accent, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: EdgeInsets.only(left: 30),
              child: Text(
                'Default output',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _availableOutputTile(Map<String, dynamic> device) {
    final id = device['id']?.toString() ?? '';
    final name = (device['name'] ?? 'Audio output').toString();
    final volume = ((device['volume'] as num?)?.toDouble() ?? 0)
        .clamp(0.0, 1.5)
        .toDouble();
    return InkWell(
      onTap: id.isEmpty ? null : () => _setActiveDevice(id),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.025),
          border: Border.all(color: const Color(0xFF292A31)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.circle_outlined,
              color: AppColors.textSecondary,
              size: 21,
            ),
            const SizedBox(width: 10),
            const Icon(Icons.volume_up_rounded, color: Colors.white, size: 21),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 56,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('${(volume * 100).round()}%', style: _subtitleStyle),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      minHeight: 4,
                      value: (volume / 1.5).clamp(0.0, 1.0).toDouble(),
                      color: AppColors.textSecondary,
                      backgroundColor: Colors.white12,
                    ),
                  ),
                ],
              ),
            ),
          ],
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
