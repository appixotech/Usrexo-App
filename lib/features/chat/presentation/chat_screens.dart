import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:socket_io_client/socket_io_client.dart' as sio;
import '../../../core/network/api_client.dart';
import '../../../core/storage/token_storage.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/providers/auth_provider.dart';

final conversationsProvider = FutureProvider<List<dynamic>>((ref) async {
  final res = await ref.watch(dioProvider).get('/conversations');
  return List<dynamic>.from(res.data);
});

final messagesProvider = FutureProvider.family<List<dynamic>, String>((ref, convId) async {
  final res = await ref.watch(dioProvider).get('/conversations/$convId/messages');
  return List<dynamic>.from(res.data);
});

class ChatListScreen extends ConsumerWidget {
  const ChatListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(conversationsProvider);
    final myId = mapVal(ref.watch(authProvider).user, 'id')?.toString();

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => EmptyStateCard(
        icon: Icons.chat_bubble_outline_rounded,
        title: 'Could not load messages',
        actionLabel: 'Retry',
        onAction: () => ref.invalidate(conversationsProvider),
      ),
      data: (convs) {
        if (convs.isEmpty) {
          return const EmptyStateCard(
            icon: Icons.chat_bubble_outline_rounded,
            title: 'No conversations yet',
            subtitle: 'Message a product owner from any listing to coordinate pickup.',
          );
        }

        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(conversationsProvider),
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: convs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final c = convs[i] as Map<String, dynamic>;
              final isRenter = c['renterId']?.toString() == myId;
              final other = (isRenter ? c['owner'] : c['renter']) as Map?;
              final msgs = (c['messages'] as List?) ?? [];
              final lastText = msgs.isNotEmpty ? (msgs.first as Map)['text']?.toString() ?? '' : 'Start chatting...';

              return Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: UsrexoColors.ivoryBorder),
                ),
                child: ListTile(
                  onTap: () => context.push('/chat/${c['id']}', extra: {
                    'name': mapVal(other, 'name')?.toString() ?? 'Member',
                    'product': mapVal(c['product'], 'name')?.toString() ?? '',
                  }),
                  leading: CircleAvatar(
                    backgroundColor: UsrexoColors.navy,
                    child: Text(
                      (mapVal(other, 'name')?.toString() ?? 'U').substring(0, 1).toUpperCase(),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                    ),
                  ),
                  title: Text(mapVal(other, 'name')?.toString() ?? 'Member', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(mapVal(c['product'], 'name')?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: UsrexoColors.orangeDeep, fontWeight: FontWeight.w600)),
                      Text(lastText, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class ChatRoomScreen extends ConsumerStatefulWidget {
  final String conversationId;
  final String counterpartName;
  final String productName;

  const ChatRoomScreen({
    super.key,
    required this.conversationId,
    required this.counterpartName,
    required this.productName,
  });

  @override
  ConsumerState<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends ConsumerState<ChatRoomScreen> {
  final _ctrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final List<Map<String, dynamic>> _liveMessages = [];
  bool _historyLoaded = false;
  bool _sending = false;
  bool _otherTyping = false;
  bool _socketConnected = false;
  sio.Socket? _socket;
  Timer? _typingTimer;

  @override
  void initState() {
    super.initState();
    _loadHistory();
    _connectSocket();
  }

  @override
  void dispose() {
    _typingTimer?.cancel();
    _socket?.emit('leave_conversation', {'conversationId': widget.conversationId});
    _socket?.dispose();
    _ctrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  String _socketOrigin() {
    const api = ApiConfig.baseUrl;
    final stripped = api.replaceFirst(RegExp(r'/api/v1/?$'), '');
    return '$stripped/chat';
  }

  Future<void> _loadHistory() async {
    try {
      final res = await ref.read(dioProvider).get('/conversations/${widget.conversationId}/messages');
      if (!mounted) return;
      final fetched = List<Map<String, dynamic>>.from(
        (res.data as List).map((e) => Map<String, dynamic>.from(e as Map)),
      );
      setState(() {
        _liveMessages
          ..clear()
          ..addAll(fetched);
        _historyLoaded = true;
      });
      _scrollToBottom();
    } catch (_) {
      if (mounted) setState(() => _historyLoaded = true);
    }
  }

  Future<void> _connectSocket() async {
    final token = await ref.read(tokenStorageProvider).readToken();
    if (token == null || token.isEmpty || !mounted) return;

    final socket = sio.io(
      _socketOrigin(),
      sio.OptionBuilder()
          .setTransports(['websocket'])
          .setAuth({'token': token})
          .enableReconnection()
          .build(),
    );

    socket.onConnect((_) {
      if (!mounted) return;
      setState(() => _socketConnected = true);
      socket.emit('join_conversation', {'conversationId': widget.conversationId});
    });

    socket.onDisconnect((_) {
      if (mounted) setState(() => _socketConnected = false);
    });

    socket.on('new_message', (data) {
      if (!mounted || data is! Map) return;
      final msg = Map<String, dynamic>.from(data);
      final id = msg['id']?.toString();
      if (id != null && _liveMessages.any((m) => m['id']?.toString() == id)) return;
      setState(() {
        _liveMessages.add(msg);
        _otherTyping = false;
      });
      ref.invalidate(conversationsProvider);
      _scrollToBottom();
    });

    socket.on('typing', (data) {
      if (!mounted || data is! Map) return;
      final myId = mapVal(ref.read(authProvider).user, 'id')?.toString();
      if (data['userId']?.toString() == myId) return;
      setState(() => _otherTyping = data['isTyping'] == true);
    });

    _socket = socket;
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  void _onTextChanged(String _) {
    if (_socket == null || !_socketConnected) return;
    _socket!.emit('typing', {'conversationId': widget.conversationId, 'isTyping': true});
    _typingTimer?.cancel();
    _typingTimer = Timer(const Duration(seconds: 2), () {
      _socket?.emit('typing', {'conversationId': widget.conversationId, 'isTyping': false});
    });
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    _typingTimer?.cancel();
    _socket?.emit('typing', {'conversationId': widget.conversationId, 'isTyping': false});

    final messenger = ScaffoldMessenger.of(context);
    try {
      if (_socket != null && _socketConnected) {
        _socket!.emitWithAck(
          'send_message',
          {'conversationId': widget.conversationId, 'text': text},
          ack: (resp) {
            if (!mounted) return;
            if (resp is Map && resp['ok'] == true) {
              _ctrl.clear();
              ref.invalidate(conversationsProvider);
            } else {
              messenger.showSnackBar(
                SnackBar(content: Text((resp is Map ? resp['error'] : null)?.toString() ?? 'Send failed')),
              );
            }
          },
        );
      } else {
        // Automatic REST fallback when Socket.IO is temporarily offline
        final res = await ref.read(dioProvider).post(
          '/conversations/${widget.conversationId}/messages',
          data: {'text': text},
        );
        final msg = Map<String, dynamic>.from(res.data as Map);
        if (!mounted) return;
        if (!_liveMessages.any((m) => m['id']?.toString() == msg['id']?.toString())) {
          setState(() => _liveMessages.add(msg));
        }
        _ctrl.clear();
        ref.invalidate(conversationsProvider);
        _scrollToBottom();
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final myId = mapVal(ref.watch(authProvider).user, 'id')?.toString();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.counterpartName, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            if (_otherTyping)
              const Text('typing...', style: TextStyle(fontSize: 11, color: Colors.green, fontWeight: FontWeight.w600))
            else if (widget.productName.isNotEmpty)
              Text(widget.productName, style: const TextStyle(fontSize: 11, color: UsrexoColors.orangeDeep)),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Icon(
              Icons.circle,
              size: 10,
              color: _socketConnected ? const Color(0xFF10B981) : Colors.black26,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: !_historyLoaded
                ? const Center(child: CircularProgressIndicator())
                : _liveMessages.isEmpty
                    ? const Center(child: Text('Say hello to coordinate pickup!', style: TextStyle(color: Colors.black45)))
                    : ListView.builder(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.all(16),
                        itemCount: _liveMessages.length,
                        itemBuilder: (_, i) {
                          final m = _liveMessages[i];
                          final mine = m['senderId']?.toString() == myId;
                          return Align(
                            alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.76),
                              decoration: BoxDecoration(
                                color: mine ? UsrexoColors.navy : UsrexoColors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: mine ? null : Border.all(color: UsrexoColors.ivoryBorder),
                              ),
                              child: Text(
                                m['text']?.toString() ?? '',
                                style: TextStyle(fontSize: 13, color: mine ? Colors.white : UsrexoColors.navy),
                              ),
                            ),
                          );
                        },
                      ),
          ),
          SafeArea(
            child: Container(
              color: UsrexoColors.white,
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      onChanged: _onTextChanged,
                      decoration: const InputDecoration(
                        hintText: 'Type a message...',
                        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    style: IconButton.styleFrom(backgroundColor: UsrexoColors.orange, foregroundColor: Colors.white),
                    onPressed: _sending ? null : _send,
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
