import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/data_sync.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/providers/auth_provider.dart';
import '../../owner/data/owner_repository.dart';
import '../data/bookings_repository.dart';
import '../providers/bookings_provider.dart';

String _fmtDateTime(dynamic raw) {
  final dt = raw != null ? DateTime.tryParse(raw.toString())?.toLocal() : null;
  if (dt == null) return '';
  return DateFormat('d MMM, h:mm a').format(dt);
}

String _fmtDate(dynamic raw) {
  final dt = raw != null ? DateTime.tryParse(raw.toString())?.toLocal() : null;
  if (dt == null) return '—';
  return DateFormat('EEE, d MMM yyyy').format(dt);
}

class BookingDetailScreen extends ConsumerStatefulWidget {
  final String bookingId;
  const BookingDetailScreen({super.key, required this.bookingId});

  @override
  ConsumerState<BookingDetailScreen> createState() => _BookingDetailScreenState();
}

class _BookingDetailScreenState extends ConsumerState<BookingDetailScreen> {
  static const _waitingStatuses = {
    'PENDING',
    'ACCEPTED',
    'PAYMENT_PENDING',
    'CONFIRMED',
    'ACTIVE',
    'RETURN_PENDING',
  };

  final _otpCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _picker = ImagePicker();
  AppLifecycleListener? _lifecycleListener;
  Timer? _pollTimer;
  bool _isForeground = true;
  String? _lastStatus;
  String? _conditionPhotoUrl;
  String? _conditionPhotoName;
  bool _busy = false;
  bool _uploadingPhoto = false;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        _isForeground = true;
        if (mounted) _refreshAll();
      },
      onPause: () => _isForeground = false,
      onInactive: () => _isForeground = false,
    );
    // Silent 12s foreground poll only while booking is in an active/waiting state
    _pollTimer = Timer.periodic(const Duration(seconds: 12), (_) {
      if (!mounted || !_isForeground || _busy || _uploadingPhoto) return;
      if (_lastStatus != null && _waitingStatuses.contains(_lastStatus)) {
        ref.invalidate(bookingDetailProvider(widget.bookingId));
      }
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _lifecycleListener?.dispose();
    _otpCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _refreshAll() {
    DataSync.refreshAfterBookingChange(ref, widget.bookingId);
  }

  Future<void> _pickConditionPhoto(String folder) async {
    if (_uploadingPhoto || _busy) return;
    final file = await _picker.pickImage(source: ImageSource.camera, imageQuality: 80);
    if (file == null) return;
    setState(() => _uploadingPhoto = true);
    try {
      final secureUrl = await ref.read(ownerRepositoryProvider).uploadImage(file, folder: folder);
      if (mounted) {
        setState(() {
          _conditionPhotoUrl = secureUrl;
          _conditionPhotoName = file.name;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  Future<void> _runAction(Future<void> Function() action, String successMsg) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      _refreshAll();
      _otpCtrl.clear();
      _noteCtrl.clear();
      setState(() {
        _conditionPhotoUrl = null;
        _conditionPhotoName = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(successMsg)));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmReject() async {
    if (_busy) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reject Booking Request?', style: TextStyle(fontWeight: FontWeight.w800)),
        content: const Text(
          'The renter will be notified and these dates will stay open for other bookings.',
          style: TextStyle(fontSize: 12.5, color: Colors.black54),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await _runAction(
        () => ref.read(bookingsRepositoryProvider).ownerRespond(widget.bookingId, 'reject'),
        'Booking rejected',
      );
    }
  }

  Future<void> _openChat(Map<String, dynamic> b, bool isOwner) async {
    try {
      final res = await ref.read(dioProvider).post('/conversations', data: {
        'productId': b['productId'],
        'ownerId': b['ownerId'],
        'bookingId': b['id'],
      });
      final conv = Map<String, dynamic>.from(res.data);
      if (!mounted) return;
      final counterpart = isOwner ? b['renter'] : b['owner'];
      final imgs = (mapVal(b['product'], 'images') as List?) ?? [];
      final thumb = imgs.isNotEmpty ? (imgs.first as Map)['url']?.toString() : null;
      context.push('/chat/${conv['id']}', extra: {
        'name': mapStr(counterpart, 'name', 'Member'),
        'avatarUrl': mapVal(counterpart, 'avatarUrl')?.toString(),
        'product': mapStr(b['product'], 'name'),
        'productThumb': thumb,
        'roleLabel': isOwner ? 'YOUR ITEM' : 'RENTING',
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    }
  }

  void _openCancelDialog() {
    final reasonCtrl = TextEditingController(text: 'Schedule changed');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Booking', style: TextStyle(fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Free cancellation applies up to 24 hours before rental start. Please share a brief reason.',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Cancellation reason'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Keep booking')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () {
              final reason = reasonCtrl.text.trim();
              if (reason.length < 3) return;
              Navigator.pop(ctx);
              _runAction(
                () => ref.read(bookingsRepositoryProvider).cancelBooking(widget.bookingId, reason),
                'Booking cancelled per policy',
              );
            },
            child: const Text('Confirm Cancel'),
          ),
        ],
      ),
    );
  }

  void _openReviewSheet() {
    int rating = 5;
    final commentCtrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: UsrexoColors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Rate & Review Rental', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: UsrexoColors.navy)),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  5,
                  (i) => IconButton(
                    onPressed: () => setSheetState(() => rating = i + 1),
                    icon: Icon(
                      i < rating ? Icons.star_rounded : Icons.star_outline_rounded,
                      color: UsrexoColors.orange,
                      size: 32,
                    ),
                  ),
                ),
              ),
              TextField(
                controller: commentCtrl,
                maxLines: 3,
                decoration: const InputDecoration(hintText: 'How was the item condition and handover?'),
              ),
              const SizedBox(height: 14),
              ElevatedButton(
                onPressed: () {
                  final text = commentCtrl.text.trim();
                  if (text.length < 3) return;
                  Navigator.pop(ctx);
                  _runAction(
                    () => ref.read(bookingsRepositoryProvider).submitReview(
                          bookingId: widget.bookingId,
                          rating: rating,
                          comment: text,
                        ),
                    'Thank you for your review!',
                  );
                },
                child: const Text('Submit Review'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openDisputeSheet(Map<String, dynamic> booking) {
    String reason = 'Item damaged / missing accessory';
    final descCtrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: UsrexoColors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Raise Dispute / Issue', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: UsrexoColors.navy)),
            const SizedBox(height: 6),
            const Text(
              'Escalates this booking to Usrexo Admin and places deposit & payout safely on hold.',
              style: TextStyle(fontSize: 11, color: Colors.black54),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: reason,
              items: const [
                DropdownMenuItem(value: 'Item damaged / missing accessory', child: Text('Damaged / missing accessory')),
                DropdownMenuItem(value: 'Late return', child: Text('Late return')),
                DropdownMenuItem(value: 'Item not matching description', child: Text('Not matching description')),
                DropdownMenuItem(value: 'Handover disagreement', child: Text('Handover disagreement')),
              ],
              onChanged: (v) => reason = v ?? reason,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: descCtrl,
              maxLines: 3,
              decoration: const InputDecoration(hintText: 'Explain what happened...'),
            ),
            const SizedBox(height: 14),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
              onPressed: () {
                Navigator.pop(ctx);
                _runAction(
                  () => ref.read(bookingsRepositoryProvider).raiseDispute(
                        bookingId: widget.bookingId,
                        targetLabel: 'Booking ${booking['code']} • ${mapVal(booking['product'], 'name') ?? ''}',
                        reason: reason,
                        description: descCtrl.text.trim().isEmpty ? reason : descCtrl.text.trim(),
                      ),
                  'Dispute escalated to Usrexo Admin',
                );
              },
              child: const Text('Escalate to Admin'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(bookingDetailProvider(widget.bookingId));
    final currentUserId = mapVal(ref.watch(authProvider).user, 'id')?.toString();

    return async.when(
      loading: () => const Scaffold(backgroundColor: UsrexoColors.ivory, body: UsrexoLoader(size: 64)),
      error: (_, __) => Scaffold(
        appBar: AppBar(),
        body: EmptyStateCard(
          icon: Icons.error_outline_rounded,
          title: 'Could not load booking',
          actionLabel: 'Retry',
          onAction: _refreshAll,
        ),
      ),
      data: (b) {
        final status = b['status']?.toString() ?? 'PENDING';
        _lastStatus = status;
        final isOwner = b['ownerId']?.toString() == currentUserId;
        final isRenter = b['renterId']?.toString() == currentUserId;
        final timeline = (b['timeline'] as List?) ?? [];
        final reviews = (b['reviews'] as List?) ?? [];
        final hasMyReview = reviews.any((r) => (r as Map)['reviewerId']?.toString() == currentUserId);
        final imgs = (mapVal(b['product'], 'images') as List?) ?? [];
        final thumb = imgs.isNotEmpty ? (imgs.first as Map)['url']?.toString() : null;
        final counterpart = isOwner ? b['renter'] : b['owner'];
        final counterpartName = mapStr(counterpart, 'name', 'Member');
        final counterpartAvatar = mapVal(counterpart, 'avatarUrl')?.toString();
        final counterpartRating = mapVal(counterpart, 'rating');
        final payment = b['payment'] as Map?;
        final depositStatus = payment?['depositStatus']?.toString();
        final handoverPhoto = b['handoverPhotoUrl']?.toString();
        final returnPhoto = b['returnPhotoUrl']?.toString();
        final currentUser = ref.watch(authProvider).user;
        final payoutMethod = mapVal(currentUser, 'payoutMethod')?.toString() ?? '';
        final hasPayoutAccount = (payoutMethod == 'UPI' &&
                (mapVal(currentUser, 'payoutUpiId')?.toString().trim().isNotEmpty ?? false)) ||
            (payoutMethod == 'BANK' &&
                (mapVal(currentUser, 'payoutAccountNumber')?.toString().trim().isNotEmpty ?? false));

        return Scaffold(
          backgroundColor: UsrexoColors.ivory,
          appBar: AppBar(
            backgroundColor: UsrexoColors.white,
            surfaceTintColor: Colors.transparent,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(b['code']?.toString() ?? 'Booking', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: UsrexoColors.navy)),
                Text(isOwner ? 'Owner View' : 'Renter View', style: const TextStyle(fontSize: 10.5, color: Colors.black45, fontWeight: FontWeight.w600)),
              ],
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: Center(child: StatusBadge(status: status)),
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: () => ref.refresh(bookingDetailProvider(widget.bookingId).future),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              children: [
                // 1. Product Hero & Rental Window Card
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: UsrexoColors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: UsrexoColors.ivoryBorder),
                  ),
                  child: Column(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          UsrexoImage(url: thumb, width: 76, height: 76, borderRadius: 14),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  mapStr(b['product'], 'name', 'Rental Product'),
                                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: UsrexoColors.navy, height: 1.25),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  '${mapStr(mapVal(b['product'], 'category'), 'name', 'Rental')} • ${b['pickupMethod']?.toString().replaceAll('_', ' ') ?? 'Owner Pickup'}',
                                  style: const TextStyle(fontSize: 11.5, color: Colors.black54),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 22, color: UsrexoColors.ivoryBorder),
                      Row(
                        children: [
                          Expanded(
                            child: _DateBlock(label: 'START DATE', value: _fmtDate(b['startDate'])),
                          ),
                          const Icon(Icons.arrow_forward_rounded, size: 16, color: UsrexoColors.orange),
                          Expanded(
                            child: _DateBlock(label: 'RETURN DATE', value: _fmtDate(b['endDate']), alignEnd: true),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 2. Counterpart Contact Card with 1-tap Chat
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: UsrexoColors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: UsrexoColors.ivoryBorder),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isOwner ? UsrexoColors.orangeDeep : UsrexoColors.navy,
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: (counterpartAvatar != null && counterpartAvatar.startsWith('http'))
                            ? Image.network(
                                counterpartAvatar,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Center(
                                  child: Text(
                                    counterpartName.substring(0, 1).toUpperCase(),
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                                  ),
                                ),
                              )
                            : Center(
                                child: Text(
                                  counterpartName.substring(0, 1).toUpperCase(),
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                                ),
                              ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(counterpartName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: UsrexoColors.navy)),
                            Row(
                              children: [
                                Text(isOwner ? 'Renter' : 'Product Owner', style: const TextStyle(fontSize: 11.5, color: Colors.black54)),
                                if (counterpartRating != null) ...[
                                  const Text(' • ', style: TextStyle(color: Colors.black38)),
                                  const Icon(Icons.star_rounded, size: 13, color: UsrexoColors.orange),
                                  Text(' $counterpartRating', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: UsrexoColors.navy)),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          backgroundColor: UsrexoColors.navySoft,
                          foregroundColor: UsrexoColors.navy,
                        ),
                        onPressed: () => _openChat(b, isOwner),
                        icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                        label: const Text('Chat', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 3. Contextual Action Cards
                if (status == 'PENDING' && isOwner)
                  _ActionCard(
                    title: 'Action required: Confirm request',
                    icon: Icons.inbox_rounded,
                    bg: const Color(0xFFFFFBEB),
                    border: const Color(0xFFFDE68A),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _busy ? null : _confirmReject,
                            child: const Text('Reject'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: _busy
                                ? null
                                : () => _runAction(
                                      () => ref.read(bookingsRepositoryProvider).ownerRespond(widget.bookingId, 'accept'),
                                      'Accepted! Awaiting renter payment.',
                                    ),
                            child: _busy
                                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : const Text('Accept'),
                          ),
                        ),
                      ],
                    ),
                  ),

                if (status == 'PENDING' && isRenter)
                  const _ActionCard(
                    title: 'Waiting for owner response',
                    icon: Icons.hourglass_top_rounded,
                    bg: Color(0xFFFFFBEB),
                    border: Color(0xFFFDE68A),
                    child: Text(
                      'The owner has up to 12 hours to accept or decline. As soon as they accept, the Pay Now button will appear here automatically.',
                      style: TextStyle(fontSize: 12, color: Colors.black87, height: 1.4),
                    ),
                  ),

                if ((status == 'PAYMENT_PENDING' || status == 'ACCEPTED') && isRenter)
                  _ActionCard(
                    title: 'Owner accepted — pay to confirm',
                    icon: Icons.payment_rounded,
                    bg: UsrexoColors.orangeSoft,
                    border: const Color(0xFFFCD3A1),
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: UsrexoColors.orange, padding: const EdgeInsets.symmetric(vertical: 14)),
                      onPressed: () => context.push('/bookings/${widget.bookingId}/checkout', extra: b),
                      child: Text('Proceed to Payment (${formatINR(b['totalPayable'] as num?)})'),
                    ),
                  ),

                if ((status == 'PAYMENT_PENDING' || status == 'ACCEPTED') && isOwner)
                  const _ActionCard(
                    title: 'Waiting for renter payment',
                    icon: Icons.schedule_rounded,
                    bg: UsrexoColors.navySoft,
                    border: Color(0xFFD6E2EE),
                    child: Text(
                      'You accepted this request. The renter has up to 24 hours to complete payment before dates unlock automatically.',
                      style: TextStyle(fontSize: 12, color: UsrexoColors.navy, height: 1.4),
                    ),
                  ),

                if (status == 'CONFIRMED')
                  _ActionCard(
                    title: isOwner ? 'Verify Handover OTP to start rental' : 'Share Handover OTP at pickup',
                    icon: Icons.vpn_key_rounded,
                    bg: const Color(0xFFEEF2FF),
                    border: const Color(0xFFC7D2FE),
                    child: isOwner
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextField(
                                controller: _otpCtrl,
                                keyboardType: TextInputType.number,
                                maxLength: 4,
                                decoration: const InputDecoration(
                                  labelText: 'Enter 4-digit Handover OTP',
                                  fillColor: Colors.white,
                                  counterText: '',
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextField(controller: _noteCtrl, decoration: const InputDecoration(labelText: 'Condition note (optional)', fillColor: Colors.white)),
                              const SizedBox(height: 8),
                              OutlinedButton.icon(
                                onPressed: (_uploadingPhoto || _busy) ? null : () => _pickConditionPhoto('handovers'),
                                icon: _uploadingPhoto
                                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                                    : const Icon(Icons.camera_alt_rounded, size: 16),
                                label: Text(_uploadingPhoto ? 'Uploading photo...' : (_conditionPhotoName ?? 'Attach handover condition photo')),
                              ),
                              const SizedBox(height: 10),
                              ElevatedButton(
                                onPressed: (_busy || _uploadingPhoto)
                                    ? null
                                    : () => _runAction(
                                          () => ref.read(bookingsRepositoryProvider).confirmHandover(
                                                widget.bookingId,
                                                _otpCtrl.text.trim(),
                                                photoUrl: _conditionPhotoUrl,
                                                notes: _noteCtrl.text.trim(),
                                              ),
                                          'Handover verified! Rental is Active.',
                                        ),
                                child: _busy
                                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                    : const Text('Verify Handover & Start'),
                              ),
                            ],
                          )
                        : _OtpDisplayBox(
                            otp: b['handoverOtp']?.toString() ?? '----',
                            caption: 'Share this OTP with the owner only after inspecting the item.',
                          ),
                  ),

                if (status == 'ACTIVE' && isRenter)
                  _ActionCard(
                    title: 'Rental is currently Active',
                    icon: Icons.check_circle_outline_rounded,
                    bg: const Color(0xFFECFDF5),
                    border: const Color(0xFFA7F3D0),
                    child: ElevatedButton(
                      onPressed: _busy
                          ? null
                          : () => _runAction(
                                () => ref.read(bookingsRepositoryProvider).initiateReturn(widget.bookingId),
                                'Return initiated!',
                              ),
                      child: _busy
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Text('Initiate Return'),
                    ),
                  ),

                if (status == 'ACTIVE' && isOwner)
                  const _ActionCard(
                    title: 'Rental in progress',
                    icon: Icons.check_circle_outline_rounded,
                    bg: Color(0xFFECFDF5),
                    border: Color(0xFFA7F3D0),
                    child: Text(
                      'The renter currently has this item. Once they tap Initiate Return, you can inspect condition and enter the Return OTP here.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF065F46), height: 1.4),
                    ),
                  ),

                if (status == 'RETURN_PENDING')
                  _ActionCard(
                    title: isOwner ? 'Confirm Return & inspect condition' : 'Share Return OTP on return',
                    icon: Icons.assignment_return_rounded,
                    bg: const Color(0xFFFAF5FF),
                    border: const Color(0xFFE9D5FF),
                    child: isOwner
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextField(
                                controller: _otpCtrl,
                                keyboardType: TextInputType.number,
                                maxLength: 4,
                                decoration: const InputDecoration(
                                  labelText: 'Enter 4-digit Return OTP',
                                  fillColor: Colors.white,
                                  counterText: '',
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextField(controller: _noteCtrl, decoration: const InputDecoration(labelText: 'Return condition note (optional)', fillColor: Colors.white)),
                              const SizedBox(height: 8),
                              OutlinedButton.icon(
                                onPressed: (_uploadingPhoto || _busy) ? null : () => _pickConditionPhoto('returns'),
                                icon: _uploadingPhoto
                                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                                    : const Icon(Icons.camera_alt_rounded, size: 16),
                                label: Text(_uploadingPhoto ? 'Uploading photo...' : (_conditionPhotoName ?? 'Attach return condition photo')),
                              ),
                              const SizedBox(height: 10),
                              ElevatedButton(
                                onPressed: (_busy || _uploadingPhoto)
                                    ? null
                                    : () => _runAction(
                                          () => ref.read(bookingsRepositoryProvider).confirmReturn(
                                                widget.bookingId,
                                                _otpCtrl.text.trim(),
                                                photoUrl: _conditionPhotoUrl,
                                                notes: _noteCtrl.text.trim(),
                                              ),
                                          'Return verified! Deposit refund queued for Admin review.',
                                        ),
                                child: _busy
                                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                    : const Text('Confirm Return & Complete'),
                              ),
                            ],
                          )
                        : _OtpDisplayBox(
                            otp: b['returnOtp']?.toString() ?? '----',
                            caption: 'Share this OTP when returning the item. Your deposit refund will be initiated after review.',
                          ),
                  ),

                if (isOwner &&
                    !hasPayoutAccount &&
                    ['CONFIRMED', 'ACTIVE', 'RETURN_PENDING', 'COMPLETED'].contains(status)) ...[
                  Material(
                    color: UsrexoColors.orangeSoft,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => context.push('/owner/earnings'),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: UsrexoColors.orange.withValues(alpha: 0.45)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.account_balance_wallet_outlined, size: 19, color: UsrexoColors.orangeDeep),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Add your UPI or Bank Account to receive your ${formatINR(b['ownerEarnings'] as num?)} payout.',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: UsrexoColors.navy),
                              ),
                            ),
                            const Text('Add', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: UsrexoColors.orangeDeep)),
                            const Icon(Icons.chevron_right_rounded, size: 18, color: UsrexoColors.orangeDeep),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                if (status == 'COMPLETED' && isOwner) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                    decoration: BoxDecoration(
                      color: UsrexoColors.navySoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: InkWell(
                      onTap: () => context.push('/owner/earnings'),
                      child: const Row(
                        children: [
                          Icon(Icons.info_outline_rounded, size: 16, color: UsrexoColors.navy),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Payout enters a 24h cooling window before settlement. View Earnings & Payouts →',
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: UsrexoColors.navy),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                if (status == 'COMPLETED' && isRenter && depositStatus == 'HELD') ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFA7F3D0)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.verified_user_rounded, size: 16, color: Color(0xFF059669)),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Your security deposit refund is queued for review and will be sent back to your original payment method.',
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF065F46)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                if (status == 'COMPLETED' && isRenter && !hasMyReview) ...[
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: UsrexoColors.orange, padding: const EdgeInsets.symmetric(vertical: 14)),
                    onPressed: _busy ? null : _openReviewSheet,
                    icon: const Icon(Icons.star_rounded),
                    label: const Text('Rate & Review this Rental'),
                  ),
                  const SizedBox(height: 12),
                ],

                // 4. Itemized Price Breakdown Card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: UsrexoColors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: UsrexoColors.ivoryBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Payment Summary', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: UsrexoColors.navy)),
                          if (depositStatus != null) StatusBadge(status: depositStatus),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _PriceRow(label: 'Rental Subtotal', value: formatINR(b['rentalSubtotal'] as num?)),
                      if (isOwner) ...[
                        const SizedBox(height: 6),
                        _PriceRow(label: 'Platform Commission', value: '− ${formatINR(b['platformCommission'] as num?)}'),
                        const Divider(height: 20, color: UsrexoColors.ivoryBorder),
                        _PriceRow(
                          label: 'Your Net Earnings',
                          value: formatINR(b['ownerEarnings'] as num?),
                          bold: true,
                          accent: UsrexoColors.orangeDeep,
                        ),
                        const SizedBox(height: 8),
                        _PriceRow(
                          label: 'Security Deposit (held & refunded to renter)',
                          value: formatINR(b['securityDeposit'] as num?),
                        ),
                      ] else ...[
                        const SizedBox(height: 6),
                        _PriceRow(label: 'Refundable Security Deposit', value: formatINR(b['securityDeposit'] as num?)),
                        const Divider(height: 20, color: UsrexoColors.ivoryBorder),
                        _PriceRow(
                          label: 'Total Payable',
                          value: formatINR(b['totalPayable'] as num?),
                          bold: true,
                          accent: UsrexoColors.navy,
                        ),
                      ],
                      if (payment?['gatewayRef'] != null) ...[
                        const SizedBox(height: 8),
                        Text('Payment Ref: ${payment!['gatewayRef']}', style: const TextStyle(fontSize: 10.5, color: Colors.black45)),
                      ],
                    ],
                  ),
                ),

                // 5. Condition Photos Card (when captured)
                if ((handoverPhoto != null && handoverPhoto.isNotEmpty) || (returnPhoto != null && returnPhoto.isNotEmpty)) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: UsrexoColors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: UsrexoColors.ivoryBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Condition Photos', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: UsrexoColors.navy)),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            if (handoverPhoto != null && handoverPhoto.isNotEmpty)
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    UsrexoImage(url: handoverPhoto, height: 110, width: double.infinity, borderRadius: 12),
                                    const SizedBox(height: 4),
                                    const Text('Handover', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.black54)),
                                  ],
                                ),
                              ),
                            if (handoverPhoto != null && returnPhoto != null) const SizedBox(width: 10),
                            if (returnPhoto != null && returnPhoto.isNotEmpty)
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    UsrexoImage(url: returnPhoto, height: 110, width: double.infinity, borderRadius: 12),
                                    const SizedBox(height: 4),
                                    const Text('Return', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.black54)),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),

                // 6. Vertical Connected Timeline with Timestamps
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: UsrexoColors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: UsrexoColors.ivoryBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Booking Timeline', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: UsrexoColors.navy)),
                      const SizedBox(height: 14),
                      ...timeline.asMap().entries.map((entry) {
                        final idx = entry.key;
                        final isLast = idx == timeline.length - 1;
                        final e = entry.value as Map<String, dynamic>;
                        final ts = _fmtDateTime(e['createdAt']);
                        return IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Column(
                                children: [
                                  Container(
                                    margin: const EdgeInsets.only(top: 3),
                                    width: 11,
                                    height: 11,
                                    decoration: BoxDecoration(
                                      color: isLast ? UsrexoColors.orange : UsrexoColors.navy,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  if (!isLast)
                                    Expanded(
                                      child: Container(
                                        width: 2,
                                        margin: const EdgeInsets.symmetric(vertical: 4),
                                        color: UsrexoColors.ivoryBorder,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Padding(
                                  padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            (e['status']?.toString() ?? '').replaceAll('_', ' '),
                                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: UsrexoColors.navy),
                                          ),
                                          if (ts.isNotEmpty)
                                            Text(ts, style: const TextStyle(fontSize: 10.5, color: Colors.black45, fontWeight: FontWeight.w500)),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(e['note']?.toString() ?? '', style: const TextStyle(fontSize: 11.5, color: Colors.black54)),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),

                if (['CONFIRMED', 'ACTIVE', 'RETURN_PENDING'].contains(status)) ...[
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.redAccent),
                    onPressed: () => _openDisputeSheet(b),
                    icon: const Icon(Icons.flag_outlined, size: 16),
                    label: const Text('Report Issue / Raise Dispute'),
                  ),
                ],

                if (['PENDING', 'ACCEPTED', 'PAYMENT_PENDING', 'CONFIRMED'].contains(status)) ...[
                  const SizedBox(height: 6),
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
                    onPressed: _openCancelDialog,
                    child: const Text('Cancel Booking (per policy)'),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DateBlock extends StatelessWidget {
  final String label;
  final String value;
  final bool alignEnd;
  const _DateBlock({required this.label, required this.value, this.alignEnd = false});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.black45, letterSpacing: 0.6)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: UsrexoColors.navy)),
      ],
    );
  }
}

class _PriceRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  final Color? accent;
  const _PriceRow({required this.label, required this.value, this.bold = false, this.accent});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(fontSize: bold ? 13.5 : 12.5, fontWeight: bold ? FontWeight.w800 : FontWeight.w500, color: bold ? UsrexoColors.navy : Colors.black54),
          ),
        ),
        const SizedBox(width: 8),
        Text(value, style: TextStyle(fontSize: bold ? 15 : 12.5, fontWeight: bold ? FontWeight.w800 : FontWeight.w700, color: accent ?? UsrexoColors.navy)),
      ],
    );
  }
}

class _OtpDisplayBox extends StatelessWidget {
  final String otp;
  final String caption;
  const _OtpDisplayBox({required this.otp, required this.caption});

  @override
  Widget build(BuildContext context) {
    final digits = otp.padRight(4, '-').substring(0, 4).split('');
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: digits
              .map((d) => Container(
                    width: 44,
                    height: 48,
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: UsrexoColors.navy.withValues(alpha: 0.18), width: 1.4),
                    ),
                    child: Text(d, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: UsrexoColors.navy)),
                  ))
              .toList(),
        ),
        const SizedBox(height: 10),
        Text(caption, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, color: Colors.black54)),
      ],
    );
  }
}

class _ActionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color bg;
  final Color border;
  final Widget child;
  const _ActionCard({
    required this.title,
    required this.icon,
    required this.bg,
    required this.border,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: UsrexoColors.navy),
              const SizedBox(width: 8),
              Expanded(
                child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: UsrexoColors.navy)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}
