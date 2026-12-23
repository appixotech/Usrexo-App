import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/data_sync.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../data/bookings_repository.dart';

class BookingRequestScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic> product;
  const BookingRequestScreen({super.key, required this.product});

  @override
  ConsumerState<BookingRequestScreen> createState() => _BookingRequestScreenState();
}

class _BookingRequestScreenState extends ConsumerState<BookingRequestScreen> {
  String _unit = 'DAILY';
  DateTime _startDate = DateTime.now().add(const Duration(days: 1));
  DateTime _endDate = DateTime.now().add(const Duration(days: 3));
  int _hours = 4;
  String _pickupMethod = 'OWNER_PICKUP';
  bool _submitting = false;

  int get _quantity {
    if (_unit == 'HOURLY') return _hours;
    final days = _endDate.difference(_startDate).inDays + 1;
    if (_unit == 'WEEKLY') return (days / 7).ceil().clamp(1, 52);
    return days.clamp(1, 365);
  }

  num get _rate {
    final p = widget.product;
    final daily = (p['dailyPrice'] as num?) ?? 500;
    if (_unit == 'HOURLY') return (p['hourlyPrice'] as num?) ?? (daily / 6).round();
    if (_unit == 'WEEKLY') return (p['weeklyPrice'] as num?) ?? daily * 6;
    return daily;
  }

  bool get _hasDateOverlap {
    final s = DateTime(_startDate.year, _startDate.month, _startDate.day);
    final e = DateTime(_endDate.year, _endDate.month, _endDate.day);
    final blocked = (widget.product['blockedDates'] as List?) ?? [];
    for (final item in blocked) {
      final raw = (item as Map)['date']?.toString();
      if (raw == null) continue;
      final d = DateTime.tryParse(raw);
      if (d != null && !d.isBefore(s) && !d.isAfter(e)) return true;
    }
    final existing = (widget.product['bookings'] as List?) ?? [];
    for (final item in existing) {
      final m = item as Map;
      final bs = DateTime.tryParse(m['startDate']?.toString() ?? '');
      final be = DateTime.tryParse(m['endDate']?.toString() ?? '');
      if (bs != null && be != null && !bs.isAfter(e) && !s.isAfter(be)) return true;
    }
    return false;
  }

  Future<void> _pickDate(bool isStart) async {
    final initial = isStart ? _startDate : _endDate;
    final first = isStart ? DateTime.now() : _startDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(first) ? first : initial,
      firstDate: first,
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_endDate.isBefore(_startDate)) _endDate = _startDate;
      } else {
        _endDate = picked;
      }
    });
  }

  Future<void> _submit() async {
    setState(() => _submitting = true);
    try {
      final fmt = DateFormat('yyyy-MM-dd');
      final created = await ref.read(bookingsRepositoryProvider).createBooking(
            productId: widget.product['id'].toString(),
            startDate: fmt.format(_startDate),
            endDate: fmt.format(_endDate),
            rentalUnit: _unit,
            quantity: _quantity,
            pickupMethod: _pickupMethod,
          );
      if (!mounted) return;
      DataSync.refreshAfterBookingChange(ref, created['id']?.toString());
      context.pushReplacement('/bookings/${created['id']}');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final subtotal = _rate * _quantity;
    final commission = (subtotal * 0.10).round();
    final ownerEarnings = subtotal - commission;
    final deposit = (p['securityDeposit'] as num?) ?? 0;
    final total = subtotal + deposit;
    final dateFmt = DateFormat('d MMM yyyy');

    return Scaffold(
      appBar: AppBar(title: const Text('Request Booking')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: UsrexoColors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: UsrexoColors.ivoryBorder)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: UsrexoColors.navy)),
                const SizedBox(height: 4),
                Text(p['location']?.toString() ?? '', style: const TextStyle(fontSize: 12, color: Colors.black54)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: UsrexoColors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: UsrexoColors.ivoryBorder)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Rental Plan', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                const SizedBox(height: 10),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'HOURLY', label: Text('Hourly')),
                    ButtonSegment(value: 'DAILY', label: Text('Daily')),
                    ButtonSegment(value: 'WEEKLY', label: Text('Weekly')),
                  ],
                  selected: {_unit},
                  onSelectionChanged: (s) => setState(() => _unit = s.first),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickDate(true),
                        icon: const Icon(Icons.calendar_today_rounded, size: 15),
                        label: Text(dateFmt.format(_startDate), style: const TextStyle(fontSize: 12)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickDate(false),
                        icon: const Icon(Icons.event_rounded, size: 15),
                        label: Text(dateFmt.format(_endDate), style: const TextStyle(fontSize: 12)),
                      ),
                    ),
                  ],
                ),
                if (_unit == 'HOURLY') ...[
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Duration (hours)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      Row(
                        children: [
                          IconButton(onPressed: _hours > 2 ? () => setState(() => _hours--) : null, icon: const Icon(Icons.remove_circle_outline)),
                          Text('$_hours h', style: const TextStyle(fontWeight: FontWeight.w800)),
                          IconButton(onPressed: _hours < 12 ? () => setState(() => _hours++) : null, icon: const Icon(Icons.add_circle_outline)),
                        ],
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _pickupMethod,
                  decoration: const InputDecoration(labelText: 'Pickup Preference'),
                  items: const [
                    DropdownMenuItem(value: 'OWNER_PICKUP', child: Text('Owner Pickup')),
                    DropdownMenuItem(value: 'MEETUP_POINT', child: Text('Meetup Point')),
                  ],
                  onChanged: (v) => setState(() => _pickupMethod = v ?? 'OWNER_PICKUP'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: UsrexoColors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: UsrexoColors.ivoryBorder)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Transparent Calculation', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                const SizedBox(height: 10),
                _RowLine(label: '${formatINR(_rate)} × $_quantity ${_unit.toLowerCase()}', value: formatINR(subtotal)),
                _RowLine(label: 'Platform commission (10% included)', value: formatINR(commission)),
                _RowLine(label: 'Owner receives (net)', value: formatINR(ownerEarnings), valueColor: const Color(0xFF065F46)),
                const Divider(height: 18, color: UsrexoColors.ivoryBorder),
                _RowLine(label: 'Refundable security deposit', value: formatINR(deposit)),
                const SizedBox(height: 6),
                _RowLine(label: 'Total payable after acceptance', value: formatINR(total), bold: true, valueColor: UsrexoColors.orangeDeep),
                const SizedBox(height: 8),
                const Text('You are not charged yet. Owner accepts first, then you pay to confirm & unlock Handover OTP.', style: TextStyle(fontSize: 11, color: Colors.black54)),
              ],
            ),
          ),
          if (_hasDateOverlap) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF1F2),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFFECDD3)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: Color(0xFFBE123C), size: 18),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Selected dates overlap an existing booking or owner-blocked date. Please choose different dates.',
                      style: TextStyle(fontSize: 11, color: Color(0xFFBE123C), fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: (_submitting || _hasDateOverlap) ? null : _submit,
            child: Text(_submitting ? 'Sending request...' : 'Send Booking Request'),
          ),
        ],
      ),
    );
  }
}

class _RowLine extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  final Color? valueColor;
  const _RowLine({required this.label, required this.value, this.bold = false, this.valueColor});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: bold ? 13 : 12, fontWeight: bold ? FontWeight.w800 : FontWeight.w500)),
          Text(value, style: TextStyle(fontSize: bold ? 15 : 12, fontWeight: FontWeight.w800, color: valueColor ?? UsrexoColors.navy)),
        ],
      ),
    );
  }
}
