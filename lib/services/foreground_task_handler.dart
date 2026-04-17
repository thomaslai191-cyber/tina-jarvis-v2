import 'dart:isolate';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

/// 前台任务回调分发器
@pragma('vm:entry-point')
void startCallback() {
  FlutterForegroundTask.setTaskHandler(FirstTaskHandler());
}

/// 任务处理器
class FirstTaskHandler extends TaskHandler {
  int _eventCount = 0;

  @override
  Future<void> onStart(DateTime timestamp, SendPort? sendPort) async {
    debugPrint('前台任务已启动: $timestamp');
  }

  @override
  Future<void> onRepeatEvent(DateTime timestamp, SendPort? sendPort) async {
    _eventCount++;
    debugPrint('心跳: $_eventCount');
  }

  @override
  Future<void> onDestroy(DateTime timestamp, SendPort? sendPort) async {
    debugPrint('前台任务已销毁: $timestamp');
  }

  @override
  void onNotificationButtonPressed(String id) {
    debugPrint('通知按钮点击: $id');
    if (id == 'btn_stop') {
      FlutterForegroundTask.stopService();
    }
  }

  @override
  void onNotificationPressed() {
    debugPrint('通知被点击');
  }
}
