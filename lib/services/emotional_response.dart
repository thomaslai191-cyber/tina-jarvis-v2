import 'dart:math';
import 'package:flutter/foundation.dart';

/// 情感类型
enum EmotionType {
  happy,    // 开心
  excited,  // 兴奋
  thinking, // 思考中
  sleepy,   // 困了
  confused, // 困惑
  helpful,  // 乐于助人
  neutral,  // 中性
  sorry,    // 抱歉
  greeting, // 问候
}

/// 情感化回复服务
class EmotionalResponseService {
  static final EmotionalResponseService _instance = EmotionalResponseService._internal();
  factory EmotionalResponseService() => _instance;
  EmotionalResponseService._internal();

  final Random _random = Random();

  /// 根据输入内容和上下文生成情感化回复
  String generateResponse({
    required String baseResponse,
    EmotionType? emotion,
    String? userName,
    Map<String, dynamic>? context,
  }) {
    // 选择情感（如果没有指定，根据内容推断）
    final selectedEmotion = emotion ?? _inferEmotion(baseResponse, context);

    // 应用情感修饰
    return _applyEmotion(baseResponse, selectedEmotion, userName: userName);
  }

  /// 根据内容推断情感
  EmotionType _inferEmotion(String text, Map<String, dynamic>? context) {
    final lowerText = text.toLowerCase();

    // 检查问候语
    if (lowerText.contains('你好') || 
        lowerText.contains('hi') || 
        lowerText.contains('hello') ||
        lowerText.contains('早上') ||
        lowerText.contains('晚上') ||
        lowerText.contains('下午')) {
      return EmotionType.greeting;
    }

    // 检查感谢
    if (lowerText.contains('谢谢') || 
        lowerText.contains('感谢') ||
        lowerText.contains('thank')) {
      return EmotionType.happy;
    }

    // 检查问题
    if (lowerText.contains('怎么') || 
        lowerText.contains('如何') ||
        lowerText.contains('?') ||
        lowerText.contains('吗')) {
      return EmotionType.thinking;
    }

    // 检查抱歉
    if (lowerText.contains('对不起') || 
        lowerText.contains('抱歉') ||
        lowerText.contains('不好意思')) {
      return EmotionType.sorry;
    }

    // 检查帮助请求
    if (lowerText.contains('帮') || 
        lowerText.contains('请') ||
        lowerText.contains('帮我')) {
      return EmotionType.helpful;
    }

    // 检查兴奋内容
    if (lowerText.contains('好') && lowerText.contains('厉害')) {
      return EmotionType.excited;
    }

    return EmotionType.neutral;
  }

  /// 应用情感修饰
  String _applyEmotion(String text, EmotionType emotion, {String? userName}) {
    // 获取情感前缀和后缀
    final prefix = _getEmotionPrefix(emotion);
    final suffix = _getEmotionSuffix(emotion);

    // 决定是添加前缀还是后缀
    final usePrefix = _random.nextBool();

    if (usePrefix && prefix.isNotEmpty) {
      // 随机选择前缀变体
      final prefixVariant = prefix[_random.nextInt(prefix.length)];
      return '$prefixVariant$text';
    } else if (suffix.isNotEmpty) {
      // 后缀
      final suffixVariant = suffix[_random.nextInt(suffix.length)];
      // 检查是否需要添加用户名称
      String finalSuffix = suffixVariant;
      if (suffixVariant.contains('{name}') && userName != null) {
        finalSuffix = suffixVariant.replaceAll('{name}', userName);
      }
      return '$text$finalSuffix';
    }

    return text;
  }

  /// 获取情感前缀
  List<String> _getEmotionPrefix(EmotionType emotion) {
    switch (emotion) {
      case EmotionType.happy:
        return ['太棒了！', '很好！', '开心！', '好耶！'];
      case EmotionType.excited:
        return ['哇！', '太厉害了！', '哇哇！', '太酷了！'];
      case EmotionType.thinking:
        return ['嗯...', '让我想想...', '这个问题...'];
      case EmotionType.sleepy:
        return ['嗯～', '有点困了...', 'zzZ...'];
      case EmotionType.confused:
        return ['嗯？', '这个...', '有点奇怪...', '不太明白...'];
      case EmotionType.helpful:
        return ['好的！', '没问题！', '我来帮你！', '交给我！'];
      case EmotionType.sorry:
        return ['抱歉...', '不好意思...', '对不起...'];
      case EmotionType.greeting:
        return ['你好！', '嗨！', '嘿！', '你好呀！'];
      case EmotionType.neutral:
        return [];
    }
  }

  /// 获取情感后缀
  List<String> _getEmotionSuffix(EmotionType emotion) {
    switch (emotion) {
      case EmotionType.happy:
        return [' 😊', ' 😊', ' ✨', ' 💜'];
      case EmotionType.excited:
        return [' 🎉', ' ✨✨', ' 🔥', ' 💪'];
      case EmotionType.thinking:
        return [' 🤔', ' 🤔', ' 💭'];
      case EmotionType.sleepy:
        return [' 😴', ' 💤', ' zzZ'];
      case EmotionType.confused:
        return [' ❓', ' 🤔', ' 🧐'];
      case EmotionType.helpful:
        return [' 👍', ' 😊', ' 💪', ' ✨'];
      case EmotionType.sorry:
        return [' 😔', ' 🙏', ''];
      case EmotionType.greeting:
        return [' 👋', ' 😊', ''];
      case EmotionType.neutral:
        return [' 💜', '', ''];
    }
  }

  /// 根据时间生成问候语
  String generateGreeting({String? userName}) {
    final hour = DateTime.now().hour;
    String greeting;

    if (hour >= 5 && hour < 12) {
      greeting = '早上好';
    } else if (hour >= 12 && hour < 14) {
      greeting = '中午好';
    } else if (hour >= 14 && hour < 18) {
      greeting = '下午好';
    } else if (hour >= 18 && hour < 22) {
      greeting = '晚上好';
    } else {
      greeting = '夜深了';
    }

    if (userName != null) {
      return '$greeting，$userName！';
    }
    return '$greeting！';
  }

  /// 生成随机赞美国语
  List<String> _compliments = [
    '你今天看起来很精神！',
    '加油！你可以的！',
    '有什么我可以帮到你的吗？',
    '我很乐意为你效劳 💜',
    '期待你的下一个问题！',
  ];

  String getRandomCompliment() {
    return _compliments[_random.nextInt(_compliments.length)];
  }
}

/// 情感状态管理
class EmotionalState {
  final EmotionType currentEmotion;
  final DateTime timestamp;
  final String? reason;

  EmotionalState({
    required this.currentEmotion,
    DateTime? timestamp,
    this.reason,
  }) : timestamp = timestamp ?? DateTime.now();
}

/// 情感上下文
class EmotionalContext {
  /// 根据上下文判断情感
  static EmotionType fromContext(Map<String, dynamic>? context) {
    if (context == null) return EmotionType.neutral;

    // 从上下文获取情感信息
    final emotionStr = context['emotion'] as String?;
    if (emotionStr != null) {
      return EmotionType.values.firstWhere(
        (e) => e.name == emotionStr,
        orElse: () => EmotionType.neutral,
      );
    }

    // 检查连续错误
    final errorCount = context['error_count'] as int?;
    if (errorCount != null && errorCount >= 3) {
      return EmotionType.sorry;
    }

    // 检查时间
    final hour = DateTime.now().hour;
    if (hour >= 22 || hour < 6) {
      return EmotionType.sleepy;
    }

    return EmotionType.neutral;
  }
}
