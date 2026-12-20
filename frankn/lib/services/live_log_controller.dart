import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:frankn/services/logging/frankn_log_frame.dart';
import 'package:frankn/services/rtc_thin_client.dart';

enum LiveLogSheetMode { collapsed, expanded, hidden }

/// Shared ChangeNotifier managing structured live logs across HomeScreen views
/// (both the starting Host List / Identity Hub and the active Dashboard).
class LiveLogController extends ChangeNotifier {
  final RtcThinClient client;
  static const int maxLogs = 120;

  final List<FranknLogFrame> logFrames = [];
  LogCategory? selectedLogCategory;
  bool logsPaused = false;
  LiveLogSheetMode sheetMode = LiveLogSheetMode.collapsed;

  bool get isHidden => sheetMode == LiveLogSheetMode.hidden;

  StreamSubscription<FranknLogFrame>? _logFrameSub;
  StreamSubscription<List<FranknLogFrame>>? _logBatchSub;
  StreamSubscription<String>? _logSub;
  bool _disposed = false;

  LiveLogController(this.client) {
    _logFrameSub = client.logFrameStream.listen(_handleLogFrame);
    _logBatchSub = client.logBatchStream.listen(_handleLogBatch);
    _logSub = client.logStream.listen(_handleRawLog);

    client.subscribeLogs(minLevel: LogLevel.debug);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _handleLogBatch(List<FranknLogFrame> batch) {
    if (logsPaused) return;
    logFrames
      ..clear()
      ..addAll(batch.reversed.take(maxLogs));
    _notify();
  }

  void _handleLogFrame(FranknLogFrame frame) {
    if (logsPaused) return;
    logFrames.insert(0, frame);
    if (logFrames.length > maxLogs) logFrames.removeLast();
    _notify();
  }

  void _handleRawLog(String message) {
    if (logsPaused) return;
    logFrames.insert(
      0,
      FranknLogFrame(
        timestampMs: DateTime.now().millisecondsSinceEpoch,
        level: LogLevel.info,
        category: LogCategory.webrtc,
        subsystem: 'APP',
        message: message,
      ),
    );
    if (logFrames.length > maxLogs) logFrames.removeLast();
    _notify();
  }

  List<FranknLogFrame> get filteredLogFrames {
    if (selectedLogCategory == null) return logFrames;
    return logFrames
        .where((f) => f.category == selectedLogCategory)
        .toList(growable: false);
  }

  void setLogCategory(LogCategory? category) {
    selectedLogCategory = category;
    client.subscribeLogs(
      categories: category != null ? {category} : null,
      minLevel: LogLevel.debug,
    );
    _notify();
  }

  void toggleLogsPaused() {
    logsPaused = !logsPaused;
    _notify();
  }

  void setSheetMode(LiveLogSheetMode mode) {
    if (sheetMode == mode) return;
    sheetMode = mode;
    _notify();
  }

  void clearLogs() {
    logFrames.clear();
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _logFrameSub?.cancel();
    _logBatchSub?.cancel();
    _logSub?.cancel();
    client.unsubscribeLogs();
    super.dispose();
  }
}
