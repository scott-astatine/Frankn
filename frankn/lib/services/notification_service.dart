import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui';

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:frankn/services/isolate_protocol.dart';
import 'package:frankn/services/rtc_thin_client.dart';
import 'package:frankn/services/settings_service.dart';
import 'package:frankn/utils/dc_msg_util.dart';
import 'package:frankn/utils/utils.dart';
import 'package:open_filex/open_filex.dart';

/// Centralized notification manager for Frankn.
///
/// Owns all notification channels, non-colliding ID namespaces,
/// preference checks, display helpers, dismissals, and action routing for:
/// - Mirrored notifications from the host PC (`frankn_host_alerts`)
/// - File upload/download progress and completion (`frankn_file_transfers`)
/// - Folder sync progress and completion (`frankn_folder_sync`)
class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  static const String _actionPortName = 'frankn_notification_action_port';

  static const String channelHostAlerts = 'frankn_host_alerts';
  static const String channelFileTransfers = 'frankn_file_transfers';
  static const String channelFolderSync = 'frankn_folder_sync';

  static const String _groupMain = 'frankn_channel_group';
  static const String _groupTransfers = 'frankn_active_transfers_group';

  static ReceivePort? _receivePort;

  // Deterministic, non-overlapping notification ID ranges.
  static int hostAlertId(int rawId) {
    final seed = rawId != 0
        ? rawId.abs()
        : DateTime.now().millisecondsSinceEpoch;
    return 100000 + (seed % 100000);
  }

  static int downloadId(String transferId) =>
      200000 + (transferId.hashCode.abs() % 100000);

  static int uploadId(String transferId) =>
      300000 + (transferId.hashCode.abs() % 100000);

  static int syncId(String folderPath) =>
      400000 + (folderPath.hashCode.abs() % 100000);

  /// Initializes Awesome Notifications channels and action listeners.
  ///
  /// Only the UI isolate should pass [registerActionPort] = `true` so the
  /// background isolate does not overwrite the UI action port mapping.
  Future<void> initialize({
    bool requestPermissions = true,
    bool registerActionPort = true,
  }) async {
    if (registerActionPort && _receivePort == null) {
      _receivePort = ReceivePort();
      IsolateNameServer.removePortNameMapping(_actionPortName);
      IsolateNameServer.registerPortWithName(
        _receivePort!.sendPort,
        _actionPortName,
      );
      _receivePort!.listen((message) {
        if (message is! String) return;
        try {
          final Map<String, dynamic> msgMap = Map<String, dynamic>.from(
            jsonDecode(message),
          );
          final String action = (msgMap['action'] as String?) ?? '';
          final Map<String, dynamic>? payload = msgMap['payload'] != null
              ? Map<String, dynamic>.from(msgMap['payload'])
              : null;
          _dispatchAction(action, payload);
        } catch (e) {
          print("UI Isolate Notification action error: $e");
        }
      });
    }

    final soundEnabled = SettingsService().enableNotificationSound;
    final vibrationEnabled = SettingsService().enableNotificationVibration;

    await AwesomeNotifications().initialize(
      'resource://drawable/ic_notification',
      [
        NotificationChannel(
          channelGroupKey: _groupMain,
          channelKey: channelHostAlerts,
          channelName: 'Host Alerts',
          channelDescription: 'Notifications mirrored from the Frankn Host',
          defaultColor: AppColors.accentPrimary,
          ledColor: AppColors.accentPrimary,
          ledOnMs: 150,
          ledOffMs: 300,
          enableLights: true,
          playSound: soundEnabled,
          enableVibration: vibrationEnabled,
          vibrationPattern: Int64List.fromList([0, 120, 80, 120, 80, 250]),
          importance: NotificationImportance.High,
          channelShowBadge: true,
        ),
        NotificationChannel(
          channelGroupKey: _groupTransfers,
          channelKey: channelFileTransfers,
          channelName: 'File Transfers',
          channelDescription: 'File upload and download progress alerts',
          defaultColor: AppColors.accentSecondary,
          playSound: false,
          enableVibration: false,
          importance: NotificationImportance.Low,
          channelShowBadge: false,
        ),
        NotificationChannel(
          channelGroupKey: _groupTransfers,
          channelKey: channelFolderSync,
          channelName: 'Folder Sync',
          channelDescription: 'Folder sync progress and completion alerts',
          defaultColor: AppColors.accentSuccess,
          playSound: soundEnabled,
          enableVibration: vibrationEnabled,
          importance: NotificationImportance.Default,
          channelShowBadge: true,
        ),
      ],
      channelGroups: [
        NotificationChannelGroup(
          channelGroupKey: _groupMain,
          channelGroupName: 'Frankn Group',
        ),
        NotificationChannelGroup(
          channelGroupKey: _groupTransfers,
          channelGroupName: 'Active Transfers',
        ),
      ],
      debug: false,
    );

    await AwesomeNotifications().setListeners(
      onActionReceivedMethod: onActionReceivedMethod,
    );

    if (requestPermissions) {
      final isAllowed = await AwesomeNotifications().isNotificationAllowed();
      if (!isAllowed) {
        await AwesomeNotifications().requestPermissionToSendNotifications();
      }
    }
  }

  Future<void> dismiss(int id) async {
    await AwesomeNotifications().dismiss(id);
  }

  /// Displays a notification mirrored from the host PC.
  Future<void> showNotificationFromHost(HostMsgNotification msg) async {
    if (!SettingsService().enableHostNotifications) return;

    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: hostAlertId(msg.id),
        channelKey: channelHostAlerts,
        title: "${msg.appName}: ${msg.title}",
        body: msg.body,
        notificationLayout: NotificationLayout.Default,
        category: NotificationCategory.Message,
        payload: {'host_id': msg.id.toString()},
        color: AppColors.accentPrimary,
        backgroundColor: AppColors.surfaceSecondary,
      ),
      actionButtons: [
        NotificationActionButton(
          key: 'DISMISS',
          label: 'Dismiss',
          actionType: ActionType.DismissAction,
        ),
      ],
    );
  }

  /// Shows or updates a progress bar notification for file transfers.
  ///
  /// Non-dismissible while progress < 100%.
  Future<void> showProgressNotification(
    int id,
    String title,
    String body,
    double progress, {
    String? transferId,
  }) async {
    if (!SettingsService().enableTransferNotifications) return;

    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: id,
        channelKey: channelFileTransfers,
        groupKey: _groupTransfers,
        title: title,
        body: body,
        notificationLayout: progress >= 100
            ? NotificationLayout.Default
            : NotificationLayout.ProgressBar,
        progress: progress,
        category: NotificationCategory.Progress,
        color: AppColors.accentPrimary,
        backgroundColor: AppColors.surfaceSecondary,
        locked: progress < 100,
        payload: transferId != null ? {'transfer_id': transferId} : null,
      ),
      actionButtons: progress < 100
          ? [
              NotificationActionButton(
                key: 'CANCEL_TRANSFER',
                label: 'CANCEL',
                actionType: ActionType.KeepOnTop,
                color: AppColors.accentError,
              ),
            ]
          : [
              NotificationActionButton(
                key: 'DISMISS',
                label: 'DISMISS',
                actionType: ActionType.DismissAction,
              ),
            ],
    );
  }

  /// Shows a completion or failure notification for a file download.
  Future<void> showDownloadComplete(
    int id,
    String fileName,
    String filePath, {
    bool isFailed = false,
    String? customBody,
  }) async {
    if (!SettingsService().enableTransferNotifications) return;

    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: id,
        channelKey: channelFileTransfers,
        groupKey: _groupTransfers,
        title: isFailed
            ? "⚠ [DNLD_ERR] // $fileName"
            : "◈ [DNLD_DONE] // $fileName",
        body: customBody ??
            (isFailed
                ? "Integrity check failed for '$fileName'."
                : "'$fileName' downloaded successfully."),
        notificationLayout: NotificationLayout.Default,
        category: NotificationCategory.Status,
        payload: {'file_path': filePath},
        color: isFailed ? AppColors.accentError : AppColors.accentSuccess,
        backgroundColor: AppColors.surfaceSecondary,
      ),
      actionButtons: isFailed
          ? [
              NotificationActionButton(
                key: 'DISMISS',
                label: 'DISMISS',
                actionType: ActionType.DismissAction,
              ),
            ]
          : [
              NotificationActionButton(
                key: 'OPEN_FILE',
                label: 'OPEN',
                actionType: ActionType.Default,
              ),
              NotificationActionButton(
                key: 'DISMISS',
                label: 'DISMISS',
                actionType: ActionType.DismissAction,
              ),
            ],
    );
  }

  /// Shows a completion or failure notification for a file upload.
  Future<void> showUploadComplete(
    int id,
    String fileName, {
    bool isFailed = false,
    String? customBody,
  }) async {
    if (!SettingsService().enableTransferNotifications) return;

    await dismiss(id);
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: id,
        channelKey: channelFileTransfers,
        groupKey: _groupTransfers,
        title: isFailed
            ? "⚠ [UPLD_ERR] // $fileName"
            : "◈ [UPLD_DONE] // $fileName",
        body: customBody ??
            (isFailed
                ? "'$fileName' failed to upload."
                : "'$fileName' uploaded successfully."),
        notificationLayout: NotificationLayout.Default,
        category: NotificationCategory.Status,
        color: isFailed ? AppColors.accentError : AppColors.accentSuccess,
        backgroundColor: AppColors.surfaceSecondary,
      ),
      actionButtons: [
        NotificationActionButton(
          key: 'DISMISS',
          label: 'DISMISS',
          actionType: ActionType.DismissAction,
        ),
      ],
    );
  }

  /// Shows or updates a progress bar notification for a folder sync session.
  Future<void> showSyncNotification({
    required int id,
    required String folderName,
    required String folderPath,
    required int completedItems,
    required int totalItems,
    required String totalSize,
    required String currentFile,
    required double progress,
    bool isComplete = false,
  }) async {
    if (!SettingsService().enableTransferNotifications) return;

    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: id,
        channelKey: channelFolderSync,
        groupKey: _groupTransfers,
        title: isComplete
            ? "◈ [SYNC_DONE] // $folderName"
            : "⇅ [SYNC_RUN] // $folderName",
        body: isComplete
            ? "$totalItems items synced ($totalSize)"
            : "${(progress * 100).toStringAsFixed(1)}% ($completedItems/$totalItems) - $currentFile",
        notificationLayout: isComplete
            ? NotificationLayout.Default
            : NotificationLayout.ProgressBar,
        progress: progress * 100,
        summary: folderPath,
        category: isComplete
            ? NotificationCategory.Status
            : NotificationCategory.Progress,
        color: isComplete ? AppColors.accentSuccess : AppColors.accentPrimary,
        backgroundColor: AppColors.surfaceSecondary,
        locked: !isComplete,
        payload: {'sync_pair_id': folderPath},
      ),
      actionButtons: isComplete
          ? [
              NotificationActionButton(
                key: 'DISMISS',
                label: 'DISMISS',
                actionType: ActionType.DismissAction,
              ),
            ]
          : [
              NotificationActionButton(
                key: 'CANCEL_SYNC',
                label: 'CANCEL',
                actionType: ActionType.KeepOnTop,
                color: AppColors.accentError,
              ),
            ],
    );
  }
}

Future<void> _dispatchAction(
  String action,
  Map<String, dynamic>? payload, {
  String? channelKey,
}) async {
  if (action == 'OPEN_FILE' ||
      (channelKey == NotificationService.channelFileTransfers &&
          payload?.containsKey('file_path') == true)) {
    final filePath = payload?['file_path'];
    if (filePath != null) {
      await OpenFilex.open(filePath);
    }
  } else if (action == 'CANCEL_TRANSFER') {
    final tid = payload?['transfer_id'];
    if (tid != null) {
      RtcThinClient().sendIntent(IsolateAction.cancelTransfer, {'id': tid});
    }
  } else if (action == 'CANCEL_SYNC') {
    final pairId = payload?['sync_pair_id'];
    RtcThinClient().sendIntent(IsolateAction.stopSync, {'id': pairId});
  }
}

/// Top-level Awesome Notifications action handler.
@pragma("vm:entry-point")
Future<void> onActionReceivedMethod(ReceivedAction receivedAction) async {
  final SendPort? sendPort = IsolateNameServer.lookupPortByName(
    NotificationService._actionPortName,
  );

  if (sendPort != null) {
    sendPort.send(
      jsonEncode({
        'action': receivedAction.buttonKeyPressed,
        'payload': receivedAction.payload,
        'channelKey': receivedAction.channelKey,
        'id': receivedAction.id,
      }),
    );
  } else {
    await _dispatchAction(
      receivedAction.buttonKeyPressed,
      receivedAction.payload,
      channelKey: receivedAction.channelKey,
    );
  }
}
