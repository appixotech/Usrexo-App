import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/providers/auth_provider.dart';
import '../../owner/data/owner_repository.dart';
import '../../owner/providers/owner_provider.dart';
import '../data/bookings_repository.dart';
import '../providers/bookings_provider.dart';

class BookingDetailScreen extends ConsumerStatefulWidget {
  final String bookingId;
  const BookingDetailScreen({super.key, required this.bookingId});

  @override
  ConsumerState<BookingDetailScreen> createState() =>
      _BookingDetailScreenState();
}

class _BookingDetailScreenState extends ConsumerState<BookingDetailScreen> {
  final _otpCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _picker = ImagePicker();
  String? _conditionPhotoUrl;
  String? _conditionPhotoName;

  @override
  void dispose() {
    _otpCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _refreshAll() {
    ref.invalidate(bookingDetailProvider(widget.bookingId));
    ref.invalidate(renterBookingsProvider);
    ref.invalidate(ownerBookingsProvider);
  }

  Future<void> _pickConditionPhoto(String folder) async {
    final file =
        await _picker.pickImage(source: ImageSource.camera, imageQuality: 80);
    if (file == null) return;
    try {
      final secureUrl = await ref
          .read(ownerRepositoryProvider)
          .uploadImage(file, folder: folder);
      if (mounted) {
        setState(() {
          _conditionPhotoUrl = secureUrl;
          _conditionPhotoName = file.name;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    }
  }

  Future<void> _runAction(
      Future<void> Function() action, String successMsg) async {
    try {
      await action();
      _refreshAll();
      _otpCtrl.clear();
      _noteCtrl.clear();
      setState(() {
        _conditionPhotoUrl = null;
        _conditionPhotoName = null;
      });
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(successMsg)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    }
  }

  void _openCancelDialog() {
    final reasonCtrl = TextEditingController(text: 'Schedule changed');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel booking?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Free cancellation applies up to 24 hrs before start. Refundable deposits are always returned in full.',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              maxLines: 2,
              decoration:
                  const InputDecoration(labelText: 'Cancellation reason'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Keep booking')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () {
              final reason = reasonCtrl.text.trim();
              if (reason.length < 3) return;
              Navigator.pop(ctx);
              _runAction(
                () => ref
                    .read(bookingsRepositoryProvider)
                    .cancelBooking(widget.bookingId, reason),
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
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
              20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Rate & Review Rental',
                  style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: UsrexoColors.navy)),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  5,
                  (i) => IconButton(
                    onPressed: () => setModalState(() => rating = i + 1),
                    icon: Icon(
                      Icons.star_rounded,
                      size: 34,
                      color: (i + 1) <= rating
                          ? UsrexoColors.orange
                          : Colors.black12,
                    ),
                  ),
                ),
              ),
              TextField(
                controller: commentCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                    hintText: 'How was the item condition and handover?'),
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
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
            20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Raise Dispute / Issue',
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: UsrexoColors.navy)),
            const SizedBox(height: 6),
            const Text(
              'Escalates this booking to Usrexo Admin and places deposit & payout safely on hold.',
              style: TextStyle(fontSize: 11, color: Colors.black54),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: reason,
              items: const [
                DropdownMenuItem(
                    value: 'Item damaged / missing accessory',
                    child: Text('Damaged / missing accessory')),
                DropdownMenuItem(
                    value: 'Late return', child: Text('Late return')),
                DropdownMenuItem(
                    value: 'Item not matching description',
                    child: Text('Not matching description')),
                DropdownMenuItem(
                    value: 'Handover disagreement',
                    child: Text('Handover disagreement')),
              ],
              onChanged: (v) => reason = v ?? reason,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: descCtrl,
              maxLines: 3,
              decoration:
                  const InputDecoration(hintText: 'Explain what happened...'),
            ),
            const SizedBox(height: 14),
            ElevatedButton(
              style:
                  ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
              onPressed: () {
                Navigator.pop(ctx);
                _runAction(
                  () => ref.read(bookingsRepositoryProvider).raiseDispute(
                        bookingId: widget.bookingId,
                        targetLabel:
                            'Booking ${booking['code']} • ${mapVal(booking['product'], 'name') ?? ''}',
                        reason: reason,
                        description: descCtrl.text.trim().isEmpty
                            ? reason
                            : descCtrl.text.trim(),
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
    final currentUserId =
        mapVal(ref.watch(authProvider).user, 'id')?.toString();

    return async.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (_, __) => Scaffold(
        appBar: AppBar(),
        body: EmptyStateCard(
            icon: Icons.error_outline,
            title: 'Could not load booking',
            actionLabel: 'Retry',
            onAction: _refreshAll),
      ),
      data: (b) {
        final status = b['status']?.toString() ?? 'PENDING';
        final isOwner = b['ownerId']?.toString() == currentUserId;
        final isRenter = b['renterId']?.toString() == currentUserId;
        final timeline = (b['timeline'] as List?) ?? [];
        final reviews = (b['reviews'] as List?) ?? [];
        final hasMyReview = reviews
            .any((r) => (r as Map)['reviewerId']?.toString() == currentUserId);

        return Scaffold(
          appBar: AppBar(
            title: Text(b['code']?.toString() ?? 'Booking'),
            actions: [
              IconButton(
                tooltip: 'Chat',
                icon: const Icon(Icons.chat_bubble_outline_rounded),
                onPressed: () async {
                  try {
                    final res = await ref
                        .read(dioProvider)
                        .post('/conversations', data: {
                      'productId': b['productId'],
                      'ownerId': b['ownerId'],
                      'bookingId': b['id'],
                    });
                    final conv = Map<String, dynamic>.from(res.data);
                    if (!context.mounted) return;
                    final counterpart = isOwner ? b['renter'] : b['owner'];
                    context.push('/chat/${conv['id']}', extra: {
                      'name': mapStr(counterpart, 'name', 'Member'),
                      'product': mapStr(b['product'], 'name'),
                    });
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(extractApiError(e))));
                    }
                  }
                },
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Center(child: StatusBadge(status: status)),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                    color: UsrexoColors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: UsrexoColors.ivoryBorder)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(mapVal(b['product'], 'name')?.toString() ?? '',
                        style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: UsrexoColors.navy)),
                    const SizedBox(height: 6),
                    Text(
                        'Renter: ${mapVal(b['renter'], 'name')}  •  Owner: ${mapVal(b['owner'], 'name')}',
                        style: const TextStyle(
                            fontSize: 12, color: Colors.black54)),
                    const Divider(height: 20, color: UsrexoColors.ivoryBorder),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                            'Subtotal: ${formatINR(b['rentalSubtotal'] as num?)}',
                            style: const TextStyle(fontSize: 12)),
                        Text(
                            'Deposit: ${formatINR(b['securityDeposit'] as num?)}',
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Total: ${formatINR(b['totalPayable'] as num?)}  •  Owner Net: ${formatINR(b['ownerEarnings'] as num?)}',
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: UsrexoColors.navy),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Owner Accept/Reject
              if (status == 'PENDING' && isOwner)
                _ActionCard(
                  title: 'Action required: Confirm request',
                  bg: const Color(0xFFFFFBEB),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _runAction(
                            () => ref
                                .read(bookingsRepositoryProvider)
                                .ownerRespond(widget.bookingId, 'reject'),
                            'Booking rejected',
                          ),
                          child: const Text('Reject'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => _runAction(
                            () => ref
                                .read(bookingsRepositoryProvider)
                                .ownerRespond(widget.bookingId, 'accept'),
                            'Accepted! Awaiting renter payment.',
                          ),
                          child: const Text('Accept'),
                        ),
                      ),
                    ],
                  ),
                ),

              // Renter Pay Now
              if ((status == 'PAYMENT_PENDING' || status == 'ACCEPTED') &&
                  isRenter)
                _ActionCard(
                  title: 'Owner accepted — pay to confirm',
                  bg: UsrexoColors.orangeSoft,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                        backgroundColor: UsrexoColors.orange),
                    onPressed: () => context.push(
                        '/bookings/${widget.bookingId}/checkout',
                        extra: b),
                    child: Text(
                        'Proceed to Payment (${formatINR(b['totalPayable'] as num?)})'),
                  ),
                ),

              // Handover OTP + Condition Photo
              if (status == 'CONFIRMED')
                _ActionCard(
                  title: 'Handover OTP: ${b['handoverOtp']}',
                  bg: const Color(0xFFEEF2FF),
                  child: isOwner
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                                controller: _otpCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                    labelText: 'Enter Handover OTP')),
                            const SizedBox(height: 8),
                            TextField(
                                controller: _noteCtrl,
                                decoration: const InputDecoration(
                                    labelText: 'Condition note')),
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: () => _pickConditionPhoto('handovers'),
                              icon: const Icon(Icons.camera_alt_rounded,
                                  size: 16),
                              label: Text(_conditionPhotoName ??
                                  'Attach handover condition photo'),
                            ),
                            const SizedBox(height: 10),
                            ElevatedButton(
                              onPressed: () => _runAction(
                                () => ref
                                    .read(bookingsRepositoryProvider)
                                    .confirmHandover(
                                      widget.bookingId,
                                      _otpCtrl.text.trim(),
                                      photoUrl: _conditionPhotoUrl,
                                      notes: _noteCtrl.text.trim(),
                                    ),
                                'Handover verified! Rental is Active.',
                              ),
                              child: const Text('Verify Handover & Start'),
                            ),
                          ],
                        )
                      : Text(
                          'Share OTP ${b['handoverOtp']} with the owner after inspecting the item.',
                          style: const TextStyle(fontSize: 12)),
                ),

              // Active -> Initiate Return
              if (status == 'ACTIVE' && isRenter)
                _ActionCard(
                  title: 'Rental is Active',
                  bg: const Color(0xFFECFDF5),
                  child: ElevatedButton(
                    onPressed: () => _runAction(
                      () => ref
                          .read(bookingsRepositoryProvider)
                          .initiateReturn(widget.bookingId),
                      'Return initiated!',
                    ),
                    child: const Text('Initiate Return'),
                  ),
                ),

              // Return Pending -> Return OTP + Condition Photo
              if (status == 'RETURN_PENDING')
                _ActionCard(
                  title: 'Return OTP: ${b['returnOtp']}',
                  bg: const Color(0xFFFAF5FF),
                  child: isOwner
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                                controller: _otpCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                    labelText: 'Enter Return OTP')),
                            const SizedBox(height: 8),
                            TextField(
                                controller: _noteCtrl,
                                decoration: const InputDecoration(
                                    labelText: 'Return condition note')),
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: () => _pickConditionPhoto('returns'),
                              icon: const Icon(Icons.camera_alt_rounded,
                                  size: 16),
                              label: Text(_conditionPhotoName ??
                                  'Attach return condition photo'),
                            ),
                            const SizedBox(height: 10),
                            ElevatedButton(
                              onPressed: () => _runAction(
                                () => ref
                                    .read(bookingsRepositoryProvider)
                                    .confirmReturn(
                                      widget.bookingId,
                                      _otpCtrl.text.trim(),
                                      photoUrl: _conditionPhotoUrl,
                                      notes: _noteCtrl.text.trim(),
                                    ),
                                'Return verified! Deposit refunded.',
                              ),
                              child:
                                  const Text('Confirm Return & Refund Deposit'),
                            ),
                          ],
                        )
                      : Text(
                          'Share OTP ${b['returnOtp']} when returning the item to trigger your deposit refund.',
                          style: const TextStyle(fontSize: 12)),
                ),

              // Rate & Review CTA
              if (status == 'COMPLETED' && isRenter && !hasMyReview) ...[
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                      backgroundColor: UsrexoColors.orange),
                  onPressed: _openReviewSheet,
                  icon: const Icon(Icons.star_rounded),
                  label: const Text('Rate & Review this Rental'),
                ),
                const SizedBox(height: 12),
              ],

              // Timeline
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                    color: UsrexoColors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: UsrexoColors.ivoryBorder)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Booking Timeline',
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                            color: UsrexoColors.navy)),
                    const SizedBox(height: 10),
                    ...timeline.map((ev) {
                      final e = ev as Map<String, dynamic>;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                                margin: const EdgeInsets.only(top: 4),
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                    color: UsrexoColors.orange,
                                    shape: BoxShape.circle)),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(e['status']?.toString() ?? '',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12,
                                          color: UsrexoColors.navy)),
                                  Text(e['note']?.toString() ?? '',
                                      style: const TextStyle(
                                          fontSize: 11, color: Colors.black54)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),

              if (['CONFIRMED', 'ACTIVE', 'RETURN_PENDING']
                  .contains(status)) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.redAccent),
                  onPressed: () => _openDisputeSheet(b),
                  icon: const Icon(Icons.flag_outlined, size: 16),
                  label: const Text('Report Issue / Raise Dispute'),
                ),
              ],

              if (['PENDING', 'ACCEPTED', 'PAYMENT_PENDING', 'CONFIRMED']
                  .contains(status)) ...[
                const SizedBox(height: 8),
                TextButton(
                  style:
                      TextButton.styleFrom(foregroundColor: Colors.redAccent),
                  onPressed: _openCancelDialog,
                  child: const Text('Cancel Booking (per policy)'),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _ActionCard extends StatelessWidget {
  final String title;
  final Color bg;
  final Widget child;
  const _ActionCard(
      {required this.title, required this.bg, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: UsrexoColors.ivoryBorder)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title,
              style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  color: UsrexoColors.navy)),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}
