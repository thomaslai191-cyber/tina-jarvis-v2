import 'package:hive_flutter/hive_flutter.dart';

/// 对话消息模型
class ConversationMessage {
  final String id;
  final String role; // 'user' or 'assistant'
  final String content;
  final DateTime timestamp;
  final Map<String, dynamic>? metadata;

  ConversationMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.timestamp,
    this.metadata,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'role': role,
        'content': content,
        'timestamp': timestamp.toIso8601String(),
        'metadata': metadata,
      };

  factory ConversationMessage.fromJson(Map<String, dynamic> json) {
    return ConversationMessage(
      id: json['id'] as String,
      role: json['role'] as String,
      content: json['content'] as String,
      timestamp: DateTime.parse(json['timestamp'] as String),
      metadata: json['metadata'] as Map<String, dynamic>?,
    );
  }
}

/// 对话会话模型
class ConversationSession {
  final String id;
  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<ConversationMessage> messages;

  ConversationSession({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    required this.messages,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'messages': messages.map((m) => m.toJson()).toList(),
      };

  factory ConversationSession.fromJson(Map<String, dynamic> json) {
    return ConversationSession(
      id: json['id'] as String,
      title: json['title'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      messages: (json['messages'] as List)
          .map((m) => ConversationMessage.fromJson(m as Map<String, dynamic>))
          .toList(),
    );
  }

  ConversationSession copyWith({
    String? id,
    String? title,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<ConversationMessage>? messages,
  }) {
    return ConversationSession(
      id: id ?? this.id,
      title: title ?? this.title,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      messages: messages ?? this.messages,
    );
  }
}

/// 多轮对话存储服务 - 使用 Hive 本地存储
class ConversationStorage {
  static final ConversationStorage _instance = ConversationStorage._internal();
  factory ConversationStorage() => _instance;
  ConversationStorage._internal();

  static const String _sessionsBoxName = 'conversation_sessions';
  static const String _settingsBoxName = 'conversation_settings';
  static const int _maxMessagesPerSession = 50; // 每个会话最多保留的消息数
  static const int _maxSessions = 10; // 最多保留的会话数

  Box<Map>? _sessionsBox;
  Box<dynamic>? _settingsBox;
  bool _isInitialized = false;

  bool get isInitialized => _isInitialized;

  /// 初始化 Hive 存储
  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      await Hive.initFlutter();
      _sessionsBox = await Hive.openBox<Map>(_sessionsBoxName);
      _settingsBox = await Hive.openBox(_settingsBoxName);
      _isInitialized = true;
      print('对话存储初始化成功');
    } catch (e) {
      print('对话存储初始化失败: $e');
      rethrow;
    }
  }

  /// 创建新会话
  Future<ConversationSession> createSession({String? title}) async {
    _ensureInitialized();

    final now = DateTime.now();
    final session = ConversationSession(
      id: '${now.millisecondsSinceEpoch}',
      title: title ?? '新对话 ${now.hour}:${now.minute.toString().padLeft(2, '0')}',
      createdAt: now,
      updatedAt: now,
      messages: [],
    );

    await _sessionsBox?.put(session.id, session.toJson());
    await _trimOldSessions();

    print('创建新会话: ${session.id}');
    return session;
  }

  /// 保存消息到会话
  Future<void> addMessage({
    required String sessionId,
    required String role,
    required String content,
    Map<String, dynamic>? metadata,
  }) async {
    _ensureInitialized();

    final sessionJson = _sessionsBox?.get(sessionId);
    if (sessionJson == null) {
      print('会话不存在: $sessionId');
      return;
    }

    final session = ConversationSession.fromJson(Map<String, dynamic>.from(sessionJson));
    final message = ConversationMessage(
      id: '${DateTime.now().millisecondsSinceEpoch}',
      role: role,
      content: content,
      timestamp: DateTime.now(),
      metadata: metadata,
    );

    final updatedMessages = [...session.messages, message];
    
    // 如果消息太多，删除最早的对话（保留系统消息）
    final trimmedMessages = _trimMessages(updatedMessages);

    final updatedSession = session.copyWith(
      messages: trimmedMessages,
      updatedAt: DateTime.now(),
    );

    await _sessionsBox?.put(sessionId, updatedSession.toJson());
    print('保存消息到会话 $sessionId: $role - ${content.substring(0, content.length.clamp(0, 30))}...');
  }

  /// 获取会话
  Future<ConversationSession?> getSession(String sessionId) async {
    _ensureInitialized();

    final sessionJson = _sessionsBox?.get(sessionId);
    if (sessionJson == null) return null;

    return ConversationSession.fromJson(Map<String, dynamic>.from(sessionJson));
  }

  /// 获取所有会话（按更新时间排序）
  Future<List<ConversationSession>> getAllSessions() async {
    _ensureInitialized();

    final sessions = _sessionsBox?.values
        .map((json) => ConversationSession.fromJson(Map<String, dynamic>.from(json)))
        .toList() ?? [];

    sessions.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return sessions;
  }

  /// 删除会话
  Future<void> deleteSession(String sessionId) async {
    _ensureInitialized();
    await _sessionsBox?.delete(sessionId);
    print('删除会话: $sessionId');
  }

  /// 清空所有会话
  Future<void> clearAllSessions() async {
    _ensureInitialized();
    await _sessionsBox?.clear();
    print('清空所有会话');
  }

  /// 获取当前会话的对话历史（用于发送给 LLM）
  Future<List<Map<String, String>>> getConversationHistory(String sessionId, {int maxMessages = 10}) async {
    final session = await getSession(sessionId);
    if (session == null) return [];

    final messages = session.messages;
    final recentMessages = messages.length > maxMessages 
        ? messages.sublist(messages.length - maxMessages) 
        : messages;

    return recentMessages.map((m) => {
      'role': m.role,
      'content': m.content,
    }).toList().cast<Map<String, String>>();
  }

  /// 更新会话标题
  Future<void> updateSessionTitle(String sessionId, String title) async {
    _ensureInitialized();

    final sessionJson = _sessionsBox?.get(sessionId);
    if (sessionJson == null) return;

    final session = ConversationSession.fromJson(Map<String, dynamic>.from(sessionJson));
    final updatedSession = session.copyWith(
      title: title,
      updatedAt: DateTime.now(),
    );

    await _sessionsBox?.put(sessionId, updatedSession.toJson());
  }

  /// 保存设置
  Future<void> saveSetting(String key, dynamic value) async {
    _ensureInitialized();
    await _settingsBox?.put(key, value);
  }

  /// 获取设置
  T? getSetting<T>(String key, {T? defaultValue}) {
    _ensureInitialized();
    return _settingsBox?.get(key, defaultValue: defaultValue) as T?;
  }

  /// 确保已初始化
  void _ensureInitialized() {
    if (!_isInitialized) {
      throw StateError('对话存储未初始化，请先调用 initialize()');
    }
  }

  /// 修剪消息列表（保留系统消息）
  List<ConversationMessage> _trimMessages(List<ConversationMessage> messages) {
    if (messages.length <= _maxMessagesPerSession) return messages;

    // 保留前几条系统消息，其余保留最新的
    final systemMessages = messages.where((m) => m.role == 'system').toList();
    final otherMessages = messages.where((m) => m.role != 'system').toList();
    
    final trimmedOthers = otherMessages.length > _maxMessagesPerSession - systemMessages.length
        ? otherMessages.sublist(otherMessages.length - (_maxMessagesPerSession - systemMessages.length))
        : otherMessages;

    return [...systemMessages, ...trimmedOthers];
  }

  /// 修剪旧会话
  Future<void> _trimOldSessions() async {
    final sessions = await getAllSessions();
    if (sessions.length > _maxSessions) {
      for (var i = _maxSessions; i < sessions.length; i++) {
        await deleteSession(sessions[i].id);
      }
    }
  }

  /// 关闭存储
  Future<void> close() async {
    await _sessionsBox?.close();
    await _settingsBox?.close();
    _isInitialized = false;
  }
}
