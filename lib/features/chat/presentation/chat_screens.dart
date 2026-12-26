import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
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

DateTime? _parseLocal(dynamic raw) {
  if (raw == null) return null;
  return DateTime.tryParse(raw.toString())?.toLocal();
}

bool _isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String _formatListTime(dynamic raw) {
  final dt = _parseLocal(raw);
  if (dt == null) return '';
  final now = DateTime.now();
  if (_isSameDay(dt, now)) return DateFormat('h:mm a').format(dt);
  if (_isSameDay(dt, now.subtract(const Duration(days: 1)))) return 'Yesterday';
  if (dt.year == now.year) return DateFormat('d MMM').format(dt);
  return DateFormat('d/M/yy').format(dt);
}

String _formatDateDivider(DateTime dt) {
  final now = DateTime.now();
  if (_isSameDay(dt, now)) return 'Today';
  if (_isSameDay(dt, now.subtract(const Duration(days: 1)))) return 'Yesterday';
  if (dt.year == now.year) return DateFormat('EEE, d MMM').format(dt);
  return DateFormat('d MMM yyyy').format(dt);
}

String _formatBubbleTime(dynamic raw) {
  final dt = _parseLocal(raw);
  if (dt == null) return '';
  return DateFormat('h:mm a').format(dt);
}

class _UserAvatar extends StatelessWidget {
  final String name;
  final String? avatarUrl;
  final String? productThumb;
  final double size;
  final bool highlightOwner;

  const _UserAvatar({
    required this.name,
    this.avatarUrl,
    this.productThumb,
    this.size = 48,
    this.highlightOwner = false,
  });

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isNotEmpty ? name.trim().substring(0, 1).toUpperCase() : 'U';
    final hasAvatar = avatarUrl != null && avatarUrl!.startsWith('http');

    final avatar = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: highlightOwner ? UsrexoColors.orangeDeep : UsrexoColors.navy,
      ),
      clipBehavior: Clip.antiAlias,
      child: hasAvatar
          ? Image.network(
              avatarUrl!,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Center(
                child: Text(initial, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.38)),
              ),
            )
          : Center(
              child: Text(initial, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.38)),
            ),
    );

    if (productThumb == null || productThumb!.isEmpty) return avatar;

    return SizedBox(
      width: size + 6,
      height: size + 4,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          avatar,
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.white, width: 1.5),
                color: UsrexoColors.ivory,
              ),
              clipBehavior: Clip.antiAlias,
              child: UsrexoImage(url: productThumb, width: 22, height: 22, borderRadius: 4, fallbackIcon: Icons.inventory_2_rounded),
            ),
          ),
        ],
      ),
    );
  }
}

class ChatListScreen extends ConsumerStatefulWidget {
  const ChatListScreen({super.key});

  @override
  ConsumerState<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends ConsumerState<ChatListScreen> {
  final _searchCtrl = TextEditingController();
  String _filter = 'all'; // all | owner | renter
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(conversationsProvider);
    final myId = mapVal(ref.watch(authProvider).user, 'id')?.toString();

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator(color: UsrexoColors.navy)),
      error: (_, __) => EmptyStateCard(
        icon: Icons.chat_bubble_outline_rounded,
        title: 'Could not load messages',
        actionLabel: 'Retry',
        onAction: () => ref.invalidate(conversationsProvider),
      ),
      data: (convs) {
        final ownerCount = convs.where((c) => (c as Map)['renterId']?.toString() != myId).length;
        final renterCount = convs.where((c) => (c as Map)['renterId']?.toString() == myId).length;

        final filtered = convs.where((raw) {
          final c = raw as Map<String, dynamic>;
          final isRenter = c['renterId']?.toString() == myId;
          if (_filter == 'owner' && isRenter) return false;
          if (_filter == 'renter' && !isRenter) return false;
          if (_query.isNotEmpty) {
            final other = (isRenter ? c['owner'] : c['renter']) as Map?;
            final hay = '${mapVal(other, 'name') ?? ''} ${mapVal(c['product'], 'name') ?? ''}'.toLowerCase();
            if (!hay.contains(_query.toLowerCase())) return false;
          }
          return true;
        }).toList();

        return Column(
          children: [
            // Search & filter header
            Container(
              color: UsrexoColors.ivory,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Messages',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: UsrexoColors.navy),
                      ),
                      Text(
                        '${convs.length} ${convs.length == 1 ? 'chat' : 'chats'}',
                        style: const TextStyle(fontSize: 12, color: Colors.black45, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _query = v.trim()),
                    decoration: InputDecoration(
                      hintText: 'Search by person or item...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20, color: Colors.black45),
                      suffixIcon: _query.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _query = '');
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: UsrexoColors.white,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: UsrexoColors.ivoryBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: UsrexoColors.ivoryBorder),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _FilterPill(
                          label: 'All (${convs.length})',
                          selected: _filter == 'all',
                          onTap: () => setState(() => _filter = 'all'),
                        ),
                        const SizedBox(width: 8),
                        _FilterPill(
                          label: 'Your Items ($ownerCount)',
                          selected: _filter == 'owner',
                          onTap: () => setState(() => _filter = 'owner'),
                        ),
                        const SizedBox(width: 8),
                        _FilterPill(
                          label: 'Renting ($renterCount)',
                          selected: _filter == 'renter',
                          onTap: () => setState(() => _filter = 'renter'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            Expanded(
              child: filtered.isEmpty
                  ? RefreshIndicator(
                      onRefresh: () => ref.refresh(conversationsProvider.future),
                      child: ListView(
                        children: [
                          const SizedBox(height: 48),
                          EmptyStateCard(
                            icon: Icons.chat_bubble_outline_rounded,
                            title: convs.isEmpty ? 'No conversations yet' : 'No matching chats',
                            subtitle: convs.isEmpty
                                ? 'Message a product owner or wait for renter enquiries to coordinate pickup.'
                                : 'Try clearing your search or switching filters.',
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: () => ref.refresh(conversationsProvider.future),
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final c = filtered[i] as Map<String, dynamic>;
                          final isRenter = c['renterId']?.toString() == myId;
                          final other = (isRenter ? c['owner'] : c['renter']) as Map?;
                          final otherName = mapVal(other, 'name')?.toString() ?? 'Member';
                          final avatarUrl = mapVal(other, 'avatarUrl')?.toString();
                          final prodImgs = (mapVal(c['product'], 'images') as List?) ?? [];
                          final prodThumb = prodImgs.isNotEmpty ? (prodImgs.first as Map)['url']?.toString() : null;
                          final productName = mapVal(c['product'], 'name')?.toString() ?? '';
                          final msgs = (c['messages'] as List?) ?? [];
                          final lastMsg = msgs.isNotEmpty ? msgs.first as Map : null;
                          final lastText = lastMsg?['text']?.toString() ?? 'Start chatting...';
                          final sentByMe = lastMsg?['senderId']?.toString() == myId;
                          final timeLabel = _formatListTime(lastMsg?['createdAt'] ?? c['lastMessageAt']);
                          final rawUnread = c['unreadCount'];
                          final unreadCount = rawUnread is num
                              ? rawUnread.toInt()
                              : (lastMsg != null && !sentByMe && lastMsg['read'] != true ? 1 : 0);

                          return Material(
                            color: UsrexoColors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                              side: const BorderSide(color: UsrexoColors.ivoryBorder),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onTap: () async {
                                await context.push('/chat/${c['id']}', extra: {
                                  'name': otherName,
                                  'product': productName,
                                  'avatarUrl': avatarUrl,
                                  'productThumb': prodThumb,
                                  'roleLabel': isRenter ? 'RENTING' : 'YOUR ITEM',
                                });
                                if (mounted) ref.invalidate(conversationsProvider);
                              },
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  children: [
                                    _UserAvatar(
                                      name: otherName,
                                      avatarUrl: avatarUrl,
                                      productThumb: prodThumb,
                                      size: 48,
                                      highlightOwner: !isRenter,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  otherName,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: UsrexoColors.navy),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                timeLabel,
                                                style: const TextStyle(fontSize: 11, color: Colors.black45, fontWeight: FontWeight.w600),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  productName,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(fontSize: 11, color: UsrexoColors.orangeDeep, fontWeight: FontWeight.w700),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: isRenter ? UsrexoColors.navySoft : UsrexoColors.orangeSoft,
                                                  borderRadius: BorderRadius.circular(999),
                                                ),
                                                child: Text(
                                                  isRenter ? 'RENTING' : 'YOUR ITEM',
                                                  style: TextStyle(
                                                    fontSize: 8.5,
                                                    fontWeight: FontWeight.w800,
                                                    color: isRenter ? UsrexoColors.navy : UsrexoColors.orangeDeep,
                                                    letterSpacing: 0.3,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Row(
                                            children: [
                                              if (sentByMe && lastMsg != null) ...[
                                                const Icon(Icons.done_rounded, size: 14, color: Colors.black38),
                                                const SizedBox(width: 4),
                                              ],
                                              Expanded(
                                                child: Text(
                                                  sentByMe && lastMsg != null ? 'You: $lastText' : lastText,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: unreadCount > 0 ? UsrexoColors.navy : Colors.black54,
                                                    fontWeight: unreadCount > 0 ? FontWeight.w700 : FontWeight.w400,
                                                  ),
                                                ),
                                              ),
                                              if (unreadCount > 0) ...[
                                                const SizedBox(width: 8),
                                                Container(
                                                  constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                  alignment: Alignment.center,
                                                  decoration: BoxDecoration(
                                                    color: UsrexoColors.orange,
                                                    borderRadius: BorderRadius.circular(999),
                                                  ),
                                                  child: Text(
                                                    unreadCount > 99 ? '99+' : '$unreadCount',
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.w800,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterPill({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? UsrexoColors.navy : UsrexoColors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? UsrexoColors.navy : UsrexoColors.ivoryBorder),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : UsrexoColors.navy,
          ),
        ),
      ),
    );
  }
}

class ChatRoomScreen extends ConsumerStatefulWidget {
  final String conversationId;
  final String counterpartName;
  final String productName;
  final String? avatarUrl;
  final String? productThumb;
  final String? roleLabel;

  const ChatRoomScreen({
    super.key,
    required this.conversationId,
    required this.counterpartName,
    required this.productName,
    this.avatarUrl,
    this.productThumb,
    this.roleLabel,
  });

  @override
  ConsumerState<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends ConsumerState<ChatRoomScreen> {
  final _ctrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final List<Map<String, dynamic>> _liveMessages = [];
  bool _historyLoaded = false;
  String? _historyError;
  bool _sending = false;
  bool _otherTyping = false;
  bool _socketConnected = false;
  sio.Socket? _socket;
  Timer? _typingTimer;

  static const _renterQuickReplies = [
    'Is it still available?',
    'Pickup time works?',
    'On my way!',
    'Sharing OTP shortly',
  ];

  static const _ownerQuickReplies = [
    "Yes, it's available!",
    'Pickup time works!',
    'Sharing location shortly',
    'Item is ready',
  ];

  List<String> get _quickReplies =>
      widget.roleLabel == 'YOUR ITEM' ? _ownerQuickReplies : _renterQuickReplies;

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
    setState(() {
      _historyLoaded = false;
      _historyError = null;
    });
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
        _historyError = null;
      });
      _scrollToBottom(instant: true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _historyLoaded = true;
          _historyError = extractApiError(e);
        });
      }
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
      if (_otherTyping) _scrollToBottom();
    });

    _socket = socket;
  }

  void _scrollToBottom({bool instant = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollCtrl.hasClients) return;
      if (instant) {
        _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
      } else {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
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

  Future<void> _send([String? presetText]) async {
    final text = (presetText ?? _ctrl.text).trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    _typingTimer?.cancel();
    _socket?.emit('typing', {'conversationId': widget.conversationId, 'isTyping': false});

    final messenger = ScaffoldMessenger.of(context);
    try {
      if (_socket != null && _socketConnected) {
        final completer = Completer<dynamic>();
        _socket!.emitWithAck(
          'send_message',
          {'conversationId': widget.conversationId, 'text': text},
          ack: (resp) {
            if (!completer.isCompleted) completer.complete(resp);
          },
        );
        final resp = await completer.future.timeout(
          const Duration(seconds: 10),
          onTimeout: () => {'ok': false, 'error': 'Message timed out. Please try again.'},
        );
        if (!mounted) return;
        if (resp is Map && resp['ok'] == true) {
          final ackMsg = resp['message'];
          if (ackMsg is Map) {
            final msg = Map<String, dynamic>.from(ackMsg);
            final id = msg['id']?.toString();
            if (id == null || !_liveMessages.any((m) => m['id']?.toString() == id)) {
              setState(() => _liveMessages.add(msg));
            }
          }
          if (presetText == null) _ctrl.clear();
          ref.invalidate(conversationsProvider);
          _scrollToBottom();
        } else {
          messenger.showSnackBar(
            SnackBar(content: Text((resp is Map ? resp['error'] : null)?.toString() ?? 'Send failed')),
          );
        }
      } else {
        final res = await ref.read(dioProvider).post(
          '/conversations/${widget.conversationId}/messages',
          data: {'text': text},
        );
        final msg = Map<String, dynamic>.from(res.data as Map);
        if (!mounted) return;
        if (!_liveMessages.any((m) => m['id']?.toString() == msg['id']?.toString())) {
          setState(() => _liveMessages.add(msg));
        }
        if (presetText == null) _ctrl.clear();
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
      backgroundColor: const Color(0xFFF5F1EA),
      appBar: AppBar(
        titleSpacing: 0,
        backgroundColor: UsrexoColors.white,
        surfaceTintColor: Colors.transparent,
        title: Row(
          children: [
            _UserAvatar(
              name: widget.counterpartName,
              avatarUrl: widget.avatarUrl,
              size: 38,
              highlightOwner: widget.roleLabel == 'YOUR ITEM',
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.counterpartName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: UsrexoColors.navy),
                  ),
                  const SizedBox(height: 1),
                  if (_otherTyping)
                    const Text(
                      'typing...',
                      style: TextStyle(fontSize: 11, color: Color(0xFF059669), fontWeight: FontWeight.w700),
                    )
                  else
                    Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _socketConnected ? const Color(0xFF10B981) : Colors.black26,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          _socketConnected ? 'Live' : 'Connecting...',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: _socketConnected ? const Color(0xFF059669) : Colors.black45,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (widget.roleLabel != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: widget.roleLabel == 'YOUR ITEM' ? UsrexoColors.orangeSoft : UsrexoColors.navySoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  widget.roleLabel!,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: widget.roleLabel == 'YOUR ITEM' ? UsrexoColors.orangeDeep : UsrexoColors.navy,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          // Product context banner + safety reassurance
          if (widget.productName.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: const BoxDecoration(
                color: UsrexoColors.white,
                border: Border(bottom: BorderSide(color: UsrexoColors.ivoryBorder)),
              ),
              child: Row(
                children: [
                  UsrexoImage(
                    url: widget.productThumb,
                    width: 34,
                    height: 34,
                    borderRadius: 8,
                    fallbackIcon: Icons.inventory_2_rounded,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.productName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: UsrexoColors.navy),
                        ),
                        const Text(
                          'Always verify handover & return with 4-digit OTP.',
                          style: TextStyle(fontSize: 10.5, color: Colors.black45),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.verified_user_outlined, size: 16, color: UsrexoColors.orangeDeep),
                ],
              ),
            ),

          // Message stream with date dividers & timestamps
          Expanded(
            child: !_historyLoaded
                ? const Center(child: CircularProgressIndicator(color: UsrexoColors.navy))
                : _historyError != null
                    ? EmptyStateCard(
                        icon: Icons.cloud_off_rounded,
                        title: 'Could not load messages',
                        subtitle: _historyError!,
                        actionLabel: 'Retry',
                        onAction: _loadHistory,
                      )
                    : _liveMessages.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: const BoxDecoration(color: UsrexoColors.white, shape: BoxShape.circle),
                                child: const Icon(Icons.waving_hand_rounded, color: UsrexoColors.orange, size: 28),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Start chatting with ${widget.counterpartName}',
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: UsrexoColors.navy),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Ask about availability, accessories, or pickup timings.',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 12, color: Colors.black54),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                        itemCount: _liveMessages.length + (_otherTyping ? 1 : 0),
                        itemBuilder: (_, i) {
                          if (_otherTyping && i == _liveMessages.length) {
                            return Align(
                              alignment: Alignment.centerLeft,
                              child: Container(
                                margin: const EdgeInsets.only(top: 4),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                  color: UsrexoColors.white,
                                  borderRadius: const BorderRadius.only(
                                    topLeft: Radius.circular(16),
                                    topRight: Radius.circular(16),
                                    bottomRight: Radius.circular(16),
                                    bottomLeft: Radius.circular(4),
                                  ),
                                  border: Border.all(color: UsrexoColors.ivoryBorder),
                                ),
                                child: Text(
                                  '${widget.counterpartName.split(' ').first} is typing...',
                                  style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: Colors.black45),
                                ),
                              ),
                            );
                          }

                          final m = _liveMessages[i];
                          final mine = m['senderId']?.toString() == myId;
                          final dt = _parseLocal(m['createdAt']);
                          final prevDt = i > 0 ? _parseLocal(_liveMessages[i - 1]['createdAt']) : null;
                          final showDateHeader = dt != null && (prevDt == null || !_isSameDay(dt, prevDt));
                          final timeText = _formatBubbleTime(m['createdAt']);

                          return Column(
                            children: [
                              if (showDateHeader)
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: UsrexoColors.white,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(color: UsrexoColors.ivoryBorder),
                                    ),
                                    child: Text(
                                      _formatDateDivider(dt),
                                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.black54),
                                    ),
                                  ),
                                ),
                              Align(
                                alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 7),
                                  padding: const EdgeInsets.fromLTRB(13, 9, 13, 7),
                                  constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.76),
                                  decoration: BoxDecoration(
                                    color: mine ? UsrexoColors.navy : UsrexoColors.white,
                                    borderRadius: BorderRadius.only(
                                      topLeft: const Radius.circular(16),
                                      topRight: const Radius.circular(16),
                                      bottomLeft: Radius.circular(mine ? 16 : 4),
                                      bottomRight: Radius.circular(mine ? 4 : 16),
                                    ),
                                    border: mine ? null : Border.all(color: UsrexoColors.ivoryBorder),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.03),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        m['text']?.toString() ?? '',
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          height: 1.38,
                                          color: mine ? Colors.white : UsrexoColors.navy,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (timeText.isNotEmpty)
                                            Text(
                                              timeText,
                                              style: TextStyle(
                                                fontSize: 9.5,
                                                color: mine ? Colors.white60 : Colors.black38,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          if (mine) ...[
                                            const SizedBox(width: 4),
                                            const Icon(Icons.done_rounded, size: 13, color: Colors.white60),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
          ),

          // Role-aware quick reply suggestion chips
          Container(
            color: const Color(0xFFF5F1EA),
            padding: const EdgeInsets.only(bottom: 6),
            height: 46,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              scrollDirection: Axis.horizontal,
              itemCount: _quickReplies.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) => ActionChip(
                backgroundColor: UsrexoColors.white,
                side: const BorderSide(color: UsrexoColors.ivoryBorder),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                label: Text(_quickReplies[i], style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: UsrexoColors.navy)),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                onPressed: _sending ? null : () => _send(_quickReplies[i]),
              ),
            ),
          ),

          // Rounded message composer bar
          Container(
            decoration: const BoxDecoration(
              color: UsrexoColors.white,
              border: Border(top: BorderSide(color: UsrexoColors.ivoryBorder)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _ctrl,
                        minLines: 1,
                        maxLines: 4,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: _onTextChanged,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          hintText: 'Write a message...',
                          hintStyle: const TextStyle(fontSize: 13.5, color: Colors.black38),
                          filled: true,
                          fillColor: UsrexoColors.ivory,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: const BorderSide(color: UsrexoColors.ivoryBorder),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: const BorderSide(color: UsrexoColors.ivoryBorder),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: const BorderSide(color: UsrexoColors.navy, width: 1.2),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 44,
                      height: 44,
                      child: IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: UsrexoColors.orange,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: _sending ? null : () => _send(),
                        icon: _sending
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.send_rounded, size: 20),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
