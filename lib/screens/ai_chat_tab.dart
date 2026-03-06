import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter/services.dart';
import '../services/ai_service.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../utils/app_theme.dart';

class AIChatTab extends StatefulWidget {
  const AIChatTab({super.key});

  @override
  State<AIChatTab> createState() => _AIChatTabState();
}

class _AIChatTabState extends State<AIChatTab> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final AIService _aiService = AIService();
  bool _isLoading = false;

  void _sendMessage() async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;

    setState(() => _isLoading = true);
    _textController.clear();
    _scrollToBottom();

    await _aiService.sendMessage(text);

    if (mounted) {
      setState(() => _isLoading = false);
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Column(
          children: [
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: _aiService.getMessagesStream(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const Center(
                        child: CircularProgressIndicator(
                            color: AppTheme.accentIndigo));
                  }

                  final docs = snapshot.data?.docs ?? [];
                  _scrollToBottom();

                  return ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 120),
                    itemCount: docs.length,
                    itemBuilder: (context, index) {
                      final data = docs[index].data() as Map<String, dynamic>;
                      final isNewest = index == docs.length - 1;
                      return MessageBubble(
                        isNewest: isNewest,
                        message: AIChatMessage(
                          text: data['text'] ?? '',
                          isUser: data['isUser'] ?? false,
                        ),
                      )
                          .animate()
                          .fadeIn(delay: 50.ms, duration: 500.ms)
                          .slideY(begin: 0.1, curve: Curves.easeOutQuart);
                    },
                  );
                },
              ),
            ),
            if (_isLoading)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                          color: AppTheme.accentCyan, shape: BoxShape.circle),
                    )
                        .animate(onPlay: (c) => c.repeat())
                        .scale(duration: 600.ms, curve: Curves.easeInOut),
                    const SizedBox(width: 8),
                    const Text(
                      'Thinking AI...',
                      style: TextStyle(
                          color: AppTheme.accentCyan,
                          fontSize: 11,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w900),
                    )
                        .animate(onPlay: (c) => c.repeat())
                        .shimmer(duration: 2.seconds, color: Colors.white24),
                  ],
                ),
              ),
            _buildMessageInput(),
            const SizedBox(
              height: 30,
            )
          ],
        ),
      ],
    );
  }

  Widget _buildMessageInput() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
      child: Row(
        children: [
          Expanded(
            child: AppTheme.glassCard(
              borderRadius: BorderRadius.circular(32),
              opacity: 0.12,
              child: TextField(
                controller: _textController,
                style: const TextStyle(color: Colors.white, fontSize: 16),
                decoration: InputDecoration(
                  hintText: 'Ask the AI...',
                  hintStyle: TextStyle(color: Colors.white.withOpacity(0.3)),
                  border: InputBorder.none,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
                ),
                onSubmitted: (_) {
                  HapticFeedback.lightImpact();
                  _sendMessage();
                },
              ),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            height: 54,
            width: 54,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                  colors: [AppTheme.accentIndigo, AppTheme.accentCyan]),
              shape: BoxShape.circle,
              boxShadow: AppTheme.neonGlow(AppTheme.accentCyan),
            ),
            child: IconButton(
              onPressed: () {
                HapticFeedback.mediumImpact();
                _sendMessage();
              },
              icon: const Icon(Icons.auto_awesome_rounded,
                  color: Colors.white, size: 22),
            ),
          ),
        ],
      ),
    ).animate().fadeIn(delay: 400.ms).slideY(begin: 0.3);
  }
}

class AIChatMessage {
  final String text;
  final bool isUser;
  AIChatMessage({required this.text, required this.isUser});
}

class MessageBubble extends StatelessWidget {
  final AIChatMessage message;
  final bool isNewest;

  const MessageBubble({
    super.key,
    required this.message,
    this.isNewest = false,
  });

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8.0),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: isUser
            ? BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppTheme.accentIndigo,
                    AppTheme.accentIndigo.withOpacity(0.7)
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(24),
                  topRight: Radius.circular(24),
                  bottomLeft: Radius.circular(24),
                ),
                boxShadow: AppTheme.neonGlow(AppTheme.accentIndigo),
              )
            : BoxDecoration(
                color: Colors.white.withOpacity(0.08),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(24),
                  topRight: Radius.circular(24),
                  bottomRight: Radius.circular(24),
                ),
                //
              ),
        constraints:
            BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
        child: (!isUser && isNewest)
            ? TypewriterMarkdown(
                text: message.text,
                style: const TextStyle(
                    color: Colors.white, fontSize: 16, height: 1.5),
              )
            : MarkdownBody(
                data: message.text,
                styleSheet: MarkdownStyleSheet(
                  p: const TextStyle(
                      color: Colors.white, fontSize: 16, height: 1.5),
                ),
              ),
      ),
    );
  }
}

class TypewriterMarkdown extends StatefulWidget {
  final String text;
  final TextStyle style;

  const TypewriterMarkdown({
    super.key,
    required this.text,
    required this.style,
  });

  @override
  State<TypewriterMarkdown> createState() => _TypewriterMarkdownState();
}

class _TypewriterMarkdownState extends State<TypewriterMarkdown> {
  String _displayedText = "";
  int _currentIndex = 0;
  bool _isFinished = false;

  @override
  void initState() {
    super.initState();
    _startTyping();
  }

  void _startTyping() async {
    final characters = widget.text.characters.toList();
    while (_currentIndex < characters.length && mounted) {
      await Future.delayed(const Duration(milliseconds: 15));
      if (mounted) {
        setState(() {
          _displayedText += characters[_currentIndex];
          _currentIndex++;
        });
      }
    }
    if (mounted) {
      setState(() {
        _isFinished = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return MarkdownBody(
      data: _displayedText,
      styleSheet: MarkdownStyleSheet(
        p: widget.style,
        code: TextStyle(
          backgroundColor: Colors.black.withOpacity(0.3),
          color: AppTheme.accentCyan,
          fontSize: 14,
          fontFamily: 'Monospace',
        ),
        codeblockDecoration: BoxDecoration(
          color: Colors.black.withOpacity(0.2),
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }
}
