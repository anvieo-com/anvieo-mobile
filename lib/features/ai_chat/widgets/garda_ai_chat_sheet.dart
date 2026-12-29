import 'package:material_ui/material_ui.dart';
import '../../home/widgets/garda_ai_sphere.dart';
import '../controllers/garda_ai_controller.dart';
import '../models/garda_chat_model.dart';

class GardaAiChatSheet extends StatefulWidget {
  const GardaAiChatSheet({super.key});

  @override
  State<GardaAiChatSheet> createState() => _GardaAiChatSheetState();
}

class _GardaAiChatSheetState extends State<GardaAiChatSheet> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();

  static const Color _bgDark = Color(0xFF0F1426);
  static const Color _cardDark = Color(0xFF19203D);
  static const Color _cardAiMsg = Color(0xFF222B52);
  static const Color _borderDark = Color(0xFF2E386B);
  static const Color _accentPurple = Color(0xFF7C3AED);

  final List<String> _quickPrompts = [
    'Cara ajukan cuti',
    'Cek jadwal shift',
    'Pengajuan izin sakit',
    'Panduan absensi',
  ];

  @override
  void initState() {
    super.initState();
    gardaAiController.addListener(_onControllerUpdate);
  }

  @override
  void dispose() {
    gardaAiController.removeListener(_onControllerUpdate);
    _inputController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onControllerUpdate() {
    if (mounted) {
      setState(() {});
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _handleSend([String? presetText]) {
    final text = presetText ?? _inputController.text;
    if (text.trim().isEmpty) return;

    if (presetText == null) {
      _inputController.clear();
    }
    gardaAiController.sendMessage(text);
  }

  @override
  Widget build(BuildContext context) {
    final isOpen = gardaAiController.isOpen;
    final size = MediaQuery.of(context).size;
    final sheetHeight = size.height * 0.85;

    return PopScope(
      canPop: !isOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && isOpen) {
          gardaAiController.closeChat();
        }
      },
      child: IgnorePointer(
        ignoring: !isOpen,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          color: isOpen ? Colors.black.withValues(alpha: 0.55) : Colors.transparent,
          child: Stack(
            children: [
              // Backdrop tap to dismiss/minimize
              if (isOpen)
                Positioned.fill(
                  child: GestureDetector(
                    onTap: () => gardaAiController.closeChat(),
                    behavior: HitTestBehavior.opaque,
                  ),
                ),

            // Animated Slide-up Sheet
            AnimatedPositioned(
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
              left: 0,
              right: 0,
              bottom: isOpen ? 0 : -sheetHeight - 50,
              height: sheetHeight,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  decoration: const BoxDecoration(
                    color: _bgDark,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black54,
                        blurRadius: 25,
                        offset: Offset(0, -6),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      _buildHandleBar(),
                      _buildHeader(),
                      const Divider(color: _borderDark, height: 1),
                      Expanded(child: _buildChatBody()),
                      _buildInputArea(),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }

  Widget _buildHandleBar() {
    return GestureDetector(
      onTap: () => gardaAiController.minimizeChat(),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 12, 12),
      child: Row(
        children: [
          const GardaAiSphere(size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Text(
                      'Garda AI',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.3,
                      ),
                    ),
                    SizedBox(width: 6),
                    Icon(Icons.verified_rounded, color: Color(0xFF38BDF8), size: 14),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: const [
                    CircleAvatar(radius: 3.5, backgroundColor: Color(0xFF4ADE80)),
                    SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        'Asisten Virtual ANVIEO',
                        style: TextStyle(color: Colors.white60, fontSize: 11),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Sesi Baru button
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => gardaAiController.startNewSession(),
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: _cardDark,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _borderDark),
              ),
              child: const Icon(
                Icons.add_rounded,
                color: Color(0xFFC084FC),
                size: 20,
              ),
            ),
          ),
          const SizedBox(width: 4),
          // Minimize button
          IconButton(
            padding: const EdgeInsets.all(4),
            constraints: const BoxConstraints(),
            tooltip: 'Tutup',
            icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white70, size: 26),
            onPressed: () => gardaAiController.minimizeChat(),
          ),
        ],
      ),
    );
  }

  Widget _buildChatBody() {
    final messages = gardaAiController.messages;
    final isTyping = gardaAiController.isTyping;

    return ListView(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      children: [
        for (final msg in messages) _buildMessageBubble(msg),
        if (isTyping) _buildTypingIndicator(),
        if (messages.length <= 1) _buildQuickPromptPills(),
      ],
    );
  }

  Widget _buildQuickPromptPills() {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Pertanyaan Populer:',
            style: TextStyle(color: Colors.white54, fontSize: 10, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _quickPrompts.map((prompt) {
              return InkWell(
                onTap: () => _handleSend(prompt),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: _cardDark,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _borderDark),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.auto_awesome, color: Color(0xFFC084FC), size: 11),
                      const SizedBox(width: 5),
                      Text(
                        prompt,
                        style: const TextStyle(color: Colors.white70, fontSize: 10.5, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(GardaChatMessage msg) {
    if (msg.isUser) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_accentPurple, Color(0xFF6D28D9)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(14),
                    topRight: Radius.circular(14),
                    bottomLeft: Radius.circular(14),
                    bottomRight: Radius.circular(3),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: _accentPurple.withValues(alpha: 0.25),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  msg.text,
                  style: const TextStyle(color: Colors.white, fontSize: 11.5, height: 1.35),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            margin: const EdgeInsets.only(right: 7, top: 2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _accentPurple.withValues(alpha: 0.2),
              border: Border.all(color: _accentPurple.withValues(alpha: 0.5)),
            ),
            child: const Center(
              child: Icon(Icons.auto_awesome, color: Color(0xFFC084FC), size: 12),
            ),
          ),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _cardAiMsg,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(3),
                  topRight: Radius.circular(14),
                  bottomLeft: Radius.circular(14),
                  bottomRight: Radius.circular(14),
                ),
                border: Border.all(color: _borderDark.withValues(alpha: 0.6)),
              ),
              child: Text(
                msg.text,
                style: const TextStyle(color: Colors.white, fontSize: 11.5, height: 1.35),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTypingIndicator() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: _cardDark,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _borderDark),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 10,
                  height: 10,
                  child: CircularProgressIndicator(strokeWidth: 1.8, color: Color(0xFFC084FC)),
                ),
                SizedBox(width: 6),
                Text(
                  'Garda AI sedang mengetik...',
                  style: TextStyle(color: Colors.white60, fontSize: 10.5, fontStyle: FontStyle.italic),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputArea() {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
      decoration: const BoxDecoration(
        color: _cardDark,
        border: Border(top: BorderSide(color: _borderDark, width: 1)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: TextField(
                  controller: _inputController,
                  focusNode: _focusNode,
                  style: const TextStyle(
                    color: Colors.black87,
                    fontSize: 11.5,
                    height: 1.2,
                    fontWeight: FontWeight.w500,
                  ),
                  cursorColor: _accentPurple,
                  decoration: const InputDecoration(
                    hintText: 'Tanyakan sesuatu pada Garda AI...',
                    hintStyle: TextStyle(color: Colors.black45, fontSize: 10.5),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  ),
                  onSubmitted: (_) => _handleSend(),
                ),
              ),
            ),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: () => _handleSend(),
              child: Container(
                width: 32,
                height: 32,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [_accentPurple, Color(0xFF6D28D9)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: const Icon(Icons.send_rounded, color: Colors.white, size: 15),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
