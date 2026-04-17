import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tina_jarvis/core/theme/tina_theme.dart';
import 'package:tina_jarvis/features/hud/components/tina_visuals.dart';
import 'package:tina_jarvis/features/settings/settings_screen.dart';
import 'package:tina_jarvis/features/hermes/hermes_connection.dart';
import 'package:tina_jarvis/features/voice/recognition/speech_service.dart';
import 'package:tina_jarvis/features/voice/tts/tts_service.dart';
import 'package:tina_jarvis/features/voice/wake_word/wake_word_service.dart';
import 'package:tina_jarvis/services/conversation_storage.dart';
import 'package:tina_jarvis/services/emotional_response.dart';

/// TINA 主界面 - 集成所有服务的完整版
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  // 动画控制器
  late AnimationController _glowController;
  late AnimationController _textController;

  // 服务实例
  final HermesConnectionService _hermes = HermesConnectionService();
  final SpeechRecognitionService _speech = SpeechRecognitionService();
  final TTSService _tts = TTSService();
  final WakeWordService _wakeWord = WakeWordService();
  final ConversationStorage _storage = ConversationStorage();
  final EmotionalResponseService _emotional = EmotionalResponseService();

  // 状态
  TinaState _currentState = TinaState.idle;
  String _statusText = 'TINA 初始化中...';
  String _responseText = '';
  bool _isListening = false;
  bool _isWakeWordEnabled = false;
  bool _isConnected = false;
  String? _currentSessionId;

  // 对话历史
  List<Map<String, String>> _conversationHistory = [];

  // Stream subscriptions
  StreamSubscription? _speechSubscription;
  StreamSubscription? _hermesSubscription;
  StreamSubscription? _wakeWordSubscription;

  @override
  void initState() {
    super.initState();
    _initAnimations();
    _initializeServices();
  }

  void _initAnimations() {
    _glowController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _textController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
  }

  /// 初始化所有服务
  Future<void> _initializeServices() async {
    setState(() {
      _statusText = '正在初始化...';
    });

    try {
      // 1. 初始化对话存储
      await _storage.initialize();
      final session = await _storage.createSession(title: 'TINA 对话');
      _currentSessionId = session.id;

      // 2. 初始化 TTS
      await _tts.initialize();

      // 3. 初始化语音识别
      await _speech.initialize();

      // 4. 初始化唤醒词（可选）
      await _wakeWord.initialize();
      _setupWakeWordListener();

      // 5. 连接 Hermes
      await _connectToHermes();

      // 6. 初始化完成
      setState(() {
        _currentState = TinaState.idle;
        _statusText = 'TINA 就绪';
      });

      // 延迟打招呼
      Future.delayed(const Duration(milliseconds: 500), _showGreeting);
    } catch (e) {
      debugPrint('初始化失败: $e');
      setState(() {
        _currentState = TinaState.error;
        _statusText = '初始化失败: $e';
      });
    }
  }

  /// 设置唤醒词监听
  void _setupWakeWordListener() {
    _wakeWordSubscription = _wakeWord.events.listen((event) {
      if (event is WakeWordDetectedEvent) {
        debugPrint('唤醒词检测到: ${event.keyword}');
        _onWakeWordDetected();
      } else if (event is WakeWordErrorEvent) {
        debugPrint('唤醒词错误: ${event.message}');
      }
    });
  }

  /// 连接到 Hermes
  Future<void> _connectToHermes() async {
    setState(() {
      _statusText = '连接 Hermes...';
    });

    // 监听 Hermes 事件
    _hermesSubscription = _hermes.events.listen((event) {
      if (event is HermesConnectedEvent) {
        setState(() {
          _isConnected = true;
          _statusText = 'Hermes 已连接';
        });
        debugPrint('Hermes 已连接');
      } else if (event is HermesDisconnectedEvent) {
        setState(() {
          _isConnected = false;
          _statusText = 'Hermes 已断开';
        });
        debugPrint('Hermes 已断开');
      } else if (event is HermesResponseEvent) {
        _handleHermesResponse(event.content);
      } else if (event is HermesStreamingEvent) {
        _handleHermesStreaming(event.content);
      } else if (event is HermesErrorEvent) {
        debugPrint('Hermes 错误: ${event.message}');
        _handleError(event.message);
      }
    });

    // 连接
    final connected = await _hermes.connect();
    if (!connected) {
      debugPrint('Hermes 连接失败，将在后台重试');
    }
  }

  /// 唤醒词检测到
  void _onWakeWordDetected() {
    HapticFeedback.heavyImpact();
    _startListening();
  }

  /// 显示问候语
  void _showGreeting() {
    final greeting = _emotional.generateGreeting();
    final response = _emotional.generateResponse(
      baseResponse: '$greeting 我是 TINA，你的 AI 助手。',
      emotion: EmotionType.greeting,
    );

    setState(() {
      _currentState = TinaState.speaking;
      _statusText = '在线';
      _responseText = response;
    });

    _textController.forward();
    _tts.speak(response);
  }

  /// 开始监听
  void _startListening() {
    if (_isListening) return;

    setState(() {
      _isListening = true;
      _currentState = TinaState.listening;
      _statusText = '正在聆听...';
      _responseText = '';
    });

    HapticFeedback.mediumImpact();

    // 监听语音识别结果
    _speechSubscription?.cancel();
    _speechSubscription = _speech.events.listen((event) {
      if (event is FinalResultEvent) {
        _stopListening(event.text);
      } else if (event is ErrorEvent) {
        debugPrint('语音识别错误: ${event.message}');
        _stopListening('');
      }
    });

    // 开始听
    _speech.startListening(
      onResult: (text) {
        // 结果会在 stream 中收到
      },
      listenDuration: const Duration(seconds: 30),
    );

    // 超时处理
    Future.delayed(const Duration(seconds: 30), () {
      if (_isListening) {
        _stopListening('');
      }
    });
  }

  /// 停止监听并处理
  void _stopListening(String text) {
    if (!_isListening) return;

    setState(() {
      _isListening = false;
    });

    _speech.stopListening();

    if (text.isEmpty) {
      setState(() {
        _currentState = TinaState.idle;
        _statusText = 'TINA 就绪';
      });
      return;
    }

    // 添加到对话历史
    _conversationHistory.add({'role': 'user', 'content': text});

    // 保存到存储
    if (_currentSessionId != null) {
      _storage.addMessage(
        sessionId: _currentSessionId!,
        role: 'user',
        content: text,
      );
    }

    setState(() {
      _currentState = TinaState.thinking;
      _statusText = '正在思考...';
    });

    // 发送到 Hermes
    _sendToHermes(text);
  }

  /// 发送到 Hermes
  Future<void> _sendToHermes(String text) async {
    if (!_isConnected) {
      // 离线模式，使用本地简单回复
      _handleOfflineResponse(text);
      return;
    }

    try {
      await _hermes.sendVoiceMessage(
        text: text,
        sessionId: _currentSessionId,
        metadata: {
          'history': _conversationHistory,
        },
      );
    } catch (e) {
      debugPrint('发送失败: $e');
      _handleError('发送失败');
    }
  }

  /// 处理 Hermes 回复
  void _handleHermesResponse(String content) {
    debugPrint('收到回复: $content');

    // 添加到对话历史
    _conversationHistory.add({'role': 'assistant', 'content': content});

    // 保存到存储
    if (_currentSessionId != null) {
      _storage.addMessage(
        sessionId: _currentSessionId!,
        role: 'assistant',
        content: content,
      );
    }

    // 应用情感化处理
    final emotionalResponse = _emotional.generateResponse(
      baseResponse: content,
    );

    setState(() {
      _currentState = TinaState.speaking;
      _statusText = '正在回复';
      _responseText = emotionalResponse;
    });

    _textController.forward(from: 0);

    // TTS 播放
    _tts.speak(emotionalResponse);
  }

  /// 处理流式回复（打字机效果）
  void _handleHermesStreaming(String content) {
    setState(() {
      _responseText += content;
    });
  }

  /// 离线模式回复
  void _handleOfflineResponse(String text) {
    final responses = [
      '抱歉，我现在无法连接到服务器。请检查网络连接。',
      '离线模式下我能做的事情有限。但我很高兴你找到我！',
      '我现在在离线状态。不过谢谢你和我说话！',
    ];

    final response = responses[DateTime.now().second % responses.length];
    _handleHermesResponse(response);
  }

  /// 处理错误
  void _handleError(String message) {
    setState(() {
      _currentState = TinaState.error;
      _statusText = '出错了';
      _responseText = '抱歉，遇到了问题: $message';
    });

    _textController.forward(from: 0);
    _tts.speak('抱歉，遇到了问题。$message');
  }

  /// TTS 播放完成
  void _onTTSComplete() {
    setState(() {
      _currentState = TinaState.idle;
      _statusText = 'TINA 就绪';
    });
  }

  /// 切换唤醒词
  Future<void> _toggleWakeWord() async {
    if (_isWakeWordEnabled) {
      await _wakeWord.stopListening();
      setState(() {
        _isWakeWordEnabled = false;
      });
    } else {
      final success = await _wakeWord.startListening();
      setState(() {
        _isWakeWordEnabled = success;
      });
    }
  }

  /// 显示设置
  void _showSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const SettingsScreen()),
    );
  }

  /// 显示对话历史
  void _showConversationHistory() {
    showModalBottomSheet(
      context: context,
      backgroundColor: TinaColors.surface.withOpacity(0.95),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(20),
          height: MediaQuery.of(context).size.height * 0.6,
          child: Column(
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: TinaColors.textMuted,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                '对话历史',
                style: TextStyle(
                  fontSize: 18,
                  color: TinaColors.textPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: _conversationHistory.isEmpty
                    ? const Center(
                        child: Text(
                          '暂无对话',
                          style: TextStyle(color: TinaColors.textSecondary),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _conversationHistory.length,
                        itemBuilder: (context, index) {
                          final msg = _conversationHistory[index];
                          final isUser = msg['role'] == 'user';
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isUser
                                  ? TinaColors.primary.withOpacity(0.2)
                                  : TinaColors.surface,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isUser ? '你' : 'TINA',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isUser
                                        ? TinaColors.primary
                                        : TinaColors.accent,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  msg['content'] ?? '',
                                  style: const TextStyle(
                                    color: TinaColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 车载模式（预留）
  void _showCarMode() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('车载模式开发中...'),
        backgroundColor: TinaColors.surface,
      ),
    );
  }

  @override
  void dispose() {
    _glowController.dispose();
    _textController.dispose();
    _speechSubscription?.cancel();
    _hermesSubscription?.cancel();
    _wakeWordSubscription?.cancel();
    _tts.dispose();
    _wakeWord.dispose();
    _hermes.dispose();
    _storage.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TinaColors.background,
      body: SafeArea(
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                TinaColors.background,
                TinaColors.backgroundDark,
                TinaColors.background.withOpacity(0.95),
              ],
            ),
          ),
          child: Column(
            children: [
              _buildStatusBar(),
              Expanded(child: _buildMainContent()),
              _buildControlArea(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // 左侧：时间
          StreamBuilder(
            stream: Stream.periodic(const Duration(seconds: 1)),
            builder: (context, snapshot) {
              final now = DateTime.now();
              return Text(
                '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w300,
                  color: TinaColors.textPrimary,
                  fontFamily: 'Orbitron',
                ),
              );
            },
          ),

          // 中间：唤醒词状态
          GestureDetector(
            onTap: _toggleWakeWord,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: _isWakeWordEnabled
                    ? TinaColors.primary.withOpacity(0.2)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: _isWakeWordEnabled
                      ? TinaColors.primary
                      : TinaColors.textMuted,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _isWakeWordEnabled ? Icons.hearing : Icons.hearing_disabled,
                    size: 16,
                    color: _isWakeWordEnabled
                        ? TinaColors.primary
                        : TinaColors.textMuted,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _isWakeWordEnabled ? '唤醒词' : '唤醒词',
                    style: TextStyle(
                      fontSize: 12,
                      color: _isWakeWordEnabled
                          ? TinaColors.primary
                          : TinaColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 右侧：状态指示器
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _isConnected ? TinaColors.online : TinaColors.offline,
                  boxShadow: [
                    BoxShadow(
                      color: _isConnected
                          ? TinaColors.online
                          : TinaColors.offline,
                      blurRadius: 8,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'HERMES',
                style: TextStyle(
                  fontSize: 12,
                  color: TinaColors.textSecondary,
                  letterSpacing: 2,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMainContent() {
    return Stack(
      alignment: Alignment.center,
      children: [
        // HUD 背景网格
        _buildHUDBackground(),

        // 中央内容
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // TINA 眼睛动画
            Hero(
              tag: 'tina_eye',
              child: TinaEye(
                state: _currentState,
                size: 200,
              ),
            ),

            const SizedBox(height: 40),

            // 音频波形
            AnimatedAudioWaveform(
              state: _currentState,
              maxHeight: 60,
            ),

            const SizedBox(height: 40),

            // 状态文字
            Text(
              _statusText,
              style: TextStyle(
                fontSize: 18,
                color: _getStateColor(),
                fontWeight: FontWeight.w500,
                letterSpacing: 2,
                shadows: [
                  Shadow(
                    color: _getStateColor().withOpacity(0.5),
                    blurRadius: 10,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // 回复文字
            if (_responseText.isNotEmpty)
              AnimatedBuilder(
                animation: _textController,
                builder: (context, child) {
                  return Opacity(
                    opacity: _textController.value,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 30,
                        vertical: 20,
                      ),
                      margin: const EdgeInsets.symmetric(horizontal: 30),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        color: TinaColors.surface.withOpacity(0.5),
                        border: Border.all(
                          color: TinaColors.primary.withOpacity(0.3),
                          width: 1,
                        ),
                      ),
                      child: Text(
                        _responseText,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 16,
                          color: TinaColors.textPrimary,
                          height: 1.5,
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildControlArea() {
    return Container(
      padding: const EdgeInsets.all(20),
      child: SafeArea(
        child: Column(
          children: [
            // 主按钮 - 长按说话
            GestureDetector(
              onTapDown: (_) => _startListening(),
              onTapUp: (_) {
                if (_isListening) {
                  _speech.stopListening();
                }
              },
              onTapCancel: () {
                if (_isListening) {
                  _speech.stopListening();
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _isListening
                      ? TinaColors.listening
                      : TinaColors.primary,
                  boxShadow: [
                    BoxShadow(
                      color: (_isListening
                              ? TinaColors.listening
                              : TinaColors.primary)
                          .withOpacity(0.5),
                      blurRadius: _isListening ? 40 : 20,
                      spreadRadius: _isListening ? 10 : 5,
                    ),
                  ],
                ),
                child: Icon(
                  _isListening ? Icons.mic : Icons.mic_none,
                  size: 40,
                  color: TinaColors.background,
                ),
              ),
            ),

            const SizedBox(height: 16),

            Text(
              _isListening ? '松开结束' : '按住说话',
              style: TextStyle(
                fontSize: 14,
                color: _isListening
                    ? TinaColors.listening
                    : TinaColors.textSecondary,
              ),
            ),

            const SizedBox(height: 20),

            // 底部按钮行
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildBottomButton(
                  icon: Icons.directions_car,
                  label: '车载',
                  onTap: _showCarMode,
                ),
                _buildBottomButton(
                  icon: Icons.history,
                  label: '对话',
                  onTap: _showConversationHistory,
                ),
                _buildBottomButton(
                  icon: Icons.settings,
                  label: '设置',
                  onTap: _showSettings,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Column(
            children: [
              Icon(
                icon,
                color: TinaColors.textSecondary,
                size: 24,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  color: TinaColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHUDBackground() {
    return AnimatedBuilder(
      animation: _glowController,
      builder: (context, child) {
        return CustomPaint(
          size: Size.infinite,
          painter: _HUDGridPainter(
            glowOpacity: 0.1 + _glowController.value * 0.1,
          ),
        );
      },
    );
  }

  Color _getStateColor() {
    switch (_currentState) {
      case TinaState.idle:
        return TinaColors.idle;
      case TinaState.listening:
        return TinaColors.listening;
      case TinaState.thinking:
        return TinaColors.thinking;
      case TinaState.speaking:
        return TinaColors.speaking;
      case TinaState.error:
        return Colors.red;
      case TinaState.offline:
        return Colors.grey;
    }
  }
}

/// HUD 背景网格绘制
class _HUDGridPainter extends CustomPainter {
  final double glowOpacity;

  _HUDGridPainter({required this.glowOpacity});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = TinaColors.primary.withOpacity(glowOpacity)
      ..strokeWidth = 0.5;

    // 绘制网格
    const spacing = 40.0;
    for (double i = 0; i < size.width; i += spacing) {
      canvas.drawLine(Offset(i, 0), Offset(i, size.height), paint);
    }
    for (double i = 0; i < size.height; i += spacing) {
      canvas.drawLine(Offset(0, i), Offset(size.width, i), paint);
    }

    // 绘制 HUD 边框装饰
    final borderPaint = Paint()
      ..color = TinaColors.primary.withOpacity(glowOpacity * 2)
      ..strokeWidth = 1;

    const cornerSize = 30.0;
    // 左上角
    canvas.drawLine(Offset(20, 20), Offset(20 + cornerSize, 20), borderPaint);
    canvas.drawLine(Offset(20, 20), Offset(20, 20 + cornerSize), borderPaint);

    // 右上角
    canvas.drawLine(
        Offset(size.width - 20, 20), Offset(size.width - 20 - cornerSize, 20), borderPaint);
    canvas.drawLine(
        Offset(size.width - 20, 20), Offset(size.width - 20, 20 + cornerSize), borderPaint);

    // 左下角
    canvas.drawLine(Offset(20, size.height - 20),
        Offset(20 + cornerSize, size.height - 20), borderPaint);
    canvas.drawLine(Offset(20, size.height - 20),
        Offset(20, size.height - 20 - cornerSize), borderPaint);

    // 右下角
    canvas.drawLine(Offset(size.width - 20, size.height - 20),
        Offset(size.width - 20 - cornerSize, size.height - 20), borderPaint);
    canvas.drawLine(Offset(size.width - 20, size.height - 20),
        Offset(size.width - 20, size.height - 20 - cornerSize), borderPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
