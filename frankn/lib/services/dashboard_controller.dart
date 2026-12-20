import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:frankn/services/client_rtc/rtc.dart';
import 'package:frankn/services/rtc_thin_client.dart';
import 'package:frankn/utils/dc_msg_util.dart';
import 'package:frankn/utils/utils.dart';

/// Single ChangeNotifier owning all live state and subscriptions for FranknDashboard.
///
/// Centralizes telemetry history, ping RTT, live Host status (Wi-Fi/BT/lock/sink/Dohee),
/// media playback state + ambient album-art glow color, and dock status indicators
/// with deterministic cleanup on dispose.
class DashboardController extends ChangeNotifier {
  final RtcThinClient client;

  static const int maxHistoryPoints = 24;
  static const Color defaultAmbientColor = Color(0xFFEC4899);

  // Telemetry state
  bool hasTelemetry = false;
  double cpuLoad = 0.0;
  double cpuTemp = 0.0;
  double usedMemGb = 0.0;
  double totalMemGb = 0.0;
  int pingMs = 0;

  final List<double> cpuHistory = [];
  final List<double> tempHistory = [];
  final List<double> ramHistory = [];
  final List<double> pingHistory = [];

  // Host system status state
  bool wifiEnabled = false;
  bool bluetoothEnabled = false;
  bool isLocked = false;
  String? activeSinkName;
  bool doheeEnabled = false;

  // Volume state (0.0 .. 1.5 boost)
  double volume = 0.5;
  double _volumeBeforeMute = 0.5;
  bool isDraggingVolume = false;

  // Media state
  bool mediaIsPlaying = false;
  String? mediaTitle;
  String? mediaArtist;
  String? mediaPlayerName;
  String? mediaArtData;
  double mediaPosition = 0.0; // microseconds
  double mediaLength = 1.0; // microseconds
  bool isDraggingScrubber = false;
  Color ambientColor = defaultAmbientColor;
  String? _lastSampledArtKey;

  // Dock status indicators
  bool get hasActiveSsh => client.activeSshController != null;
  bool get hasCameraAvailable =>
      RtcClient().capabilityInventory.byCapability('camera').isNotEmpty;

  double get ramRatio =>
      totalMemGb > 0 ? (usedMemGb / totalMemGb).clamp(0.0, 1.0) : 0.0;
  double get cpuRatio => (cpuLoad / 100.0).clamp(0.0, 1.0);
  double get tempRatio => (cpuTemp / 100.0).clamp(0.0, 1.0);
  double get pingRatio => (pingMs / 150.0).clamp(0.0, 1.0);

  StreamSubscription? _dcSub;
  Timer? _pingTimer;
  Timer? _volumeDebounce;
  int? _lastPingTime;
  bool _disposed = false;

  DashboardController(this.client) {
    _dcSub = client.genDcMsgStream.listen(_handleHostMessage);
    RtcClient().capabilityInventory.addListener(_onInventoryChanged);

    // Fetch initial snapshots
    client.sendDcMsg(const DcMsgGetMediaStatus());
    client.sendDcMsg(const DcMsgGetNetworkStatus());
    _sendPing();

    _pingTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _sendPing(),
    );
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _onInventoryChanged() => _notify();

  void _pushSample(List<double> list, double value) {
    list.add(value);
    if (list.length > maxHistoryPoints) {
      list.removeAt(0);
    }
  }

  void _sendPing() {
    if (client.currentHostState == HostConnectionState.authenticated) {
      _lastPingTime = DateTime.now().millisecondsSinceEpoch;
      client.sendDcMsg(const DcMsgPing());
    }
  }

  void _handleHostMessage(HostMessage msg) {
    if (msg is HostMsgTelemetry) {
      cpuLoad = msg.cpuLoad;
      cpuTemp = msg.cpuTemp;
      usedMemGb = msg.usedMem / (1024 * 1024 * 1024);
      totalMemGb = msg.totalMem / (1024 * 1024 * 1024);
      hasTelemetry = true;

      _pushSample(cpuHistory, cpuLoad.clamp(0.0, 100.0));
      _pushSample(tempHistory, cpuTemp.clamp(0.0, 105.0));
      _pushSample(ramHistory, ramRatio * 100.0);
      _notify();
    } else if (msg is HostMsgSystemStatus) {
      wifiEnabled = msg.wifiEnabled;
      bluetoothEnabled = msg.bluetoothEnabled;
      isLocked = msg.isLocked;
      activeSinkName = msg.activeSinkName;
      doheeEnabled = msg.doheeEnabled;
      if (!isDraggingVolume && msg.volume != null) {
        volume = msg.volume!.clamp(0.0, 1.5);
      }
      _notify();
    } else if (msg is HostMsgMediaUpdate) {
      final rawMetadata = msg.metadata;
      if (rawMetadata.contains(' - ')) {
        final parts = rawMetadata.split(' - ');
        mediaTitle = parts[0];
        mediaArtist = parts.sublist(1).join(' - ');
      } else {
        mediaTitle = rawMetadata;
        mediaArtist = msg.playerName.split('.').last;
      }
      mediaPlayerName = msg.playerName;
      mediaIsPlaying = msg.playing;
      if (!isDraggingScrubber) {
        mediaPosition = msg.position;
      }
      mediaLength = msg.length > 0 ? msg.length : 1.0;
      if (!isDraggingVolume && msg.volume >= 0) {
        volume = msg.volume.clamp(0.0, 1.5);
      }

      if (msg.artData != mediaArtData) {
        mediaArtData = msg.artData;
        _updateAmbientColor(mediaArtData);
      }
      _notify();
    } else if (msg is HostMsgResponse) {
      final data = msg.data;
      if (data is Map) {
        if (data['response'] == 'Pong' && _lastPingTime != null) {
          pingMs = (DateTime.now().millisecondsSinceEpoch - _lastPingTime!)
              .clamp(0, 9999);
          _lastPingTime = null;
          _pushSample(pingHistory, pingMs.toDouble());
          _notify();
        } else if (data.containsKey('wifi_enabled') ||
            data.containsKey('bluetooth_enabled')) {
          if (data['wifi_enabled'] is bool) {
            wifiEnabled = data['wifi_enabled'] as bool;
          }
          if (data['bluetooth_enabled'] is bool) {
            bluetoothEnabled = data['bluetooth_enabled'] as bool;
          }
          _notify();
        } else if (data['devices'] is List) {
          for (final dev in data['devices'] as List) {
            if (dev is Map && dev['is_active'] == true) {
              activeSinkName = dev['name']?.toString();
              if (!isDraggingVolume && dev['volume'] is num) {
                volume = (dev['volume'] as num).toDouble().clamp(0.0, 1.5);
              }
              _notify();
              break;
            }
          }
        }
      }
    }
  }

  Future<void> _updateAmbientColor(String? art) async {
    if (art == null || art.isEmpty) {
      _lastSampledArtKey = null;
      ambientColor = defaultAmbientColor;
      _notify();
      return;
    }

    final key = art.length > 64 ? '${art.length}:${art.substring(0, 64)}' : art;
    if (key == _lastSampledArtKey) return;
    _lastSampledArtKey = key;

    try {
      Uint8List? bytes;
      if (art.startsWith('http://') || art.startsWith('https://')) {
        final httpClient = HttpClient();
        final req = await httpClient.getUrl(Uri.parse(art));
        final resp = await req.close();
        if (resp.statusCode == 200) {
          final builder = BytesBuilder(copy: false);
          await for (final chunk in resp) {
            builder.add(chunk);
          }
          bytes = builder.takeBytes();
        }
        httpClient.close();
      } else if (art.startsWith('file://')) {
        final file = File(art.replaceFirst('file://', ''));
        if (await file.exists()) {
          bytes = await file.readAsBytes();
        }
      } else {
        bytes = base64Decode(art);
      }

      if (bytes == null || bytes.isEmpty || _disposed) return;

      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 24,
        targetHeight: 24,
      );
      final frame = await codec.getNextFrame();
      final byteData = await frame.image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      frame.image.dispose();
      codec.dispose();

      if (byteData == null || _disposed) return;

      double sumR = 0, sumG = 0, sumB = 0, totalWeight = 0;
      final data = byteData.buffer.asUint8List();
      for (int i = 0; i + 3 < data.length; i += 4) {
        final r = data[i].toDouble();
        final g = data[i + 1].toDouble();
        final b = data[i + 2].toDouble();
        final a = data[i + 3].toDouble();
        if (a < 128) continue;

        final maxC = [r, g, b].reduce((x, y) => x > y ? x : y);
        final minC = [r, g, b].reduce((x, y) => x < y ? x : y);
        final sat = maxC > 0 ? (maxC - minC) / maxC : 0.0;
        final lum = maxC / 255.0;
        // Favor saturated, non-black pixels for a vivid ambient glow
        final weight = (sat * 3.0 + 0.1) * (lum > 0.12 ? 1.0 : 0.15);
        sumR += r * weight;
        sumG += g * weight;
        sumB += b * weight;
        totalWeight += weight;
      }

      if (totalWeight > 0 && !_disposed) {
        final color = Color.fromARGB(
          255,
          (sumR / totalWeight).round().clamp(0, 255),
          (sumG / totalWeight).round().clamp(0, 255),
          (sumB / totalWeight).round().clamp(0, 255),
        );
        final hsl = HSLColor.fromColor(color);
        ambientColor = hsl
            .withSaturation(hsl.saturation.clamp(0.45, 0.9))
            .withLightness(hsl.lightness.clamp(0.38, 0.58))
            .toColor();
        _notify();
      }
    } catch (_) {
      // Keep previous or fallback ambient color silently
    }
  }

  // ========== ACTIONS ==========

  void toggleWifi() {
    wifiEnabled = !wifiEnabled;
    client.sendDcMsg(DcMsgToggleRadio(radio: 'wifi', state: wifiEnabled));
    _notify();
  }

  void toggleBluetooth() {
    bluetoothEnabled = !bluetoothEnabled;
    client.sendDcMsg(
      DcMsgToggleRadio(radio: 'bluetooth', state: bluetoothEnabled),
    );
    _notify();
  }

  void toggleLock() {
    if (isLocked) {
      isLocked = false;
      client.sendDcMsg(const DcMsgUnlockScreen());
    } else {
      isLocked = true;
      client.sendDcMsg(const DcMsgLockScreen());
    }
    _notify();
  }

  void onVolumeChanged(double newVolume) {
    isDraggingVolume = true;
    volume = newVolume.clamp(0.0, 1.5);
    _notify();

    _volumeDebounce?.cancel();
    _volumeDebounce = Timer(const Duration(milliseconds: 60), () {
      client.sendDcMsg(DcMsgSetVolume(level: volume));
    });
  }

  void onVolumeChangeEnd(double finalVolume) {
    isDraggingVolume = false;
    volume = finalVolume.clamp(0.0, 1.5);
    _volumeDebounce?.cancel();
    client.sendDcMsg(DcMsgSetVolume(level: volume));
    _notify();
  }

  void toggleMute() {
    if (volume > 0.01) {
      _volumeBeforeMute = volume;
      volume = 0.0;
    } else {
      volume = _volumeBeforeMute > 0.01 ? _volumeBeforeMute : 0.5;
    }
    client.sendDcMsg(DcMsgSetVolume(level: volume));
    _notify();
  }

  void onScrubChanged(double value) {
    isDraggingScrubber = true;
    mediaPosition = value.clamp(0.0, mediaLength);
    _notify();
  }

  void onScrubEnd(double value) {
    isDraggingScrubber = false;
    mediaPosition = value.clamp(0.0, mediaLength);
    client.sendDcMsg(DcMsgSeek(position: mediaPosition.toInt()));
    _notify();
  }

  void seekRelative(int seconds) {
    final target = (mediaPosition + seconds * 1000000).clamp(0.0, mediaLength);
    mediaPosition = target;
    client.sendDcMsg(DcMsgSeek(position: target.toInt()));
    _notify();
  }

  void refreshDockStatus() => _notify();

  @override
  void dispose() {
    _disposed = true;
    _pingTimer?.cancel();
    _volumeDebounce?.cancel();
    _dcSub?.cancel();
    RtcClient().capabilityInventory.removeListener(_onInventoryChanged);
    super.dispose();
  }
}
