part of 'rtc.dart';

/// Mixin for RtcClient that handles incoming messages and routes them.
mixin RtcMessageHandler on RtcClientBase {
  // Transfer tracking
  final Map<String, int> _totalSizes = {};
  final Map<String, int> _receivedSizes = {};
  final Map<String, IOSink> _activeSinks = {};
  final Map<String, String> _tempPaths = {};
  final Map<String, String> _expectedHashes = {};

  final Map<String, String> _downloadTargetDirs = {};
  final Map<String, bool> _showNotificationMap = {};
  final Map<String, int> _transferStartTimes = {};
  final Map<String, int> _lastNotificationUpdateTime = {};

  // Album art tracking
  String? _lastArtSig;
  String? _lastArtLocalPath;
  String? _currentArtTransferId;
  HostMsgMediaUpdate? _lastMediaUpdate;

  // Background Ping/RTT tracking
  Timer? _bgPingTimer;
  int? _lastPingTime;
  int _lastPingMs = 0;
  int? _lastSuccessfulPongTime;

  Future<void> _handleOpaqueResponse(HostMsgOpaqueResponse msg) async {
    final client = this as RtcClient;
    final activeAttempt = client.activeAttempt;
    if (activeAttempt == null || activeAttempt.isDisposed) {
      log("[AUTH] Ignored OPAQUE response: No active connection attempt.");
      return;
    }

    final elapsed = activeAttempt.elapsedMs;
    log(
      "[AUTH] [G${activeAttempt.generationId}] [$elapsed] OPAQUE response received.",
    );
    if (msg.attemptId != activeAttempt.authAttempt.opaqueAttemptId) {
      activeAttempt.authAttempt.clearOpaqueState();
      activeAttempt.authAttempt.updateState(AuthState.failed);
      isAuthFailed = true;
      log('[AUTH] Discarded OPAQUE response for a different login attempt.');
      return;
    }
    final handle = activeAttempt.authAttempt.opaqueHandle;
    if (handle == null) return;
    activeAttempt.authAttempt.updateState(AuthState.derivingCredential);
    try {
      final result = FranknOpaqueClient().finish(
        handle: handle,
        response: msg.response,
      );
      if (client.activeAttempt != activeAttempt || activeAttempt.isDisposed) {
        return;
      }
      activeAttempt.authAttempt.opaqueHandle = null;
      activeAttempt.authAttempt.sessionCredential = result.credential;
      activeAttempt.authAttempt.updateState(AuthState.sendingResponse);
      sendHostMessage(
        ClientMsgOpaqueFinish(
          attemptId: activeAttempt.authAttempt.opaqueAttemptId,
          finalization: result.finalization,
        ).toJson(),
      );
    } catch (_) {
      activeAttempt.authAttempt.clearOpaqueState();
      activeAttempt.authAttempt.updateState(AuthState.failed);
      isAuthFailed = true;
      log("[AUTH] OPAQUE authentication failed locally.");
    }
  }

  void _handleAuthSuccess(HostMsgAuthSuccess msg) {
    final client = this as RtcClient;
    final activeAttempt = client.activeAttempt;
    if (activeAttempt == null || activeAttempt.isDisposed) {
      log("[AUTH] Ignored auth_success: No active connection attempt.");
      return;
    }

    if (msg.attemptId != activeAttempt.authAttempt.opaqueAttemptId) {
      log('[AUTH] Ignored auth_success for a different login attempt.');
      return;
    }

    final elapsed = activeAttempt.elapsedMs;
    final credential = activeAttempt.authAttempt.sessionCredential;
    if (credential == null) {
      log("[AUTH] Ignored auth_success without a completed OPAQUE exchange.");
      return;
    }
    isAuthFailed = false;
    AuthService().setToken(credential);
    activeAttempt.authAttempt.sessionCredential = null;
    activeAttempt.authAttempt.updateState(AuthState.authenticated);

    _lastSuccessfulPongTime = DateTime.now().millisecondsSinceEpoch;
    client.homeDir = msg.homeDir;
    updateHostState(HostConnectionState.authenticated);
    log(
      "[AUTH] [G${activeAttempt.generationId}] [$elapsed] AUTH SUCCESS. Session Token acquired. Home directory: ${msg.homeDir}",
    );
    _startBgPingTimer();
  }

  void _startBgPingTimer() {
    _bgPingTimer?.cancel();
    _lastSuccessfulPongTime = DateTime.now().millisecondsSinceEpoch;
    _bgPingTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      final client = this as RtcClient;
      if (client.currentHostState == HostConnectionState.authenticated) {
        final now = DateTime.now().millisecondsSinceEpoch;

        // Timeout detection: 15 seconds (3 missed heartbeats)
        if (_lastSuccessfulPongTime != null &&
            (now - _lastSuccessfulPongTime!) > 15000) {
          log("Heartbeat lost. Neural link severed.");
          _stopBgPingTimer();
          updateHostState(HostConnectionState.disconnected);
          return;
        }

        _lastPingTime = now;
        client.sendDcMsg(const DcMsgPing());
      }
    });
  }

  void _stopBgPingTimer() {
    _bgPingTimer?.cancel();
    _bgPingTimer = null;
    _lastSuccessfulPongTime = null;
  }

  void _handleAuthFailed(HostMsgAuthFailed msg) {
    final activeAttempt = (this as RtcClient).activeAttempt;
    activeAttempt?.authAttempt.clearOpaqueState();
    AuthService().clearToken();
    isAuthFailed = true;
    lastFailureReason = msg.error;
    updateHostState(HostConnectionState.failed);
    log("AUTH FAILED: Host rejected OPAQUE authentication.");
  }

  void _handleBinaryChunk(Uint8List chunk) async {
    final magic = chunk[0];
    if (magic != 0x01) return;

    // Fixed 50-byte header format:
    // [magic:1][id:36][offset:8][seq:4][flags:1][data:...]
    if (chunk.length < 50) return;

    final idBytes = chunk.sublist(1, 37);
    final id = ascii.decode(idBytes);

    // Parse absolute offset and sequence for progress tracking
    final offsetBytes = chunk.sublist(37, 45);
    final offset = ByteData.view(offsetBytes.buffer).getUint64(0);

    // final seqBytes = chunk.sublist(45, 49);
    // final seq = ByteData.view(seqBytes.buffer).getUint32(0);

    // final flags = chunk[49];
    final data = chunk.sublist(50);

    final sink = _activeSinks[id];
    if (sink != null) {
      sink.add(data);
      _receivedSizes[id] = offset + data.length;

      final currentTotal = _receivedSizes[id]!;
      final totalSize = _totalSizes[id] ?? 1;
      final progress = (currentTotal / totalSize).clamp(0.0, 1.0);

      // Throttled UI Update: Only emit progress every 256KB or on completion
      if (currentTotal % (256 * 1024) < chunk.length ||
          currentTotal == totalSize) {
        transferProgressController.add(
          TransferProgressUpdate(
            id: id,
            progress: progress,
            bytesSent: currentTotal,
            totalBytes: totalSize,
          ),
        );

        // Forward progress event to the Background Isolate for sync monitoring
        final progMsg = IsolateMsg(
          type: IsolateType.event,
          action: IsolateAction.transferProgress,
          payload: TransferProgressUpdate(
            id: id,
            progress: progress,
            bytesSent: currentTotal,
            totalBytes: totalSize,
          ).toJson(),
        );
        FlutterForegroundTask.sendDataToTask(progMsg.toJson());
      }

      // Update notification: Throttled to 500ms (2Hz) to prevent CPU starvation
      if (_showNotificationMap[id] ?? true) {
        final now = DateTime.now().millisecondsSinceEpoch;
        final lastUpdate = _lastNotificationUpdateTime[id] ?? 0;
        final isComplete = currentTotal == totalSize;

        if (isComplete || now - lastUpdate > 500) {
          _lastNotificationUpdateTime[id] = now;

          final startTime = _transferStartTimes[id] ?? now;
          final timeDiffSec = (now - startTime) / 1000.0;

          final double speed = timeDiffSec > 0.1
              ? currentTotal / timeDiffSec
              : 0.0;
          final double etaSec = speed > 1024
              ? (totalSize - currentTotal) / speed
              : 0.0;

          String etaStr = "Calculating...";
          if (etaSec > 0) {
            if (etaSec < 60) {
              etaStr = "⧗ ${etaSec.toStringAsFixed(0)}s remaining";
            } else {
              final minutes = etaSec ~/ 60;
              final seconds = (etaSec % 60).toInt();
              etaStr = "⧗ ${minutes}m ${seconds}s remaining";
            }
          } else if (isComplete) {
            etaStr = "⧗ Complete";
          }

          final String speedStr = "${FileUtils.formatSize(speed.toInt())}/s";

          NotificationService().showProgressNotification(
            NotificationService.downloadId(id),
            "⇩ [DNLD_RUN] // ${(progress * 100).toStringAsFixed(1)}%",
            "⇄ $speedStr | $etaStr | ⛃ ${FileUtils.formatSize(currentTotal)} / ${FileUtils.formatSize(totalSize)}",
            progress * 100,
            transferId: id,
          );
        }
      }
    }
  }

  void _handleDownloadEnd(HostMsgDownloadEnd msg) async {
    final transferId = msg.id;
    NotificationService().dismiss(NotificationService.downloadId(transferId));

    final sink = _activeSinks.remove(transferId);
    final tempPath = _tempPaths.remove(transferId);

    if (sink == null || tempPath == null) {
      log("WARN: DownloadEnd for unknown transfer ID $transferId — ignoring.");
      return;
    }

    await sink.flush();
    await sink.close();

    final fileName = activeFileNames.remove(transferId);
    if (fileName == null) {
      log("WARN: DownloadEnd for $transferId has no registered file name.");
      transferProgressController.add(
        TransferProgressFailed(
          id: transferId,
          error: 'No file name registered',
        ),
      );
      return;
    }

    // Emit completion event
    transferProgressController.add(
      TransferProgressComplete(
        id: transferId,
        finalPath: tempPath,
        fileName: fileName,
      ),
    );

    final file = File(tempPath);

    String? expectedHash = _expectedHashes.remove(transferId);
    if (msg.hash.isNotEmpty) {
      expectedHash = msg.hash;
    }

    if (expectedHash != null && expectedHash.isNotEmpty) {
      final bytes = await file.readAsBytes();
      final digest = sha256.convert(bytes).toString();

      if (digest != expectedHash) {
        log(
          "FS ERROR: Hash mismatch for $fileName (Got: $digest, Expected: $expectedHash)",
        );
        NotificationService().showDownloadComplete(
          NotificationService.downloadId(transferId),
          fileName,
          tempPath,
          isFailed: true,
          customBody: "Integrity check failed for $fileName",
        );
        return;
      }
    }

    // Success! Relocate to final destination if a target directory was provided
    final targetDir = _downloadTargetDirs.remove(transferId);
    String finalPath = tempPath;

    if (targetDir != null && targetDir.isNotEmpty) {
      final destPath = "$targetDir/$fileName";
      try {
        await _moveFile(file, destPath);
        finalPath = destPath;
        log("FS: Download Complete. File saved to: $finalPath");
      } catch (e) {
        log("FS ERROR: Failed to relocate $fileName to $destPath: $e");
      }
    } else {
      log("FS: Temporary Download Complete. File kept at: $finalPath");
    }

    if (_showNotificationMap.remove(transferId) ?? true) {
      NotificationService().showDownloadComplete(
        NotificationService.downloadId(transferId),
        fileName,
        finalPath,
      );
    } else {
      // Internal system download (e.g. album art)
      if (transferId == _currentArtTransferId) {
        _lastArtLocalPath = "file://$finalPath";
        log("FS: Album Art cached: $finalPath");

        // Force a UI refresh by re-broadcasting/updating the media state immediately!
        if (_lastMediaUpdate != null) {
          _handleMediaUpdate(_lastMediaUpdate!);
        }
      }
    }

    genDcMsgController.add(
      HostMsgDownloadEnd.fromJson(
        {
              'type': 'download_end',
              'file_name': fileName,
              'temp_path': tempPath,
              'final_path': finalPath,
              'id': transferId,
              'completed': expectedHash != null,
            }
            as Map<String, dynamic>,
      ),
    );

    // Forward download completion to the Background Isolate to resolve active sync waits
    final endMsg = IsolateMsg(
      type: IsolateType.event,
      action: IsolateAction.downloadEnd,
      payload: {'id': transferId},
    );
    FlutterForegroundTask.sendDataToTask(endMsg.toJson());
  }

  void _handleDownloadStart(HostMsgDownloadStart msg) {
    final String transferId = msg.id;
    final fileName = msg.fileName;
    final tempDir = globalTempDir;
    final tempFile = File('${tempDir.path}/$transferId.part');

    // Initialize tracking
    _totalSizes[transferId] = msg.totalSize;
    _receivedSizes[transferId] = msg.offset;
    _transferStartTimes[transferId] = DateTime.now().millisecondsSinceEpoch;

    // Show initial notification if requested
    if (_showNotificationMap[transferId] ?? true) {
      final String sizeInfo =
          "${FileUtils.formatSize(_receivedSizes[transferId] ?? 0)} / ${FileUtils.formatSize(_totalSizes[transferId] ?? 0)}";
      NotificationService().showProgressNotification(
        NotificationService.downloadId(transferId),
        "⇩ [DNLD_RUN] // 0.0% Completed [□□□□□□□□□□]",
        "⇄ 0 B/s  |  ⧗ Calculating...  |  ⛃ $sizeInfo",
        0.0,
        transferId: transferId,
      );
    }

    // For resume-aware downloads, the host tells us what offset it started from.
    // We open the file in append mode if resuming, or create fresh.
    final hostOffset = msg.offset;
    if (hostOffset > 0 && tempFile.existsSync()) {
      // Resuming — append to existing partial file
      _activeSinks[transferId] = tempFile.openWrite(mode: FileMode.append);
    } else {
      // Fresh start — create/truncate
      if (tempFile.existsSync()) tempFile.deleteSync();
      _activeSinks[transferId] = tempFile.openWrite();
    }

    _tempPaths[transferId] = tempFile.path;
    activeFileNames[transferId] = fileName;

    if (msg.hash != null) {
      _expectedHashes[transferId] = msg.hash!;
    }
    genDcMsgController.add(msg);

    // Forward download start to the Background Isolate
    final startMsg = IsolateMsg(
      type: IsolateType.event,
      action: IsolateAction.downloadStart,
      payload: {'id': transferId},
    );
    FlutterForegroundTask.sendDataToTask(startMsg.toJson());
  }

  void _handleHostResponse(HostMsgResponse msg) {
    genDcMsgController.add(msg);
    _lastSuccessfulPongTime = DateTime.now().millisecondsSinceEpoch;

    if (msg.data != null && msg.data is Map) {
      final response = msg.data['response'];
      if (response == 'Pong') {
        if (_lastPingTime != null) {
          _lastPingMs = DateTime.now().millisecondsSinceEpoch - _lastPingTime!;
          _lastPingTime = null;
        }
      } else {
        log("Host Response: ${msg.data}");
      }
    }
  }

  void _handleMediaUpdate(HostMsgMediaUpdate msg) async {
    _lastMediaUpdate = msg;
    final artStr = msg.artData;
    String? localArtPath;

    if (artStr != null && artStr.startsWith('frankn-fs://')) {
      if (artStr == _lastArtSig) {
        // Signature matches. It's the same song.
        if (_lastArtLocalPath != null) {
          // Download finished previously
          localArtPath = _lastArtLocalPath;
        }
      } else {
        // New signature detected (song changed).

        // 1. Delete the previous album art file from the cache
        if (_lastArtLocalPath != null) {
          try {
            final oldPath = _lastArtLocalPath!.replaceAll('file://', '');
            final oldFile = File(oldPath);
            if (oldFile.existsSync()) oldFile.deleteSync();
          } catch (e) {
            log("FS: Failed to delete old album art: $e");
          }
        }

        // 2. Update state
        _lastArtSig = artStr;
        _lastArtLocalPath = null;

        final remotePath = artStr.replaceAll('frankn-fs://', '');
        final uuid = const Uuid().v4();
        _currentArtTransferId = uuid;

        // 3. Setup the Transfer Engine mapping
        // We pass the actual cache directory so DownloadEnd relocates it properly
        _downloadTargetDirs[uuid] = globalTempDir.path;
        _expectedHashes[uuid] = ''; // Ignore hash verification
        _showNotificationMap[uuid] = false; // Silent download

        // 4. Initiate download
        sendToChannel(
          (this as RtcClient).currentHost?.fsDC,
          jsonEncode(
            ClientMsgDownloadInit(
              id: uuid,
              path: remotePath,
              resumeOffset: 0,
            ).toJson(),
          ),
          "FS",
        );
      }
    }

    final media = localArtPath != null
        ? msg.copyWith(artData: localArtPath)
        : msg;

    franknAudioHandlerInstance?.updateMediaState(
      isPlaying: media.playing,
      title: media.metadata.contains(" - ")
          ? media.metadata.split(" - ")[0]
          : media.metadata,
      artist: media.metadata.contains(" - ")
          ? media.metadata.split(" - ").sublist(1).join(" - ")
          : "Unknown Artist",
      playerName: media.playerName,
      position: Duration(microseconds: media.position.toInt()),
      duration: Duration(microseconds: media.length.toInt()),
      artUri:
          media.artData != null &&
              (media.artData!.startsWith('file://') ||
                  media.artData!.startsWith('http'))
          ? Uri.parse(media.artData!)
          : null,
      volume: media.volume,
    );

    genDcMsgController.add(media);
  }

  void _handleJsonMessage(Map<String, dynamic> data) async {
    _lastSuccessfulPongTime = DateTime.now().millisecondsSinceEpoch;
    try {
      final strD = data.toString();
      final messageType = data['type']?.toString();
      if (!(messageType?.startsWith('auth_') ?? false) &&
          messageType != 'challenge' &&
          !(strD.contains('telemetry') ||
              strD.contains('art_data') ||
              strD.contains('toggle_play_pause') ||
              strD.contains('Pong'))) {
        log("RAW_RX: ${jsonEncode(data)}");
      }

      final msg = HostMessage.fromJson(data);

      switch (msg) {
        case HostMsgDownloadStart():
          _handleDownloadStart(msg);
        case HostMsgDownloadEnd():
          _handleDownloadEnd(msg);
        case HostMsgOpaqueResponse():
          await _handleOpaqueResponse(msg);
        case HostMsgChallenge():
          (this as RtcClient).activeAttempt?.authAttempt.clearOpaqueState();
          AuthService().clearToken();
          isAuthFailed = true;
          updateHostState(HostConnectionState.failed);
          log(
            '[AUTH] Legacy authentication challenge rejected; update the Host and client.',
          );
        case HostMsgAuthSuccess():
          _handleAuthSuccess(msg);
        case HostMsgAuthFailed():
          _handleAuthFailed(msg);
        case HostMsgMediaUpdate():
          _handleMediaUpdate(msg);
        case HostMsgNotification():
          notificationController.add(msg);
        case HostMsgResponse():
          _handleHostResponse(msg);
        case HostMsgLlmToken():
          genDcMsgController.add(msg);
        case HostMsgCapabilitiesInventory():
          (this as RtcClient).capabilityInventory.updateFromList(
            msg.capabilities,
          );
          genDcMsgController.add(msg);
        case HostMsgHostSignal():
          genDcMsgController.add(msg);
        case HostMsgCapabilityActivationStatus():
          genDcMsgController.add(msg);
        case HostMsgSystemStatus():
          genDcMsgController.add(msg);
        case HostMsgTelemetry():
          final cpu = msg.cpuLoad.toStringAsFixed(1);

          final double usedMemGb = msg.usedMem / (1024 * 1024 * 1024);
          final usedMemStr = usedMemGb.toStringAsFixed(1);
          final cpuTempStr = msg.cpuTemp.toStringAsFixed(1);

          String statusIcon = '◈';
          if (msg.cpuLoad > 85 || msg.cpuTemp > 80) {
            statusIcon = '⚠';
          } else if (msg.cpuLoad > 50 || msg.cpuTemp > 65) {
            statusIcon = '▲';
          }

          final pingStr = _lastPingMs > 0 ? "${_lastPingMs}ms" : "-- ms";

          updateBackgroundService(
            title: "☁️ ${currentHostName ?? 'Remote PC'}",
            text:
                "$statusIcon  ⚙ $cpu%  |  ⛃ ${usedMemStr}G  |  ⎋ $pingStr  |  ⏛ $cpuTempStr°C",
          );
          genDcMsgController.add(msg);
        case HostMsgSyncSnapshot():
          log("FS_SYNC: Received snapshot for ${msg.rootPath}");
          syncSnapshotController.add(msg);
        case HostMsgTransferAck():
        case HostMsgTransferComplete():
          genDcMsgController.add(msg);
        case HostMsgTransferCancel():
          final id = msg.id;
          final sink = _activeSinks.remove(id);

          // Safe async cleanup
          if (sink != null) {
            try {
              await sink.flush();
              await sink.close();
            } catch (e) {
              log("FS: Error closing sink for $id during cancel: $e");
            }
          }

          final path = _tempPaths.remove(id);
          if (path != null) {
            try {
              final file = File(path);
              if (await file.exists()) {
                await file.delete();
                log("FS: Partial file for $id cleaned up.");
              }
            } catch (e) {
              log("FS: Failed to delete partial file $path: $e");
            }
          }

          // Emit a failed event so the UI stops loading
          transferProgressController.add(
            TransferProgressFailed(id: id, error: 'Transfer cancelled by host'),
          );
          // Forward transfer failure/cancel to the Background Isolate
          final failMsg = IsolateMsg(
            type: IsolateType.event,
            action: IsolateAction.transferFailed,
            payload: {'id': id, 'error': 'Transfer cancelled by host'},
          );
          FlutterForegroundTask.sendDataToTask(failMsg.toJson());
          genDcMsgController.add(msg);
        case HostMsgUnknown():
          log("Unknown host message type: ${msg.type}");
        case HostMsgToolApprovalRequest():
          genDcMsgController.add(msg);
      }
    } catch (e, stack) {
      log("PARSE ERROR: $e\n$stack");
    }
  }

  @override
  void handleHostMessage(dynamic rawData) {
    if (rawData is String) {
      try {
        final data = jsonDecode(rawData);
        if (data is Map) {
          _handleJsonMessage(Map<String, dynamic>.from(data));
        } else {
          log("RX Warn: Decoded JSON is not a Map: $data");
        }
      } catch (e) {
        log("RX Error (JSON): $e");
      }
    } else if (rawData is Uint8List) {
      // 1. Check for file transfer magic byte
      if (rawData.isNotEmpty && rawData[0] == 0x01) {
        _handleBinaryChunk(rawData);
        return;
      }

      // 2. Fallback: Attempt to decode as UTF-8 JSON
      try {
        final text = utf8.decode(rawData);
        if (text.startsWith('{')) {
          final data = jsonDecode(text);
          if (data is Map) {
            _handleJsonMessage(Map<String, dynamic>.from(data));
          }
        }
      } catch (_) {
        // If not UTF-8 or not JSON, ignore (legacy/malformed)
      }
    }
  }

  Future<void> _moveFile(File source, String destPath) async {
    try {
      await source.rename(destPath);
    } catch (e) {
      if (e is FileSystemException && e.osError?.errorCode == 18) {
        // Cross-device link (e.g., temp to SD card). Copy and delete.
        await source.copy(destPath);
        await source.delete();
      } else {
        rethrow;
      }
    }
  }

  void clearActiveTransfers() {
    _stopBgPingTimer();
    for (final entry in _activeSinks.entries) {
      try {
        entry.value.close();
      } catch (e) {
        log("Error closing leaked IOSink for transfer ${entry.key}: $e");
      }
      NotificationService().dismiss(NotificationService.downloadId(entry.key));
    }
    _activeSinks.clear();
    _totalSizes.clear();
    _receivedSizes.clear();
    _tempPaths.clear();
    _expectedHashes.clear();
    _downloadTargetDirs.clear();
    _transferStartTimes.clear();
    _lastNotificationUpdateTime.clear();
  }
}
