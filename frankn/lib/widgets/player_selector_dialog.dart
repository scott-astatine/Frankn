import 'dart:async';
import 'package:flutter/material.dart';
import 'package:frankn/services/rtc_thin_client.dart';
import 'package:frankn/utils/utils.dart';
import 'package:frankn/utils/dc_msg_util.dart';
import 'package:frankn/widgets/cyber_alert_dialog.dart';

void showPlayerSelectorDialog(BuildContext context, RtcThinClient client) {
  showDialog(
    context: context,
    builder: (context) => _PlayerSelectorDialog(client: client),
  );
}

class _PlayerSelectorDialog extends StatefulWidget {
  final RtcThinClient client;
  const _PlayerSelectorDialog({required this.client});

  @override
  State<_PlayerSelectorDialog> createState() => _PlayerSelectorDialogState();
}

class _PlayerSelectorDialogState extends State<_PlayerSelectorDialog> {
  List<String> _players = [];
  String? _activePlayer;
  bool _isLoading = true;
  StreamSubscription? _sub;

  @override
  void initState() {
    super.initState();
    _sub = widget.client.genDcMsgStream.listen((msg) {
      if (!mounted) return;
      if (msg is HostMsgResponse) {
        final data = msg.data;
        if (data != null && data is Map && data.containsKey('players')) {
          setState(() {
            _players = List<String>.from(data['players'] ?? []);
            _activePlayer = data['active_player']?.toString();
            _isLoading = false;
          });
        }
      } else if (msg is HostMsgUnknown && msg.raw.containsKey('players')) {
        setState(() {
          _players = List<String>.from(msg.raw['players'] ?? []);
          _activePlayer = msg.raw['active_player']?.toString();
          _isLoading = false;
        });
      }
    });

    widget.client.sendDcMsg(const DcMsgListPlayers());
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _selectPlayer(String playerName) {
    widget.client.sendDcMsg(DcMsgSetActivePlayer(playerName: playerName));
    // Give it a moment to take effect, then request sync
    Future.delayed(const Duration(milliseconds: 300), () {
      widget.client.sendDcMsg(const DcMsgGetMediaStatus());
    });
    Navigator.pop(context);
  }

  String _cleanName(String raw) {
    return raw.replaceAll("org.mpris.MediaPlayer2.", "").toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return CyberAlertDialog(
      title: 'SELECT PLAYER',
      icon: Icons.monitor_outlined,
      content: _isLoading
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 22),
              child: Center(
                child: CircularProgressIndicator(
                  color: AppColors.accentSecondary,
                ),
              ),
            )
          : _players.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  'NO PLAYERS FOUND',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final player in _players)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _PlayerOption(
                      name: _cleanName(player),
                      active: player == _activePlayer,
                      onTap: () => _selectPlayer(player),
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
      ],
    );
  }
}

class _PlayerOption extends StatelessWidget {
  final String name;
  final bool active;
  final VoidCallback onTap;

  const _PlayerOption({
    required this.name,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.accentSecondary;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: active
                ? accent.withValues(alpha: 0.10)
                : const Color(0xFF0B0C10),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active ? accent.withValues(alpha: 0.55) : Colors.white12,
            ),
          ),
          child: Row(
            children: [
              Icon(
                active ? Icons.radio_button_checked : Icons.play_circle_outline,
                size: 19,
                color: active ? accent : AppColors.textSecondary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: active ? accent : Colors.white,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 13,
                  ),
                ),
              ),
              if (active) ...[
                const SizedBox(width: 8),
                Icon(Icons.check_rounded, color: accent, size: 18),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
