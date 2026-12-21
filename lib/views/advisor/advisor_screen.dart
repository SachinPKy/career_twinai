import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../services/api_service.dart';

class AdvisorScreen extends StatefulWidget {
  final String userId;
  const AdvisorScreen({super.key, this.userId = ''});

  @override
  State<AdvisorScreen> createState() => _AdvisorScreenState();
}

class _AdvisorScreenState extends State<AdvisorScreen> {
  final TextEditingController _inputController = TextEditingController();
  bool _isGenerating = false;
  final _scroll = ScrollController();
  void _showLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(_scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  final List<Map<String, dynamic>> _messages = [];

  @override
  void initState() {
    super.initState();
    _messages.add({
      'sender': 'ai',
      'text':
          '### What would you like to learn?\nAsk about your target role, a skill gap or a project. Your question, target role and skill list may go to external AI providers. Leave out personal details.'
    });
  }

  List<String> get _quickChips => [
        'What should I learn next?',
        'What should I learn before Docker?',
        'Which skills do data analysts need?'
      ];

  void _sendMessage() async {
    final text = _inputController.text.trim();
    if (text.isEmpty || _isGenerating) return;
    setState(() {
      _messages.add({'sender': 'user', 'text': text});
      _inputController.clear();
      _isGenerating = true;
    });
    _showLatest();
    final result = await ApiService().sendRAGChat(widget.userId, text);
    if (!mounted) return;
    setState(() {
      _messages.add({
        'sender': 'ai',
        'text': result?['answer'] ??
            'The advisor could not respond. Check your connection or sign in again. You can still compare a job with your skills in the opportunity planner.',
        'citations': result?['citations']
      });
      _isGenerating = false;
    });
    _showLatest();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _inputController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const titleText = 'CareerTwin AI Advisor';
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface.withOpacity(0.95),
        elevation: 1,
        title: Text(titleText,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.all(16),
                itemCount: _messages.length,
                itemBuilder: (context, index) {
                  final msg = _messages[index];
                  final isUser = msg['sender'] == 'user';
                  final text = (msg['text'] ?? '') as String;
                  final citations = msg['citations'] as List<dynamic>?;

                  return Align(
                    alignment:
                        isUser ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width * 0.88),
                      decoration: BoxDecoration(
                        color: isUser
                            ? AppColors.primary
                            : AppColors.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(16),
                        border: isUser
                            ? null
                            : Border.all(color: const Color(0xFFE8E3DC)),
                        boxShadow: isUser
                            ? [
                                BoxShadow(
                                  color: AppColors.primary.withOpacity(0.2),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ]
                            : [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.04),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!isUser) ...[
                            const CircleAvatar(
                              radius: 12,
                              backgroundColor: AppColors.primaryFixed,
                              child: Icon(Icons.auto_awesome,
                                  size: 12, color: AppColors.primary),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Flexible(
                            child: StructuredChatMessage(
                              text: text,
                              isUser: isUser,
                              citations: citations,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),

            if (_isGenerating)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
                child: Row(
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: AppColors.primary),
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Checking the career library…',
                      style: TextStyle(
                          fontSize: 11,
                          fontStyle: FontStyle.italic,
                          color: AppColors.primary),
                    ),
                  ],
                ),
              ),

            // Quick Prompt Chips
            Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: _quickChips
                    .map((chipLabel) => _buildPromptChip(chipLabel))
                    .toList(),
              ),
            ),

            // Input Field
            Container(
              padding: const EdgeInsets.all(12),
              decoration: const BoxDecoration(
                color: AppColors.surfaceContainerLowest,
                border: Border(top: BorderSide(color: Color(0xFFE8E3DC))),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputController,
                      maxLength: 2000,
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: 'Ask CareerTwin AI anything...',
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: _sendMessage,
                    icon: const Icon(Icons.send, color: AppColors.primary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPromptChip(String label) {
    return Padding(
      padding: const EdgeInsets.only(right: 8.0),
      child: ActionChip(
        label: Text(label,
            style: const TextStyle(
                fontSize: 11,
                color: AppColors.primary,
                fontWeight: FontWeight.w600)),
        backgroundColor: AppColors.primaryFixed.withOpacity(0.3),
        onPressed: () {
          _inputController.text = label;
          _sendMessage();
        },
      ),
    );
  }
}

class StructuredChatMessage extends StatelessWidget {
  final String text;
  final bool isUser;
  final List<dynamic>? citations;

  const StructuredChatMessage({
    super.key,
    required this.text,
    required this.isUser,
    this.citations,
  });

  @override
  Widget build(BuildContext context) {
    if (isUser) {
      return Text(
        text,
        style: const TextStyle(
            fontSize: 13,
            height: 1.4,
            color: Colors.white,
            fontWeight: FontWeight.w500),
      );
    }

    final blocks = _parseMarkdownBlocks(text);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...blocks,
        if (citations != null && citations!.isNotEmpty) ...[
          const SizedBox(height: 10),
          const Divider(height: 1, color: Color(0xFFE8E3DC)),
          const SizedBox(height: 8),
          const Row(
            children: [
              Icon(Icons.auto_awesome, size: 12, color: AppColors.primary),
              SizedBox(width: 4),
              Text(
                'Retrieved career notes',
                style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: citations!.map((c) {
              final src = (c['source'] ?? 'Doc').toString();
              final sec = (c['section'] ?? '').toString();
              return ActionChip(
                  avatar: const Icon(Icons.menu_book_outlined, size: 16),
                  label: Text(src, overflow: TextOverflow.ellipsis),
                  onPressed: () => showDialog<void>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                              title: Text(src),
                              content: SingleChildScrollView(
                                  child: SelectableText(
                                      c['excerpt']?.toString() ?? sec)),
                              actions: [
                                TextButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    child: const Text('Close'))
                              ])));
            }).toList(),
          ),
        ],
      ],
    );
  }

  List<Widget> _parseMarkdownBlocks(String rawText) {
    String cleanText = rawText;
    if (cleanText.contains('📚 Grounded Evidence Citations:')) {
      cleanText = cleanText.split('📚 Grounded Evidence Citations:')[0].trim();
    }

    final lines = cleanText.split('\n');
    final List<Widget> widgets = [];

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) {
        widgets.add(const SizedBox(height: 4));
        continue;
      }

      // 1. Heading (#, ##, ###)
      if (line.startsWith('#')) {
        final headingText = line.replaceAll(RegExp(r'^#+\s*'), '').trim();
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 3.5,
                  height: 14,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    headingText,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }
      // 2. Bullet list (- or * or •)
      else if (line.startsWith('- ') ||
          line.startsWith('* ') ||
          line.startsWith('• ')) {
        final bulletText = line.substring(2).trim();
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(left: 4, top: 2, bottom: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 5),
                  child: Icon(Icons.circle, size: 5, color: AppColors.primary),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: AppColors.onSurface),
                      children: _buildInlineSpans(bulletText),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }
      // 3. Numbered list (1., 2., etc)
      else if (RegExp(r'^\d+\.\s+').hasMatch(line)) {
        final match = RegExp(r'^(\d+\.)\s+(.*)$').firstMatch(line);
        final numPrefix = match?.group(1) ?? '1.';
        final numText = match?.group(2) ?? line;

        widgets.add(
          Padding(
            padding: const EdgeInsets.only(left: 4, top: 2, bottom: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  numPrefix,
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: AppColors.onSurface),
                      children: _buildInlineSpans(numText),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }
      // 4. Quote / Callout (> or [Note])
      else if (line.startsWith('>') ||
          (line.startsWith('[') && line.contains('Note'))) {
        final calloutText = line.replaceAll(RegExp(r'^>\s*'), '').trim();
        widgets.add(
          Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.tertiaryFixed.withOpacity(0.4),
              borderRadius: BorderRadius.circular(8),
              border: const Border(
                  left: BorderSide(color: AppColors.tertiary, width: 3)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline,
                    size: 14, color: AppColors.tertiary),
                const SizedBox(width: 6),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.onTertiaryFixed,
                          height: 1.35),
                      children: _buildInlineSpans(calloutText),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }
      // 5. Standard text
      else {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: RichText(
              text: TextSpan(
                style: const TextStyle(
                    fontSize: 12.5, height: 1.4, color: AppColors.onSurface),
                children: _buildInlineSpans(line),
              ),
            ),
          ),
        );
      }
    }

    return widgets;
  }

  List<TextSpan> _buildInlineSpans(String text) {
    final List<TextSpan> spans = [];
    final RegExp boldRegex = RegExp(r'\*\*(.*?)\*\*');
    int currentIndex = 0;

    for (final Match match in boldRegex.allMatches(text)) {
      if (match.start > currentIndex) {
        spans.add(TextSpan(text: text.substring(currentIndex, match.start)));
      }
      final boldContent = match.group(1) ?? '';
      spans.add(
        TextSpan(
          text: boldContent,
          style: const TextStyle(
              fontWeight: FontWeight.bold, color: AppColors.primary),
        ),
      );
      currentIndex = match.end;
    }

    if (currentIndex < text.length) {
      spans.add(TextSpan(text: text.substring(currentIndex)));
    }

    return spans;
  }
}
