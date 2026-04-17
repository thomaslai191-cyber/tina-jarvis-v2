import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// 唤醒词事件
sealed class WakeWordEvent {
  const WakeWordEvent();
  factory WakeWordEvent.detected(String keyword) = WakeWordDetectedEvent;
  factory WakeWordEvent.error(String message) = WakeWordErrorEvent;
  factory WakeWordEvent.started() = WakeWordStartedEvent;
  factory WakeWordEvent.stopped() = WakeWordStoppedEvent;
  factory WakeWordEvent.listening(String partial) = WakeWordListeningEvent;
}

class WakeWordDetectedEvent extends WakeWordEvent {
  final String keyword;
  const WakeWordDetectedEvent(this.keyword);
}

class WakeWordErrorEvent extends WakeWordEvent {
  final String message;
  const WakeWordErrorEvent(this.message);
}

class WakeWordStartedEvent extends WakeWordEvent {
  const WakeWordStartedEvent();
}

class WakeWordStoppedEvent extends WakeWordEvent {
  const WakeWordStoppedEvent();
}

class WakeWordListeningEvent extends WakeWordEvent {
  final String partial;
  const WakeWordListeningEvent(this.partial);
}

/// 唤醒词服务 - 使用 keyword spotting（关键词检测）
/// 
/// 工作原理：
/// 1. 持续监听语音输入
/// 2. 检测是否包含唤醒词（如 "Tina"、"Hey Tina"、"你好 Tina"）
/// 3. 检测到后触发回调
/// 
/// 优点：
/// - 不需要额外的 .ppn 模型文件
/// - 使用设备内置的语音识别
/// - 电池友好
/// - 支持多种唤醒词
class WakeWordService {
  static final WakeWordService _instance = WakeWordService._internal();
  factory WakeWordService() => _instance;
  WakeWordService._internal();

  final SpeechToText _speech = SpeechToText();
  bool _isInitialized = false;
  bool _isListening = false;
  
  final _controller = StreamController<WakeWordEvent>.broadcast();
  Stream<WakeWordEvent> get events => _controller.stream;

  bool get isListening => _isListening;
  bool get isInitialized => _isInitialized;

  /// 支持的唤醒词列表
  /// 优先级从高到低
  static const List<String> _wakeKeywords = [
    'tina',
    'hey tina',
    'hi tina',
    '你好提娜',
    '提娜',
    '你好 tina',
  ];

  /// 最少字符数（避免误触发）
  static const int _minKeywordLength = 3;

  /// 初始化唤醒词服务
  Future<bool> initialize() async {
    if (_isInitialized) return true;

    try {
      // 初始化语音识别
      _isInitialized = await _speech.initialize(
        onError: (error) {
          debugPrint('唤醒词语音识别错误: $error');
          _controller.add(WakeWordErrorEvent('语音识别错误: $error'));
        },
        onStatus: (status) {
          debugPrint('唤醒词语音识别状态: $status');
          // 如果意外停止，尝试重启
          if (status == 'done' && _isListening) {
            _restartListening();
          }
        },
      );

      debugPrint('唤醒词服务初始化 ${_isInitialized ? "成功" : "失败"}');
      return _isInitialized;
    } catch (e) {
      debugPrint('唤醒词初始化异常: $e');
      _controller.add(WakeWordErrorEvent('初始化异常: $e'));
      return false;
    }
  }

  /// 开始监听唤醒词
  Future<bool> startListening() async {
    if (!_isInitialized) {
      final initialized = await initialize();
      if (!initialized) {
        debugPrint('唤醒词服务无法初始化');
        return false;
      }
    }

    if (_isListening) {
      debugPrint('唤醒词已经在监听中');
      return true;
    }

    try {
      _isListening = true;
      _controller.add(const WakeWordStartedEvent());
      debugPrint('唤醒词监听已启动');

      // 开始持续监听
      await _startListeningLoop();

      return true;
    } catch (e) {
      debugPrint('启动唤醒词监听失败: $e');
      _isListening = false;
      _controller.add(WakeWordErrorEvent('启动失败: $e'));
      return false;
    }
  }

  /// 持续监听循环
  Future<void> _startListeningLoop() async {
    while (_isListening && _speech.isAvailable) {
      try {
        await _speech.listen(
          onResult: (result) => _handleSpeechResult(result),
          listenFor: const Duration(seconds: 5),
          pauseFor: const Duration(seconds: 2),
          partialResults: true,
          listenMode: ListenMode.confirmation,
          localeId: _getLocaleId(),
        );

        // 等待本次监听结束
        await Future.delayed(const Duration(seconds: 6));
      } catch (e) {
        if (_isListening) {
          debugPrint('唤醒词监听异常: $e');
          await Future.delayed(const Duration(seconds: 1));
        }
      }
    }
  }

  /// 重启监听（当意外停止时）
  void _restartListening() async {
    if (!_isListening) return;
    
    debugPrint('尝试重启唤醒词监听...');
    await Future.delayed(const Duration(milliseconds: 500));
    
    if (_isListening) {
      _startListeningLoop();
    }
  }

  /// 处理语音识别结果
  void _handleSpeechResult(dynamic result) {
    // SpeechResult 有 recognizedWords 和 confidence 字段
    final recognizedWords = result.recognizedWords as String? ?? '';
    final confidence = result.confidence as double? ?? 0.0;
    final text = recognizedWords.toLowerCase().trim();
    
    if (text.isEmpty) return;

    debugPrint('唤醒词监听: "$text" (置信度: $confidence)');

    // 发送实时部分结果
    _controller.add(WakeWordListeningEvent(text));

    // 检查是否是最终结果
    if (!result.finalResult) return;

    // 检测唤醒词
    final detectedKeyword = _checkForWakeWord(text);
    if (detectedKeyword != null) {
      debugPrint('🔥 唤醒词检测到: $detectedKeyword');
      _controller.add(WakeWordDetectedEvent(detectedKeyword));
      
      // 触发后可以继续监听或等待用户主动触发语音识别
    }
  }

  /// 检查文本中是否包含唤醒词
  String? _checkForWakeWord(String text) {
    final lowerText = text.toLowerCase();

    for (final keyword in _wakeKeywords) {
      // 检查完整匹配
      if (lowerText.contains(keyword)) {
        // 对于短唤醒词，检查是否有足够上下文
        if (keyword.length >= _minKeywordLength) {
          return keyword;
        }
        
        // 对于非常短的词（如 "tina"），确保它是独立词
        if (_isWordBoundaryMatch(lowerText, keyword)) {
          return keyword;
        }
      }
    }

    return null;
  }

  /// 检查是否是词边界匹配（避免 " Valentina " 被误识别为 "tina"）
  bool _isWordBoundaryMatch(String text, String keyword) {
    // 在文本中查找关键词的位置
    final index = text.indexOf(keyword);
    if (index == -1) return false;

    // 检查前面是否是词边界
    if (index > 0) {
      final charBefore = text[index - 1];
      if (_isWordChar(charBefore)) {
        // "tina" 在单词中间，不匹配
        // 例如 " Valentina " 中的 "tina"
        return false;
      }
    }

    // 检查后面是否是词边界
    final endIndex = index + keyword.length;
    if (endIndex < text.length) {
      final charAfter = text[endIndex];
      if (_isWordChar(charAfter)) {
        return false;
      }
    }

    return true;
  }

  /// 判断字符是否是词字符（字母、数字、下划线）
  bool _isWordChar(String char) {
    final code = char.codeUnitAt(0);
    return (code >= 48 && code <= 57) ||  // 0-9
           (code >= 97 && code <= 122) || // a-z
           (code >= 65 && code <= 90) ||  // A-Z
           code == 95;                     // _
  }

  /// 获取语音识别的语言
  String _getLocaleId() {
    // 使用中文优先
    return 'zh_CN';
  }

  /// 停止监听唤醒词
  Future<void> stopListening() async {
    if (!_isListening) return;

    _isListening = false;
    await _speech.stop();
    _controller.add(const WakeWordStoppedEvent());
    debugPrint('唤醒词监听已停止');
  }

  /// 手动检测文本（用于语音识别结果二次检测）
  bool detectFromText(String text) {
    final keyword = _checkForWakeWord(text);
    if (keyword != null) {
      _controller.add(WakeWordDetectedEvent(keyword));
      return true;
    }
    return false;
  }

  /// 获取支持的唤醒词列表
  List<String> get supportedKeywords => List.unmodifiable(_wakeKeywords);

  /// 释放资源
  Future<void> dispose() async {
    await stopListening();
    _controller.close();
    debugPrint('唤醒词服务已释放');
  }
}
