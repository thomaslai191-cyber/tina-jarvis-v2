import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Hermes 连接状态
enum HermesConnectionState {
  disconnected,
  connecting,
  connected,
  error,
}

/// Hermes 消息类型
class HermesMessage {
  final String type;
  final String? content;
  final String? sessionId;
  final Map<String, dynamic>? metadata;
  final DateTime timestamp;

  HermesMessage({
    required this.type,
    this.content,
    this.sessionId,
    this.metadata,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  factory HermesMessage.fromJson(Map<String, dynamic> json) {
    return HermesMessage(
      type: json['type'] as String,
      content: json['content'] as String?,
      sessionId: json['session_id'] as String?,
      metadata: json['metadata'] as Map<String, dynamic>?,
      timestamp: json['timestamp'] != null
          ? DateTime.parse(json['timestamp'] as String)
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'type': type,
        'content': content,
        'session_id': sessionId,
        'metadata': metadata,
        'timestamp': timestamp.toIso8601String(),
      };
}

/// Hermes 事件
sealed class HermesEvent {
  const HermesEvent();
  factory HermesEvent.connecting() = HermesConnectingEvent;
  factory HermesEvent.connected() = HermesConnectedEvent;
  factory HermesEvent.disconnected() = HermesDisconnectedEvent;
  factory HermesEvent.error(String message) = HermesErrorEvent;
  factory HermesEvent.message(HermesMessage message) = HermesMessageEvent;
  factory HermesEvent.response(String content) = HermesResponseEvent;
  factory HermesEvent.streaming(String content) = HermesStreamingEvent;
}

class HermesConnectingEvent extends HermesEvent {
  const HermesConnectingEvent();
}

class HermesConnectedEvent extends HermesEvent {
  const HermesConnectedEvent();
}

class HermesDisconnectedEvent extends HermesEvent {
  const HermesDisconnectedEvent();
}

class HermesErrorEvent extends HermesEvent {
  final String message;
  const HermesErrorEvent(this.message);
}

class HermesMessageEvent extends HermesEvent {
  final HermesMessage message;
  const HermesMessageEvent(this.message);
}

class HermesResponseEvent extends HermesEvent {
  final String content;
  const HermesResponseEvent(this.content);
}

class HermesStreamingEvent extends HermesEvent {
  final String content;
  const HermesStreamingEvent(this.content);
}

/// Hermes Agent 连接服务 - 完整版
class HermesConnectionService {
  static final HermesConnectionService _instance = HermesConnectionService._internal();
  factory HermesConnectionService() => _instance;
  HermesConnectionService._internal();

  WebSocketChannel? _channel;
  bool _isConnected = false;
  String? _serverUrl;
  String? _sessionId;
  Timer? _pingTimer;
  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;
  static const int _maxReconnectAttempts = 5;
  static const Duration _reconnectDelay = Duration(seconds: 3);

  final _controller = StreamController<HermesEvent>.broadcast();
  Stream<HermesEvent> get events => _controller.stream;

  HermesConnectionState _connectionState = HermesConnectionState.disconnected;
  HermesConnectionState get connectionState => _connectionState;
  bool get isConnected => _isConnected;
  String? get sessionId => _sessionId;

  /// 默认服务器地址
  static const String defaultServerUrl = 'ws://localhost:8765';

  /// 连接状态描述
  String get statusDescription {
    switch (_connectionState) {
      case HermesConnectionState.disconnected:
        return '未连接';
      case HermesConnectionState.connecting:
        return '连接中...';
      case HermesConnectionState.connected:
        return '已连接';
      case HermesConnectionState.error:
        return '连接错误';
    }
  }

  /// 连接到 Hermes Agent
  Future<bool> connect([String? serverUrl]) async {
    if (_isConnected) {
      print('已经连接到 Hermes');
      return true;
    }

    _connectionState = HermesConnectionState.connecting;
    _serverUrl = serverUrl ?? await _getSavedServerUrl() ?? defaultServerUrl;

    try {
      print('正在连接 Hermes: $_serverUrl');
      _controller.add(HermesEvent.connecting());

      _channel = WebSocketChannel.connect(Uri.parse(_serverUrl!));
      
      // 设置超时
      final completer = Completer<bool>();
      
      _channel!.stream.listen(
        (message) => _handleMessage(message),
        onError: (error) => _handleError(error),
        onDone: () => _handleDisconnection(),
      );

      // 等待连接确认
      await Future.delayed(const Duration(milliseconds: 500));
      
      if (_isConnected) {
        _connectionState = HermesConnectionState.connected;
        _controller.add(HermesEvent.connected());
        _startPingTimer();
        _saveServerUrl(_serverUrl!);
        print('Hermes 连接成功');
        return true;
      }

      return false;
    } catch (e) {
      print('Hermes 连接失败: $e');
      _connectionState = HermesConnectionState.error;
      _controller.add(HermesEvent.error('连接失败: $e'));
      return false;
    }
  }

  /// 断开连接
  Future<void> disconnect() async {
    _stopPingTimer();
    _reconnectTimer?.cancel();
    _reconnectAttempts = 0;

    try {
      await _channel?.sink.close();
      _channel = null;
      _isConnected = false;
      _connectionState = HermesConnectionState.disconnected;
      _sessionId = null;
      _controller.add(const HermesDisconnectedEvent());
      print('Hermes 已断开连接');
    } catch (e) {
      print('断开连接时出错: $e');
    }
  }

  /// 发送语音消息
  Future<void> sendVoiceMessage({
    required String text,
    String? sessionId,
    Map<String, dynamic>? metadata,
  }) async {
    final message = HermesMessage(
      type: 'voice_input',
      content: text,
      sessionId: sessionId ?? _sessionId,
      metadata: metadata ?? {'source': 'tina_jarvis'},
    );

    await _send(message);
  }

  /// 发送文本消息
  Future<void> sendTextMessage({
    required String text,
    String? sessionId,
    Map<String, dynamic>? metadata,
  }) async {
    final message = HermesMessage(
      type: 'text_input',
      content: text,
      sessionId: sessionId ?? _sessionId,
      metadata: metadata ?? {'source': 'tina_jarvis'},
    );

    await _send(message);
  }

  /// 发送心跳
  Future<void> sendPing() async {
    if (!_isConnected) return;

    try {
      _channel?.sink.add(jsonEncode({
        'type': 'ping',
        'timestamp': DateTime.now().toIso8601String(),
      }));
    } catch (e) {
      print('发送 ping 失败: $e');
    }
  }

  /// 发送消息
  Future<void> _send(HermesMessage message) async {
    if (!_isConnected || _channel == null) {
      print('未连接到 Hermes，无法发送消息');
      // 尝试自动重连
      final reconnected = await connect();
      if (!reconnected) {
        _controller.add(const HermesErrorEvent('未连接到 Hermes'));
        return;
      }
    }

    try {
      _channel!.sink.add(jsonEncode(message.toJson()));
      print('发送消息到 Hermes: ${message.type} - ${message.content?.substring(0, message.content!.length.clamp(0, 30))}...');
    } catch (e) {
      print('发送消息失败: $e');
      _controller.add(HermesEvent.error('发送失败: $e'));
    }
  }

  /// 处理收到的消息
  void _handleMessage(dynamic message) {
    try {
      final data = jsonDecode(message as String) as Map<String, dynamic>;
      final type = data['type'] as String?;
      
      if (type == null) return;

      print('收到 Hermes 消息: $type');

      switch (type) {
        case 'connect_ack':
        case 'connected':
          _isConnected = true;
          _sessionId = data['session_id'] as String?;
          _connectionState = HermesConnectionState.connected;
          _reconnectAttempts = 0;
          _controller.add(const HermesConnectedEvent());
          break;

        case 'pong':
          // 心跳响应
          break;

        case 'text_response':
        case 'response':
          final content = data['content'] as String?;
          if (content != null) {
            _controller.add(HermesResponseEvent(content));
          }
          break;

        case 'stream_chunk':
        case 'streaming':
          final content = data['content'] as String?;
          if (content != null) {
            _controller.add(HermesStreamingEvent(content));
          }
          break;

        case 'error':
          final errorMsg = data['content'] as String? ?? '未知错误';
          _controller.add(HermesErrorEvent(errorMsg));
          break;

        case 'session_update':
          _sessionId = data['session_id'] as String?;
          break;

        default:
          // 其他消息类型作为通用消息处理
          final hermesMessage = HermesMessage.fromJson(data);
          _controller.add(HermesMessageEvent(hermesMessage));
      }
    } catch (e) {
      print('处理 Hermes 消息失败: $e');
    }
  }

  /// 处理错误
  void _handleError(dynamic error) {
    print('Hermes 连接错误: $error');
    _isConnected = false;
    _connectionState = HermesConnectionState.error;
    _controller.add(HermesErrorEvent(error.toString()));
    
    // 尝试重连
    _attemptReconnect();
  }

  /// 处理断开连接
  void _handleDisconnection() {
    print('Hermes 连接断开');
    _isConnected = false;
    _connectionState = HermesConnectionState.disconnected;
    _controller.add(const HermesDisconnectedEvent());
    
    // 尝试重连
    _attemptReconnect();
  }

  /// 尝试重连
  Future<void> _attemptReconnect() async {
    if (_reconnectAttempts >= _maxReconnectAttempts) {
      print('已达到最大重连次数');
      return;
    }

    _reconnectAttempts++;
    print('${_reconnectDelay.inSeconds}秒后尝试重连 ($_reconnectAttempts/$_maxReconnectAttempts)');

    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(_reconnectDelay * _reconnectAttempts, () {
      connect(_serverUrl);
    });
  }

  /// 开始心跳定时器
  void _startPingTimer() {
    _stopPingTimer();
    _pingTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      sendPing();
    });
  }

  /// 停止心跳定时器
  void _stopPingTimer() {
    _pingTimer?.cancel();
    _pingTimer = null;
  }

  /// 获取保存的服务器地址
  Future<String?> _getSavedServerUrl() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString('hermes_server_url');
    } catch (e) {
      return null;
    }
  }

  /// 保存服务器地址
  Future<void> _saveServerUrl(String url) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('hermes_server_url', url);
    } catch (e) {
      print('保存服务器地址失败: $e');
    }
  }

  /// 释放资源
  Future<void> dispose() async {
    _stopPingTimer();
    _reconnectTimer?.cancel();
    await _controller.close();
    await disconnect();
  }
}
