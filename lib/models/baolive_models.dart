/// Exact data models aligned 1:1 with `renmu123/biliLive-tools` v4.2.0 (`:18010`).
library;

enum RoomRunStatus { recording, skipped, idle }

class SessionUploadOverride {
  const SessionUploadOverride({
    this.oneShot = true,
    this.uploadPresetId,
    this.seasonId,
    this.sectionId,
    this.uid,
    this.usernameOverride,
    this.label,
  });

  final bool oneShot;
  final String? uploadPresetId;
  final int? seasonId;
  final int? sectionId;
  final int? uid;
  final String? usernameOverride;
  final String? label;

  String get displayLabel {
    final l = label?.trim() ?? '';
    if (l.isNotEmpty) return l;
    final u = usernameOverride?.trim() ?? '';
    if (u.isNotEmpty) return u;
    if (seasonId != null) return '合集 $seasonId';
    return '已设置';
  }

  Map<String, dynamic> toJson() {
    return {
      'oneShot': oneShot,
      if (uploadPresetId != null && uploadPresetId!.isNotEmpty)
        'uploadPresetId': uploadPresetId,
      if (seasonId != null) 'seasonId': seasonId,
      if (seasonId != null && sectionId != null) 'sectionId': sectionId,
      if (uid != null) 'uid': uid,
      if (usernameOverride != null && usernameOverride!.trim().isNotEmpty)
        'usernameOverride': usernameOverride!.trim(),
      if (label != null && label!.trim().isNotEmpty) 'label': label!.trim(),
    };
  }

  static SessionUploadOverride? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final presetId = map['uploadPresetId']?.toString().trim();
    final season = (map['seasonId'] is num)
        ? (map['seasonId'] as num).toInt()
        : int.tryParse(map['seasonId']?.toString() ?? '');
    final section = (map['sectionId'] is num)
        ? (map['sectionId'] as num).toInt()
        : int.tryParse(map['sectionId']?.toString() ?? '');
    final uid = (map['uid'] is num)
        ? (map['uid'] as num).toInt()
        : int.tryParse(map['uid']?.toString() ?? '');
    final username = map['usernameOverride']?.toString().trim();
    final label = map['label']?.toString().trim();
    if ((presetId == null || presetId.isEmpty) && season == null) {
      return null;
    }
    return SessionUploadOverride(
      oneShot: map['oneShot'] != false,
      uploadPresetId: (presetId != null && presetId.isNotEmpty)
          ? presetId
          : null,
      seasonId: season,
      sectionId: section,
      uid: uid,
      usernameOverride: (username != null && username.isNotEmpty)
          ? username
          : null,
      label: (label != null && label.isNotEmpty) ? label : null,
    );
  }
}

class BiliPresetOption {
  const BiliPresetOption({
    required this.id,
    required this.name,
    this.seasonId,
    this.uid,
  });

  final String id;
  final String name;
  final int? seasonId;
  final int? uid;

  factory BiliPresetOption.fromJson(Map<String, dynamic> json) {
    final cfg = json['config'] is Map
        ? Map<String, dynamic>.from(json['config'] as Map)
        : const <String, dynamic>{};
    final season = (cfg['seasonId'] is num)
        ? (cfg['seasonId'] as num).toInt()
        : int.tryParse(cfg['seasonId']?.toString() ?? '');
    final uid = (cfg['uid'] is num)
        ? (cfg['uid'] as num).toInt()
        : int.tryParse(cfg['uid']?.toString() ?? '');
    return BiliPresetOption(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString().trim(),
      seasonId: season,
      uid: uid,
    );
  }
}

class BiliSeasonOption {
  const BiliSeasonOption({
    required this.id,
    required this.title,
    this.defaultSectionId,
  });

  final int id;
  final String title;
  final int? defaultSectionId;

  static BiliSeasonOption? fromJson(Map<String, dynamic> json) {
    final season = json['season'] is Map
        ? Map<String, dynamic>.from(json['season'] as Map)
        : json;
    final id = (season['id'] is num)
        ? (season['id'] as num).toInt()
        : int.tryParse(season['id']?.toString() ?? '');
    final title = (season['title'] ?? '').toString().trim();
    if (id == null || title.isEmpty) return null;
    int? sectionId;
    final sectionsObj = json['sections'];
    if (sectionsObj is Map && sectionsObj['sections'] is List) {
      final list = sectionsObj['sections'] as List;
      if (list.isNotEmpty && list.first is Map) {
        final rawSec = (list.first as Map)['id'];
        sectionId = rawSec is num
            ? rawSec.toInt()
            : int.tryParse(rawSec?.toString() ?? '');
      }
    }
    return BiliSeasonOption(
      id: id,
      title: title,
      defaultSectionId: sectionId,
    );
  }
}

class RecorderItem {
  const RecorderItem({
    required this.id,
    required this.providerId,
    required this.channelId,
    required this.ownerName,
    required this.roomTitle,
    required this.channelUrl,
    required this.living,
    required this.state,
    required this.disableAutoCheck,
    required this.tempStopIntervalCheck,
    required this.onlyAudio,
    required this.sendToWebhook,
    required this.liveStartNotification,
    this.recordStartTimeMs,
    this.progressTimeText,
    this.recordedSizeBytes,
    this.usedStream,
    this.avatarUrl,
    this.coverUrl,
    this.sessionUploadOverride,
    this.rawConfig = const {},
  });

  final String id;
  final String providerId;
  final String channelId;
  final String ownerName;
  final String roomTitle;
  final String channelUrl;
  final bool living;
  final String state; // 'recording' | 'stopping-record' | 'idle' | ...
  final bool disableAutoCheck;
  final bool tempStopIntervalCheck;
  final bool onlyAudio;
  final bool sendToWebhook;
  final bool liveStartNotification;
  final int? recordStartTimeMs;
  final String? progressTimeText;
  final int? recordedSizeBytes;
  final String? usedStream;
  final String? avatarUrl;
  final String? coverUrl;
  final SessionUploadOverride? sessionUploadOverride;
  final Map<String, dynamic> rawConfig;

  bool get isRecording => state == 'recording';

  /// Strict visual priority: recording (0) -> living/skipped (1) -> monitoring (2) -> paused (3).
  int get visualSortRank {
    if (isRecording) return 0;
    if (living || tempStopIntervalCheck) return 1;
    if (disableAutoCheck) return 3;
    return 2;
  }

  RoomRunStatus get runStatus {
    if (isRecording) return RoomRunStatus.recording;
    if (living || tempStopIntervalCheck) return RoomRunStatus.skipped;
    return RoomRunStatus.idle;
  }

  String get platformLabel {
    final p = providerId.toLowerCase();
    if (p.contains('bili')) return 'B站';
    if (p.contains('douyu')) return '斗鱼';
    if (p.contains('huya')) return '虎牙';
    if (p.contains('douyin')) return '抖音';
    if (p.contains('xhs')) return '小红书';
    if (p.contains('tiktok')) return 'TikTok';
    return providerId;
  }

  /// Elapsed duration string `02:14:38` for active recordings or status text.
  String elapsedText(DateTime now) {
    if (isRecording) {
      final start = recordStartTimeMs;
      if (start != null && start > 0) {
        final sec = ((now.millisecondsSinceEpoch - start) / 1000).floor().clamp(
          0,
          999999,
        );
        return formatHms(sec);
      }
      if (progressTimeText != null && progressTimeText!.isNotEmpty) {
        return progressTimeText!;
      }
      return '录制中';
    }
    if (runStatus == RoomRunStatus.skipped) {
      return living ? '直播中' : '已停录';
    }
    return disableAutoCheck ? '已暂停监听' : '监听中';
  }

  String get metaSummary {
    final parts = <String>[];
    if (onlyAudio) {
      parts.add('纯音频');
    } else if (usedStream != null && usedStream!.isNotEmpty) {
      parts.add(usedStream!);
    } else if (isRecording) {
      parts.add('原画');
    }
    if (recordedSizeBytes != null && recordedSizeBytes! > 0) {
      parts.add(formatBytes(recordedSizeBytes!));
    }
    if (parts.isEmpty) {
      return roomTitle.isNotEmpty ? roomTitle : '房间号 $channelId';
    }
    return parts.join(' · ');
  }

  RecorderItem copyWith({
    String? ownerName,
    String? roomTitle,
    String? state,
    bool? living,
    bool? disableAutoCheck,
    bool? tempStopIntervalCheck,
    bool? onlyAudio,
    bool? sendToWebhook,
    bool? liveStartNotification,
    int? recordStartTimeMs,
    String? progressTimeText,
    String? avatarUrl,
    String? coverUrl,
    SessionUploadOverride? sessionUploadOverride,
    bool clearSessionUploadOverride = false,
    Map<String, dynamic>? rawConfig,
  }) {
    return RecorderItem(
      id: id,
      providerId: providerId,
      channelId: channelId,
      ownerName: ownerName ?? this.ownerName,
      roomTitle: roomTitle ?? this.roomTitle,
      channelUrl: channelUrl,
      living: living ?? this.living,
      state: state ?? this.state,
      disableAutoCheck: disableAutoCheck ?? this.disableAutoCheck,
      tempStopIntervalCheck:
          tempStopIntervalCheck ?? this.tempStopIntervalCheck,
      onlyAudio: onlyAudio ?? this.onlyAudio,
      sendToWebhook: sendToWebhook ?? this.sendToWebhook,
      liveStartNotification:
          liveStartNotification ?? this.liveStartNotification,
      recordStartTimeMs: recordStartTimeMs ?? this.recordStartTimeMs,
      progressTimeText: progressTimeText ?? this.progressTimeText,
      recordedSizeBytes: recordedSizeBytes,
      usedStream: usedStream,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      coverUrl: coverUrl ?? this.coverUrl,
      sessionUploadOverride: clearSessionUploadOverride
          ? null
          : (sessionUploadOverride ?? this.sessionUploadOverride),
      rawConfig: rawConfig ?? this.rawConfig,
    );
  }

  factory RecorderItem.fromJson(Map<String, dynamic> json) {
    final liveInfo = json['liveInfo'] is Map<String, dynamic>
        ? json['liveInfo'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final handle = json['recordHandle'] is Map<String, dynamic>
        ? json['recordHandle'] as Map<String, dynamic>
        : null;
    final extra = json['extra'] is Map<String, dynamic>
        ? json['extra'] as Map<String, dynamic>
        : const <String, dynamic>{};

    final remarks = (json['remarks'] ?? '').toString().trim();
    final liveOwner = (liveInfo['owner'] ?? '').toString().trim();
    final extraOwner = (extra['owner'] ?? '').toString().trim();
    final channelId = (json['channelId'] ?? '').toString();

    final ownerName = liveOwner.isNotEmpty
        ? liveOwner
        : (remarks.isNotEmpty
              ? remarks
              : (extraOwner.isNotEmpty ? extraOwner : '直播间 $channelId'));

    final liveTitle = (liveInfo['title'] ?? '').toString().trim();
    final rawAvatar = (liveInfo['avatar'] ?? extra['avatar'] ?? '')
        .toString()
        .trim();
    final rawCover = (liveInfo['cover'] ?? extra['cover'] ?? '')
        .toString()
        .trim();
    final avatarUrl = rawAvatar.startsWith('http') ? rawAvatar : null;
    final coverUrl = rawCover.startsWith('http') ? rawCover : null;

    String? progTime;
    final progressMap = handle?['progress'];
    if (progressMap is Map<String, dynamic>) {
      final rawTime = progressMap['time']?.toString().trim() ?? '';
      if (rawTime.isNotEmpty) {
        progTime = rawTime.split('.').first;
      }
    }

    int? startMs;
    final rawStart =
        handle?['startTime'] ??
        handle?['recordStartTime'] ??
        extra['recordStartTime'];
    if (rawStart is num) {
      startMs = rawStart > 100000000000
          ? rawStart.toInt()
          : (rawStart * 1000).toInt();
    } else if (rawStart is String) {
      final parsed = int.tryParse(rawStart);
      if (parsed != null) {
        startMs = parsed > 100000000000 ? parsed : parsed * 1000;
      } else {
        startMs = DateTime.tryParse(rawStart)?.millisecondsSinceEpoch;
      }
    }

    int? sizeBytes;
    final rawSize = handle?['size'] ?? handle?['downloadedBytes'];
    if (rawSize is num) sizeBytes = rawSize.toInt();

    return RecorderItem(
      id: (json['id'] ?? '').toString(),
      providerId: (json['providerId'] ?? 'Bilibili').toString(),
      channelId: channelId,
      ownerName: ownerName,
      roomTitle: liveTitle,
      channelUrl: (json['channelURL'] ?? '').toString(),
      living: liveInfo['living'] == true,
      state: (json['state'] ?? 'idle').toString(),
      disableAutoCheck: json['disableAutoCheck'] == true,
      tempStopIntervalCheck: json['tempStopIntervalCheck'] == true,
      onlyAudio: json['onlyAudio'] == true,
      sendToWebhook: json['sendToWebhook'] != false,
      liveStartNotification: json['liveStartNotification'] == true,
      recordStartTimeMs: startMs,
      progressTimeText: progTime,
      recordedSizeBytes: sizeBytes,
      usedStream: json['usedStream']?.toString(),
      avatarUrl: avatarUrl,
      coverUrl: coverUrl,
      sessionUploadOverride: SessionUploadOverride.fromJson(
        json['sessionUploadOverride'],
      ),
      rawConfig: json,
    );
  }
}

class QueueTaskItem {
  const QueueTaskItem({
    required this.taskId,
    required this.name,
    required this.type,
    required this.status,
    required this.progress,
    required this.durationMs,
    required this.actions,
    this.pid,
    this.startTimeMs,
    this.output,
    this.error,
    this.customProgressMsg,
    this.fileSizeBytes,
    this.children = const [],
  });

  final String taskId;
  final String? pid;
  final String name;
  final String type; // 'ffmpeg' | 'danmu' | 'bili' | 'biliUpload' | ...
  final String
  status; // 'pending' | 'running' | 'paused' | 'completed' | 'error' | 'canceled'
  final double progress; // 0..100
  final int durationMs;
  final int? startTimeMs;
  final String? output; // For completed `bili`, output is Bilibili aid / bvid
  final String? error;
  final String? customProgressMsg;
  final int? fileSizeBytes;
  final List<String> actions;
  final List<QueueTaskItem> children;

  bool get isRunning => status == 'running';
  bool get isPaused => status == 'paused';
  bool get isPending => status == 'pending';
  bool get isCompleted => status == 'completed';
  bool get isError => status == 'error' || status == 'canceled';
  bool get isActive => isRunning || isPaused || isPending || isError;

  bool get canPause => actions.contains('pause') && isRunning;
  bool get canResume => isPaused || isPending;
  bool get canKill =>
      (actions.contains('kill') && isRunning) || isPaused || isPending;
  bool get canRestart => isError && actions.contains('restart');

  bool get isBiliUpload => type == 'bili' || type == 'biliUpload';
  bool get isEncoding =>
      type == 'ffmpeg' || type == 'danmu' || type == 'flvRepair';

  double get effectiveProgress {
    if (children.isNotEmpty) {
      final sum = children.fold<double>(0, (acc, item) => acc + item.progress);
      return (sum / children.length).clamp(0, 100);
    }
    return progress.clamp(0, 100);
  }

  /// Concise 4-10 char subtitle matching our minimalist Queue specification.
  String get conciseSubtitle {
    if (isError) {
      final pct = effectiveProgress.round();
      if (error != null && error!.trim().isNotEmpty) {
        final clean = error!.trim();
        final shortErr = clean.length > 12
            ? '${clean.substring(0, 12)}…'
            : clean;
        return pct > 0 ? '$shortErr · $pct%' : shortErr;
      }
      return pct > 0 ? '任务中断 · $pct%' : '执行异常';
    }
    if (isPaused) {
      if (children.length > 1) {
        final done = children.where((c) => c.isCompleted).length + 1;
        return '已暂停 · P${done.clamp(1, children.length)}/P${children.length}';
      }
      return '已暂停';
    }
    if (isPending) return '排队中';
    if (isCompleted) {
      if (startTimeMs != null) {
        final dt = DateTime.fromMillisecondsSinceEpoch(
          startTimeMs! + durationMs,
        );
        final hh = dt.hour.toString().padLeft(2, '0');
        final mm = dt.minute.toString().padLeft(2, '0');
        return '$hh:$mm ${isBiliUpload ? '已投稿' : '已完成'}';
      }
      return isBiliUpload ? '已投稿' : '已完成';
    }

    // Running
    final parts = <String>[];
    if (customProgressMsg != null && customProgressMsg!.trim().isNotEmpty) {
      parts.add(customProgressMsg!.trim());
    }
    if (children.length > 1) {
      final cur = (children.where((c) => c.isCompleted).length + 1).clamp(
        1,
        children.length,
      );
      parts.add('P$cur/P${children.length}');
    }
    final p = effectiveProgress;
    if (parts.isEmpty && p > 2 && durationMs > 1000) {
      final remainSec = (((durationMs / 1000) / p) * (100 - p)).round().clamp(
        1,
        86400,
      );
      if (remainSec < 60) {
        parts.add('剩 $remainSec 秒');
      } else {
        parts.add('剩 ${(remainSec / 60).ceil()} 分钟');
      }
    }
    return parts.isEmpty ? '处理中' : parts.join(' · ');
  }

  QueueTaskItem copyWith({String? status, List<QueueTaskItem>? children}) {
    return QueueTaskItem(
      taskId: taskId,
      pid: pid,
      name: name,
      type: type,
      status: status ?? this.status,
      progress: progress,
      durationMs: durationMs,
      startTimeMs: startTimeMs,
      output: output,
      error: error,
      customProgressMsg: customProgressMsg,
      fileSizeBytes: fileSizeBytes,
      actions: actions,
      children: children ?? this.children,
    );
  }

  factory QueueTaskItem.fromJson(Map<String, dynamic> json) {
    final extra = json['extra'] is Map<String, dynamic>
        ? json['extra'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final rawActions = json['action'];
    final actions = rawActions is List
        ? rawActions.map((e) => e.toString()).toList()
        : const <String>[];

    return QueueTaskItem(
      taskId: (json['taskId'] ?? '').toString(),
      pid: json['pid']?.toString(),
      name: (json['name'] ?? '后台任务').toString(),
      type: (json['type'] ?? '').toString(),
      status: (json['status'] ?? 'pending').toString(),
      progress: (json['progress'] is num)
          ? (json['progress'] as num).toDouble()
          : 0.0,
      durationMs: (json['duration'] is num)
          ? (json['duration'] as num).toInt()
          : 0,
      startTimeMs: (json['startTime'] is num)
          ? (json['startTime'] as num).toInt()
          : null,
      output: json['output']?.toString(),
      error: json['error']?.toString(),
      customProgressMsg:
          (json['custsomProgressMsg'] ?? json['customProgressMsg'])?.toString(),
      fileSizeBytes: (extra['fileSize'] is num)
          ? (extra['fileSize'] as num).toInt()
          : null,
      actions: actions,
    );
  }

  /// Groups child `biliUpload` tasks into their parent `bili` task (exact `groupByPid` logic).
  static List<QueueTaskItem> groupByPid(List<QueueTaskItem> raw) {
    final childrenByPid = <String, List<QueueTaskItem>>{};
    final ids = raw.map((e) => e.taskId).toSet();
    for (final item in raw) {
      if (item.pid != null && ids.contains(item.pid)) {
        childrenByPid.putIfAbsent(item.pid!, () => []).add(item);
      }
    }
    return raw
        .where((item) => item.pid == null || !ids.contains(item.pid))
        .map(
          (item) => childrenByPid.containsKey(item.taskId)
              ? item.copyWith(children: childrenByPid[item.taskId])
              : item,
        )
        .toList();
  }
}

class PlatformUser {
  const PlatformUser({
    required this.uid,
    required this.name,
    required this.platform,
    this.avatar,
    this.expiresAtMs,
  });

  final int uid;
  final String name;
  final String platform; // 'bili' | 'douyu'
  final String? avatar;
  final int? expiresAtMs;

  int? remainingDays(DateTime now) {
    if (expiresAtMs == null || expiresAtMs! <= 0) return null;
    final diffMs = expiresAtMs! - now.millisecondsSinceEpoch;
    return (diffMs / (1000 * 60 * 60 * 24)).ceil();
  }

  bool isExpiringSoon(DateTime now) {
    final days = remainingDays(now);
    return days != null && days <= 5;
  }

  factory PlatformUser.fromBiliJson(Map<String, dynamic> json) {
    final rawExp = json['expires'];
    int? expMs;
    if (rawExp is num && rawExp > 0) {
      expMs = rawExp > 100000000000 ? rawExp.toInt() : (rawExp * 1000).toInt();
    }
    return PlatformUser(
      uid: (json['uid'] is num)
          ? (json['uid'] as num).toInt()
          : int.tryParse('${json['uid']}') ?? 0,
      name: (json['name'] ?? 'B站账号').toString(),
      platform: 'bili',
      avatar: json['face']?.toString(),
      expiresAtMs: expMs,
    );
  }

  factory PlatformUser.fromDouyuJson(Map<String, dynamic> json) {
    final updated = json['updatedAt'] ?? json['createdAt'];
    int? expMs;
    if (updated is num && updated > 0) {
      final base = updated > 100000000000
          ? updated.toInt()
          : (updated * 1000).toInt();
      expMs = base + 60 * 24 * 3600 * 1000;
    }
    return PlatformUser(
      uid: (json['uid'] is num)
          ? (json['uid'] as num).toInt()
          : int.tryParse('${json['uid']}') ?? 0,
      name: (json['name'] ?? '斗鱼账号').toString(),
      platform: 'douyu',
      avatar: json['avatar']?.toString(),
      expiresAtMs: expMs,
    );
  }
}

class DiskSpaceInfo {
  const DiskSpaceInfo({
    required this.totalGb,
    required this.freeGb,
    required this.usedGb,
    required this.usedPercentage,
  });

  final double totalGb;
  final double freeGb;
  final double usedGb;
  final double usedPercentage;

  int get totalBytes => (totalGb * 1024 * 1024 * 1024).round();
  int get freeBytes => (freeGb * 1024 * 1024 * 1024).round();

  /// Assuming ~3.3 GB/hour for 1080p60 live stream.
  int get estimatedRecordHours => (freeGb / 3.3).floor().clamp(0, 99999);

  double get usedFraction {
    if (totalGb <= 0) return (usedPercentage / 100).clamp(0.0, 1.0);
    return (usedGb / totalGb).clamp(0.0, 1.0);
  }

  /// Note: `biliLive-tools` `/common/diskSpace` returns `total`, `free`, `used` ALREADY in GB
  /// (e.g. `{ total: 195.8, free: 157.4, used: 38.4, usedPercentage: 19.61 }`).
  /// If a future build ever returns raw bytes (> 1,000,000), convert automatically.
  factory DiskSpaceInfo.fromJson(Map<String, dynamic> json) {
    double toDouble(dynamic v) {
      if (v is num) return v.toDouble();
      if (v is String) return double.tryParse(v) ?? 0.0;
      return 0.0;
    }

    var total = toDouble(json['total']);
    var free = toDouble(json['free']);
    var used = toDouble(json['used']);
    if (total > 1024 * 1024) {
      const gb = 1024.0 * 1024.0 * 1024.0;
      total /= gb;
      free /= gb;
      used /= gb;
    }

    return DiskSpaceInfo(
      totalGb: total,
      freeGb: free,
      usedGb: used,
      usedPercentage: toDouble(json['usedPercentage']),
    );
  }
}

const Map<String, String> _kDanmuEmoticons = <String, String>{
  // Douyin / Bilibili / Douyu / Huya common chat emoticons
  '捂脸': '🤦',
  '捂脸哭': '🤦',
  '笑哭': '😂',
  '破涕为笑': '😂',
  '流泪': '😢',
  '大哭': '😭',
  '泪奔': '😭',
  '哭惹': '😭',
  '快哭了': '🥹',
  '微笑': '🙂',
  '大笑': '😄',
  '呲牙': '😁',
  '憨笑': '😅',
  '偷笑': '🤭',
  '捂嘴': '🤭',
  '捂嘴笑': '🤭',
  '坏笑': '😏',
  '奸笑': '😏',
  '阴险': '😈',
  '得意': '😎',
  '酷': '😎',
  '酷拽': '😎',
  '愉快': '😊',
  '可爱': '🥰',
  '害羞': '😳',
  '脸红': '😳',
  '爱慕': '😍',
  '色': '😍',
  '星星眼': '🤩',
  '亲亲': '😘',
  '飞吻': '😘',
  '调皮': '😜',
  '吐舌': '😛',
  '鬼脸': '🤪',
  '发呆': '😶',
  '呆': '😶',
  '石化': '🗿',
  '思考': '🤔',
  '疑惑': '🤔',
  '疑问': '❓',
  '惊讶': '😲',
  '震惊': '😱',
  '惊恐': '😱',
  '吓': '😨',
  '冷汗': '😰',
  '擦汗': '😅',
  '汗': '😅',
  '流汗': '😅',
  '尴尬': '😅',
  '裂开': '🤯',
  '社死': '💀',
  '骷髅': '💀',
  '晕': '😵',
  '委屈': '🥺',
  '可怜': '🥺',
  '撇嘴': '😒',
  '白眼': '🙄',
  '翻白眼': '🙄',
  '斜眼': '😒',
  '斜眼笑': '😏',
  '滑稽': '😏',
  'doge': '🐶',
  '狗头': '🐶',
  '汪汪': '🐶',
  '无语': '😑',
  '摊手': '🤷',
  '无奈': '🤷',
  '叹气': '😮‍💨',
  '发怒': '😡',
  '生气': '😠',
  '愤怒': '😡',
  '抓狂': '😫',
  '咒骂': '🤬',
  '吐': '🤮',
  '呕吐': '🤮',
  '困': '😪',
  '睡': '😴',
  '睡觉': '😴',
  '哈欠': '🥱',
  '嘘': '🤫',
  '闭嘴': '🤐',
  '鄙视': '😤',
  '哼': '😤',
  '左哼哼': '😤',
  '右哼哼': '😤',
  '衰': '😞',
  '再见': '👋',
  '拜拜': '👋',
  '机智': '💡',
  '灵机一动': '💡',
  '妙啊': '✨',
  '赞': '👍',
  '强': '👍',
  '大拇指': '👍',
  '点赞': '👍',
  '支持': '👍',
  '弱': '👎',
  '踩': '👎',
  '比心': '🫶',
  '笔芯': '🫶',
  '爱心': '❤️',
  '红心': '❤️',
  '心': '❤️',
  '心碎': '💔',
  '抱拳': '🙏',
  '合十': '🙏',
  '祈祷': '🙏',
  '鼓掌': '👏',
  '握手': '🤝',
  '拥抱': '🤗',
  '抱抱': '🤗',
  '耶': '✌️',
  '胜利': '✌️',
  'ok': '👌',
  'OK': '👌',
  '加油': '💪',
  '奋斗': '💪',
  '打call': '📣',
  '打Call': '📣',
  '敲打': '🔨',
  '玫瑰': '🌹',
  '鲜花': '💐',
  '凋谢': '🥀',
  '吃瓜': '🍉',
  '西瓜': '🍉',
  '干杯': '🍻',
  '啤酒': '🍺',
  '咖啡': '☕',
  '蛋糕': '🎂',
  '礼物': '🎁',
  '红包': '🧧',
  '烟花': '🎆',
  '庆祝': '🎉',
  '撒花': '🎉',
  '礼花': '🎉',
  '火': '🔥',
  '火焰': '🔥',
  '炸弹': '💣',
  '闪电': '⚡',
  '太阳': '☀️',
  '月亮': '🌙',
  '星星': '⭐',
  '菜刀': '🔪',
  '刀': '🔪',
  '便便': '💩',
  '666': '🤙',
  '100': '💯',
  '笑死': '😂',
  '辣眼睛': '🙈',
  '抠鼻': '🤨',
  '糗大了': '😖',
  '摸头': '🫳',
  '摸摸头': '🫳',
  '来看我': '👀',
  '看戏': '👀',
  '暗中观察': '👀',
};

final RegExp _kBracketEmoticonRe = RegExp(r'\[([^\[\]]{1,16})\]');

/// Converts platform bracketed text emoticons (e.g. `[捂脸]`, `[笑哭]`, `[tv_发呆]`)
/// into native Unicode emojis while preserving unknown bracket tags intact.
String convertDanmuEmoticons(String raw) {
  if (!raw.contains('[')) return raw;
  return raw.replaceAllMapped(_kBracketEmoticonRe, (m) {
    final token = m.group(1)!.trim();
    final direct =
        _kDanmuEmoticons[token] ?? _kDanmuEmoticons[token.toLowerCase()];
    if (direct != null) return direct;
    final sep = token.lastIndexOf('_');
    if (sep > 0 && sep + 1 < token.length) {
      final tail = token.substring(sep + 1);
      final byTail =
          _kDanmuEmoticons[tail] ?? _kDanmuEmoticons[tail.toLowerCase()];
      if (byTail != null) return byTail;
    }
    return m.group(0)!;
  });
}

class DanmuMessage {
  const DanmuMessage({
    required this.user,
    required this.text,
    this.isHighlight = false,
    this.badge,
  });

  final String user;
  final String text;
  final bool isHighlight;
  final String? badge;

  bool get isGift => badge == '礼物';

  factory DanmuMessage.fromSseJson(Map<String, dynamic> json) {
    final type = (json['type'] ?? 'comment').toString();
    if (type == 'error') {
      return const DanmuMessage(user: '', text: '');
    }
    final sender = json['sender'] is Map<String, dynamic>
        ? json['sender'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final name = (sender['name'] ?? json['user'] ?? json['username'] ?? '观众')
        .toString();
    final content = convertDanmuEmoticons(
      (json['text'] ?? json['content'] ?? json['name'] ?? '').toString(),
    );
    final price = json['price'] ?? json['cost'];

    if (type == 'give_gift' || type == 'gift') {
      final giftName = (json['name'] ?? '礼物').toString();
      final count = json['count'] ?? 1;
      return DanmuMessage(
        user: '[礼物] $name',
        text: '投喂了 $giftName × $count',
        isHighlight: true,
        badge: '礼物',
      );
    }
    if (type == 'super_chat' || type == 'sc' || (price is num && price > 0)) {
      final tag = (price is num && price > 0)
          ? '[SC ¥${price.round()}] '
          : '[SC] ';
      return DanmuMessage(
        user: '$tag$name',
        text: content.isEmpty ? '发送了醒目留言' : content,
        isHighlight: true,
        badge: 'SC',
      );
    }
    return DanmuMessage(user: name, text: content);
  }
}

class RecordHistoryEntry {
  const RecordHistoryEntry({
    required this.id,
    required this.title,
    required this.startTimeMs,
    this.durationSec,
    this.videoFilePath,
    this.danmaNum,
  });

  final int id;
  final String title;
  final int startTimeMs;
  final int? durationSec;
  final String? videoFilePath;
  final int? danmaNum;

  bool get hasPlayableFile =>
      videoFilePath != null && videoFilePath!.trim().isNotEmpty;

  String get formattedDateTitle {
    final dt = DateTime.fromMillisecondsSinceEpoch(startTimeMs);
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final cleanTitle = title.trim().isEmpty ? '直播录像' : title.trim();
    return '$m月$d日 $cleanTitle';
  }

  String get metaLine {
    final parts = <String>[];
    if (durationSec != null && durationSec! > 0) {
      final hrs = durationSec! / 3600.0;
      if (hrs >= 0.1) {
        parts.add('${hrs.toStringAsFixed(1)} 小时');
      } else {
        parts.add('${(durationSec! / 60).ceil()} 分钟');
      }
    }
    if (danmaNum != null && danmaNum! > 0) {
      parts.add('$danmaNum 弹幕');
    }
    parts.add(hasPlayableFile ? '可直放' : '原片已归档');
    return parts.join(' · ');
  }

  factory RecordHistoryEntry.fromJson(Map<String, dynamic> json) {
    int parseMs(dynamic v) {
      if (v is num) {
        return v > 100000000000 ? v.toInt() : (v * 1000).toInt();
      }
      return DateTime.now().millisecondsSinceEpoch;
    }

    return RecordHistoryEntry(
      id: (json['id'] is num) ? (json['id'] as num).toInt() : 0,
      title: (json['title'] ?? '').toString(),
      startTimeMs: parseMs(
        json['record_start_time'] ?? json['live_start_time'],
      ),
      durationSec: (json['video_duration'] is num)
          ? (json['video_duration'] as num).round()
          : null,
      videoFilePath: json['video_file']?.toString(),
      danmaNum: (json['danma_num'] is num)
          ? (json['danma_num'] as num).toInt()
          : null,
    );
  }
}

class ResolvedChannel {
  const ResolvedChannel({
    required this.providerId,
    required this.channelId,
    required this.owner,
    required this.sourceUrl,
    this.uid,
  });

  final String providerId;
  final String channelId;
  final String owner;
  final String sourceUrl;
  final int? uid;

  String get platformLabel {
    final p = providerId.toLowerCase();
    if (p.contains('bili')) return 'B站';
    if (p.contains('douyu')) return '斗鱼';
    if (p.contains('huya')) return '虎牙';
    if (p.contains('douyin')) return '抖音';
    if (p.contains('xhs')) return '小红书';
    return providerId;
  }

  factory ResolvedChannel.fromJson(
    Map<String, dynamic> json,
    String sourceUrl,
  ) {
    return ResolvedChannel(
      providerId: (json['providerId'] ?? 'Bilibili').toString(),
      channelId: (json['channelId'] ?? '').toString(),
      owner: (json['owner'] ?? '直播间 ${json['channelId'] ?? ''}').toString(),
      sourceUrl: sourceUrl,
      uid: (json['uid'] is num) ? (json['uid'] as num).toInt() : null,
    );
  }
}

String formatHms(int totalSeconds) {
  final h = (totalSeconds ~/ 3600).toString().padLeft(2, '0');
  final m = ((totalSeconds % 3600) ~/ 60).toString().padLeft(2, '0');
  final s = (totalSeconds % 60).toString().padLeft(2, '0');
  return '$h:$m:$s';
}

String formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var idx = 0;
  while (value >= 1024 && idx < units.length - 1) {
    value /= 1024;
    idx++;
  }
  return '${value.toStringAsFixed(value < 10 && idx > 1 ? 1 : 0)} ${units[idx]}';
}
