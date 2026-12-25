import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/providers/auth_provider.dart';
import '../../owner/providers/owner_provider.dart';

class OwnerEarningsScreen extends ConsumerStatefulWidget {
  const OwnerEarningsScreen({super.key});

  @override
  ConsumerState<OwnerEarningsScreen> createState() => _OwnerEarningsScreenState();
}

class _OwnerEarningsScreenState extends ConsumerState<OwnerEarningsScreen> {
  String _filter = 'all'; // all | pending | paid | on_hold

  bool _matchesFilter(String status) {
    return switch (_filter) {
      'pending' => status == 'PENDING' || status == 'PROCESSING',
      'paid' => status == 'PAID',
      'on_hold' => status == 'ON_HOLD',
      _ => true,
    };
  }

  String _payoutSummary(Map<String, dynamic>? user) {
    final method = mapVal(user, 'payoutMethod')?.toString() ?? '';
    if (method == 'UPI') {
      final upi = mapVal(user, 'payoutUpiId')?.toString() ?? '';
      return upi.isNotEmpty ? 'UPI: $upi' : '';
    }
    if (method == 'BANK') {
      final numStr = mapVal(user, 'payoutAccountNumber')?.toString() ?? '';
      final ifsc = mapVal(user, 'payoutIfsc')?.toString() ?? '';
      if (numStr.isNotEmpty) {
        final tail = numStr.length > 4 ? numStr.substring(numStr.length - 4) : numStr;
        return 'Bank ••••$tail${ifsc.isNotEmpty ? ' ($ifsc)' : ''}';
      }
    }
    return '';
  }

  Future<void> _openPayoutSheet(Map<String, dynamic>? user) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: UsrexoColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _PayoutDetailsSheet(user: user),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Payout account saved!')),
      );
    }
  }

  Widget _buildPayoutAccountCard(Map<String, dynamic>? user) {
    final summary = _payoutSummary(user);
    final configured = summary.isNotEmpty;
    return Material(
      color: configured ? UsrexoColors.white : UsrexoColors.orangeSoft,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openPayoutSheet(user),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: configured
                  ? UsrexoColors.ivoryBorder
                  : UsrexoColors.orange.withValues(alpha: 0.5),
            ),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: configured ? UsrexoColors.navySoft : Colors.white,
                child: Icon(
                  Icons.account_balance_rounded,
                  size: 18,
                  color: configured ? UsrexoColors.navy : UsrexoColors.orangeDeep,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      configured ? 'Payout Account' : 'Link Payout Account',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: UsrexoColors.navy,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      configured ? summary : 'Add UPI ID or Bank Account + IFSC to receive earnings',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: configured ? Colors.black54 : UsrexoColors.orangeDeep,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                configured ? 'Edit' : 'Add',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: UsrexoColors.orangeDeep,
                ),
              ),
              const Icon(Icons.chevron_right_rounded, size: 18, color: UsrexoColors.orangeDeep),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final payoutsAsync = ref.watch(ownerEarningsProvider);
    final dateFmt = DateFormat('d MMM yyyy');

    return payoutsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator(color: UsrexoColors.navy)),
      error: (_, __) => EmptyStateCard(
        icon: Icons.cloud_off_rounded,
        title: 'Could not load earnings',
        actionLabel: 'Retry',
        onAction: () => ref.invalidate(ownerEarningsProvider),
      ),
      data: (payouts) {
        if (payouts.isEmpty) {
          return RefreshIndicator(
            onRefresh: () => ref.refresh(ownerEarningsProvider.future),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildPayoutAccountCard(user),
                const SizedBox(height: 40),
                const EmptyStateCard(
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'No payouts yet',
                  subtitle: 'Earnings from completed rentals will appear here automatically after return confirmation.',
                ),
              ],
            ),
          );
        }

        // Single source of truth: sum strictly from payouts ledger (fixes double-counting bug)
        final validPayouts = payouts.where((p) => ['PAID', 'PENDING', 'PROCESSING'].contains((p as Map)['status']));
        final gross = validPayouts.fold<num>(0, (s, p) => s + ((p as Map)['grossRental'] as num? ?? 0));
        final fee = validPayouts.fold<num>(0, (s, p) => s + ((p as Map)['commissionDeducted'] as num? ?? 0));
        final net = validPayouts.fold<num>(0, (s, p) => s + ((p as Map)['netPayout'] as num? ?? 0));

        final paidOut = payouts
            .where((p) => (p as Map)['status'] == 'PAID')
            .fold<num>(0, (s, p) => s + ((p as Map)['netPayout'] as num? ?? 0));
        final pendingAmt = payouts
            .where((p) => ['PENDING', 'PROCESSING'].contains((p as Map)['status']))
            .fold<num>(0, (s, p) => s + ((p as Map)['netPayout'] as num? ?? 0));
        final onHoldAmt = payouts
            .where((p) => (p as Map)['status'] == 'ON_HOLD')
            .fold<num>(0, (s, p) => s + ((p as Map)['netPayout'] as num? ?? 0));

        final pendingCount = payouts.where((p) => ['PENDING', 'PROCESSING'].contains((p as Map)['status'])).length;
        final paidCount = payouts.where((p) => (p as Map)['status'] == 'PAID').length;
        final onHoldCount = payouts.where((p) => (p as Map)['status'] == 'ON_HOLD').length;

        final filtered = payouts
            .where((p) => _matchesFilter((p as Map)['status']?.toString() ?? 'PENDING'))
            .toList();

        return RefreshIndicator(
          onRefresh: () => ref.refresh(ownerEarningsProvider.future),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Navy Hero Earnings Card
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: UsrexoColors.navy,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Lifetime Net Earnings', style: TextStyle(color: Colors.white70, fontSize: 12)),
                    const SizedBox(height: 4),
                    Text(
                      formatINR(net),
                      style: const TextStyle(color: UsrexoColors.orange, fontSize: 28, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(12)),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Paid Out', style: TextStyle(color: Colors.white60, fontSize: 10.5)),
                                const SizedBox(height: 2),
                                Text(formatINR(paidOut), style: const TextStyle(color: Color(0xFF6EE7B7), fontSize: 14.5, fontWeight: FontWeight.w800)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(12)),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Pending Payout', style: TextStyle(color: Colors.white60, fontSize: 10.5)),
                                const SizedBox(height: 2),
                                Text(formatINR(pendingAmt), style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w800)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 22, color: Colors.white24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Gross Rental: ${formatINR(gross)}', style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                        Text('Platform Fee: ${formatINR(fee)}', style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),
              _buildPayoutAccountCard(user),

              if (onHoldAmt > 0) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF1F2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFECDD3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.pause_circle_outline_rounded, size: 16, color: Color(0xFFBE123C)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${formatINR(onHoldAmt)} currently on hold pending review or dispute resolution.',
                          style: const TextStyle(fontSize: 11, color: Color(0xFFBE123C), fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else if (pendingAmt > 0) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: UsrexoColors.navySoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline_rounded, size: 15, color: UsrexoColors.navy),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Completed payouts stay Pending for a 24h cooling window before settlement.',
                          style: TextStyle(fontSize: 11, color: UsrexoColors.navy, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 16),
              const Text('Payout History', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: UsrexoColors.navy)),
              const SizedBox(height: 10),

              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _EarningsFilterChip(label: 'All (${payouts.length})', selected: _filter == 'all', onTap: () => setState(() => _filter = 'all')),
                    const SizedBox(width: 8),
                    _EarningsFilterChip(label: 'Pending ($pendingCount)', selected: _filter == 'pending', onTap: () => setState(() => _filter = 'pending')),
                    const SizedBox(width: 8),
                    _EarningsFilterChip(label: 'Paid ($paidCount)', selected: _filter == 'paid', onTap: () => setState(() => _filter = 'paid')),
                    if (onHoldCount > 0) ...[
                      const SizedBox(width: 8),
                      _EarningsFilterChip(label: 'On Hold ($onHoldCount)', selected: _filter == 'on_hold', onTap: () => setState(() => _filter = 'on_hold')),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),

              if (filtered.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: EmptyStateCard(
                    icon: Icons.filter_list_off_rounded,
                    title: 'No payouts in this filter',
                    subtitle: 'Switch back to All to see your complete payout history.',
                  ),
                )
              else
                ...filtered.map((item) {
                  final po = item as Map<String, dynamic>;
                  final bookingId = po['bookingId']?.toString();
                  final code = mapVal(po['booking'], 'code')?.toString() ?? po['id'].toString();
                  final prodName = mapVal(mapVal(po['booking'], 'product'), 'name')?.toString();
                  final dt = DateTime.tryParse(po['createdAt']?.toString() ?? '')?.toLocal();
                  final bank = po['bankAccount']?.toString().trim() ?? '';
                  final utrRef = po['utrRef']?.toString().trim() ?? '';

                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: UsrexoColors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: UsrexoColors.ivoryBorder),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: (bookingId != null && bookingId.isNotEmpty)
                          ? () => context.push('/bookings/$bookingId')
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    prodName ?? code,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: UsrexoColors.navy),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  formatINR(po['netPayout'] as num?),
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: Color(0xFF065F46)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              [code, if (dt != null) dateFmt.format(dt), if (bank.isNotEmpty) bank].join(' • '),
                              style: const TextStyle(fontSize: 11, color: Colors.black54),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Gross ${formatINR(po['grossRental'] as num?)} − Fee ${formatINR(po['commissionDeducted'] as num?)}',
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.black54),
                                  ),
                                ),
                                StatusBadge(status: po['status']?.toString() ?? 'PENDING'),
                              ],
                            ),
                            if (utrRef.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () {
                                  Clipboard.setData(ClipboardData(text: utrRef));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('UTR reference copied')),
                                  );
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFECFDF5),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: const Color(0xFFA7F3D0)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.receipt_long_rounded, size: 13, color: Color(0xFF065F46)),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          'UTR / Ref: $utrRef',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF065F46),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      const Icon(Icons.copy_rounded, size: 12, color: Color(0xFF065F46)),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                }),
            ],
          ),
        );
      },
    );
  }
}

class _EarningsFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _EarningsFilterChip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? UsrexoColors.navy : UsrexoColors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? UsrexoColors.navy : UsrexoColors.ivoryBorder),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: selected ? Colors.white : UsrexoColors.navy),
        ),
      ),
    );
  }
}

class _PayoutDetailsSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic>? user;
  const _PayoutDetailsSheet({required this.user});

  @override
  ConsumerState<_PayoutDetailsSheet> createState() => _PayoutDetailsSheetState();
}

class _PayoutDetailsSheetState extends ConsumerState<_PayoutDetailsSheet> {
  final _formKey = GlobalKey<FormState>();
  late String _method;
  late final TextEditingController _upiCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _accCtrl;
  late final TextEditingController _ifscCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final u = widget.user;
    _method = mapVal(u, 'payoutMethod')?.toString() == 'BANK' ? 'BANK' : 'UPI';
    _upiCtrl = TextEditingController(text: mapVal(u, 'payoutUpiId')?.toString() ?? '');
    _nameCtrl = TextEditingController(text: mapVal(u, 'payoutAccountName')?.toString() ?? '');
    _accCtrl = TextEditingController(text: mapVal(u, 'payoutAccountNumber')?.toString() ?? '');
    _ifscCtrl = TextEditingController(text: mapVal(u, 'payoutIfsc')?.toString() ?? '');
  }

  @override
  void dispose() {
    _upiCtrl.dispose();
    _nameCtrl.dispose();
    _accCtrl.dispose();
    _ifscCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);
    try {
      await ref.read(dioProvider).patch('/me/payout-details', data: {
        'method': _method,
        if (_method == 'UPI') 'upiId': _upiCtrl.text.trim(),
        if (_method == 'BANK') ...{
          'accountName': _nameCtrl.text.trim(),
          'accountNumber': _accCtrl.text.replaceAll(' ', '').trim(),
          'ifsc': _ifscCtrl.text.trim().toUpperCase(),
        },
      });
      await ref.read(authProvider.notifier).refreshUser();
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 16, 16 + bottomInset),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(color: Colors.black12, borderRadius: BorderRadius.circular(999)),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Owner Payout Account',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: UsrexoColors.navy),
              ),
              const SizedBox(height: 4),
              const Text(
                'Earnings are settled to this account after the 24h cooling window.',
                style: TextStyle(fontSize: 11.5, color: Colors.black54),
              ),
              const SizedBox(height: 14),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'UPI', label: Text('UPI ID'), icon: Icon(Icons.qr_code_rounded, size: 16)),
                  ButtonSegment(value: 'BANK', label: Text('Bank Account'), icon: Icon(Icons.account_balance_rounded, size: 16)),
                ],
                selected: {_method},
                onSelectionChanged: (s) => setState(() => _method = s.first),
              ),
              const SizedBox(height: 14),
              if (_method == 'UPI')
                TextFormField(
                  controller: _upiCtrl,
                  decoration: const InputDecoration(
                    labelText: 'UPI ID *',
                    hintText: 'name@okaxis / name@ybl',
                  ),
                  validator: (v) {
                    final t = v?.trim() ?? '';
                    return RegExp(r'^[a-zA-Z0-9._-]{2,64}@[a-zA-Z]{2,32}$').hasMatch(t)
                        ? null
                        : 'Enter a valid UPI ID (e.g. name@okaxis)';
                  },
                )
              else ...[
                TextFormField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: 'Account Holder Name *'),
                  validator: (v) => (v == null || v.trim().length < 2) ? 'Enter holder name' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _accCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Account Number *'),
                  validator: (v) {
                    final t = (v ?? '').replaceAll(' ', '').trim();
                    return RegExp(r'^\d{9,18}$').hasMatch(t) ? null : 'Enter 9–18 digit account number';
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _ifscCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'IFSC Code *', hintText: 'HDFC0001234'),
                  validator: (v) {
                    final t = (v ?? '').trim().toUpperCase();
                    return RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(t) ? null : 'Enter valid 11-character IFSC';
                  },
                ),
              ],
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: UsrexoColors.orange,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Saving...' : 'Save Payout Account', style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
