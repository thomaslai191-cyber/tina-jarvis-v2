import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

/// 前台任务事件
sealed class ForegroundServiceEvent {
  const ForegroundServiceEvent();
  factory ForegroundServiceEvent.started() = ForegroundServiceStartedEvent;
  factory ForegroundServiceEvent.stopped() = ForegroundServiceStoppedEvent;
  factory ForegroundServiceEvent.error(String message) = ForegroundServiceErrorEvent;
  factory ForegroundServiceEvent.taskCallback(String action) = ForegroundTaskCallbackEvent;
}

class ForegroundServiceStartedEvent extends ForegroundServiceEvent {
  const ForegroundServiceStartedEvent();
}

class ForegroundServiceStoppedEvent extends ForegroundServiceEvent {
  const ForegroundServiceStoppedEvent();
}

class ForegroundServiceErrorEvent extends ForegroundServiceEvent {
  final String message;
  const ForegroundServiceErrorEvent(this.message);
}

class ForegroundTaskCallbackEvent extends ForegroundServiceEvent {
  final String action;
  const ForegroundTaskCallbackEvent(this.action);
}

/// 前台通知服务 - 保持 TINA 在后台运行
class ForegroundService {
  static final ForegroundService _instance = ForegroundService._internal();
  factory ForegroundService() => _instance;
  ForegroundService._internal();

  bool _isRunning = false;
  
  final _controller = StreamController<ForegroundServiceEvent>.broadcast();
  Stream<ForegroundServiceEvent> get events => _controller.stream;

  bool get isRunning => _isRunning;

  /// 初始化前台任务
  Future<void> initialize() async {
    // 请求通知权限
    final notificationPermission = await FlutterForegroundTask.checkNotificationPermission();
    if (notificationPermission != NotificationPermission.granted) {
      await FlutterForegroundTask.requestNotificationPermission();
    }
    debugPrint('前台服务权限检查完成');
  }

  /// 启动前台服务
  Future<bool> startService({
    String title = 'TINA',
    String body = 'TINA 正在后台运行，聆听唤醒词...',
  }) async {
    if (_isRunning) {
      debugPrint('前台服务已在运行');
      return true;
    }

    // 如果 API 支持，尝试启动
    try {
      if (await FlutterForegroundTask.canScheduleExactAlarms() == false) {
        await FlutterForegroundTask.requestScheduleExactAlarm();
      }
    } catch (e) {
      debugPrint('闹钟权限请求跳过: $e');
    }

    try {
      await FlutterForegroundTask.startService(
        notificationTitle: title,
        notificationText: body,
        callback: null, // 使用默认回调
      );

      _isRunning = true;
      _controller.add(const ForegroundServiceStartedEvent());
      debugPrint('前台服务已启动');
      return true;
    } catch (e) {
      debugPrint('启动前台服务失败: $e');
      _controller.add(ForegroundServiceErrorEvent('启动失败: $e'));
      return false;
    }
  }

  /// 停止前台服务
  Future<void> stopService() async {
    if (!_isRunning) {
      debugPrint('前台服务未运行');
      return;
    }

    try {
      await FlutterForegroundTask.stopService();
      _isRunning = false;
      _controller.add(const ForegroundServiceStoppedEvent());
      debugPrint('前台服务已停止');
    } catch (e) {
      debugPrint('停止前台服务失败: $e');
      _controller.add(ForegroundServiceErrorEvent('停止失败: $e'));
    }
  }

  /// 更新通知内容
  Future<void> updateNotification({
    String? title,
    String? body,
  }) async {
    if (!_isRunning) return;

    try {
      await FlutterForegroundTask.updateService(
        notificationTitle: title ?? 'TINA',
        notificationText: body ?? 'TINA 正在后台运行',
      );
    } catch (e) {
      debugPrint('更新通知失败: $e');
    }
  }

  /// 释放资源
  Future<void> dispose() async {
    await stopService();
    await _controller.close();
  }
}
