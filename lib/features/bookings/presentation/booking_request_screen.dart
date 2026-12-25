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
  late String _pickupMethod;
  bool _submitting = false;

  int get _minRentalDays => ((widget.product['minRentalDays'] as num?)?.toInt() ?? 1).clamp(1, 365);

  List<String> get _allowedPickups {
    final pm = widget.product['pickupMethod']?.toString() ?? 'OWNER_PICKUP';
    if (pm == 'MEETUP_POINT') return const ['MEETUP_POINT'];
    if (pm == 'BOTH_OPTIONS') return const ['OWNER_PICKUP', 'MEETUP_POINT'];
    return const ['OWNER_PICKUP'];
  }

  @override
  void initState() {
    super.initState();
    _pickupMethod = _allowedPickups.first;
    final minEnd = _startDate.add(Duration(days: _minRentalDays - 1));
    if (_endDate.isBefore(minEnd)) {
      _endDate = minEnd;
    }
  }

  int get _daySpan {
    final s = DateTime(_startDate.year, _startDate.month, _startDate.day);
    final e = DateTime(_endDate.year, _endDate.month, _endDate.day);
    return (e.difference(s).inDays + 1).clamp(1, 365);
  }

  int get _quantity {
    if (_unit == 'HOURLY') return _hours;
    if (_unit == 'WEEKLY') return (_daySpan / 7).ceil().clamp(1, 52);
    return _daySpan;
  }

  String get _unitLabel {
    if (_unit == 'HOURLY') return _quantity == 1 ? 'hour' : 'hours';
    if (_unit == 'WEEKLY') return _quantity == 1 ? 'week' : 'weeks';
    return _quantity == 1 ? 'day' : 'days';
  }

  num get _rate {
    final p = widget.product;
    final daily = (p['dailyPrice'] as num?) ?? 500;
    if (_unit == 'HOURLY') return (p['hourlyPrice'] as num?) ?? (daily / 6).round();
    if (_unit == 'WEEKLY') return (p['weeklyPrice'] as num?) ?? daily * 6;
    return daily;
  }

  bool get _belowMinDays => _unit != 'HOURLY' && _daySpan < _minRentalDays;

  bool get _hasDateOverlap {
    final s = DateTime(_startDate.year, _startDate.month, _startDate.day);
    final e = _unit == 'HOURLY'
        ? s
        : DateTime(_endDate.year, _endDate.month, _endDate.day);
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

  String _formatPickupLabel(String val) => val == 'MEETUP_POINT' ? 'Meetup Point' : 'Owner Pickup';

  Future<void> _pickDate(bool isStart) async {
    final today = DateTime.now();
    final initial = isStart ? _startDate : _endDate;
    final first = isStart ? today : _startDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(first) ? first : initial,
      firstDate: first,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_unit == 'HOURLY' || _endDate.isBefore(_startDate)) {
          _endDate = _startDate;
        }
      } else {
        _endDate = picked;
      }
    });
  }

  Future<void> _submit() async {
    setState(() => _submitting = true);
    try {
      final fmt = DateFormat('yyyy-MM-dd');
      final effectiveEnd = _unit == 'HOURLY' ? _startDate : _endDate;
      final created = await ref.read(bookingsRepositoryProvider).createBooking(
            productId: widget.product['id'].toString(),
            startDate: fmt.format(_startDate),
            endDate: fmt.format(effectiveEnd),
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
    final imgs = (p['images'] as List?) ?? [];
    final thumb = imgs.isNotEmpty ? (imgs.first as Map)['url']?.toString() : null;
    final rawLoc = p['location']?.toString().trim() ?? '';
    final rawCity = p['city']?.toString().trim() ?? '';
    final displayAddress = (rawCity.isNotEmpty && !rawLoc.toLowerCase().contains(rawCity.toLowerCase()))
        ? (rawLoc.isEmpty ? rawCity : '$rawLoc, $rawCity')
        : (rawLoc.isNotEmpty ? rawLoc : rawCity);

    final subtotal = _rate * _quantity;
    final deposit = (p['securityDeposit'] as num?) ?? 0;
    final total = subtotal + deposit;
    final dateFmt = DateFormat('EEE, d MMM');
    final blockedSubmit = _submitting || _hasDateOverlap || _belowMinDays;

    return Scaffold(
      backgroundColor: UsrexoColors.ivory,
      appBar: AppBar(
        backgroundColor: UsrexoColors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text('Request Booking', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: UsrexoColors.navy)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          // 1. Product summary card with thumbnail
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: UsrexoColors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: UsrexoColors.ivoryBorder),
            ),
            child: Row(
              children: [
                UsrexoImage(url: thumb, width: 64, height: 64, borderRadius: 12),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p['name']?.toString() ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: UsrexoColors.navy, height: 1.2),
                      ),
                      if (displayAddress.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(Icons.location_on_outlined, size: 13, color: UsrexoColors.orangeDeep),
                            const SizedBox(width: 3),
                            Expanded(
                              child: Text(
                                displayAddress,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11.5, color: Colors.black54),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 2. Plan, Dates & Pickup Card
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
                    const Text('Rental Plan', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: UsrexoColors.navy)),
                    if (_unit != 'HOURLY')
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: UsrexoColors.navySoft, borderRadius: BorderRadius.circular(999)),
                        child: Text(
                          '$_daySpan ${_daySpan == 1 ? 'day' : 'days'}',
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: UsrexoColors.navy),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'HOURLY', label: Text('Hourly')),
                      ButtonSegment(value: 'DAILY', label: Text('Daily')),
                      ButtonSegment(value: 'WEEKLY', label: Text('Weekly')),
                    ],
                    selected: {_unit},
                    onSelectionChanged: (s) {
                      final next = s.first;
                      setState(() {
                        _unit = next;
                        if (next == 'HOURLY') {
                          _endDate = _startDate;
                        } else if (_endDate.isBefore(_startDate.add(Duration(days: _minRentalDays - 1)))) {
                          _endDate = _startDate.add(Duration(days: _minRentalDays - 1));
                        }
                      });
                    },
                  ),
                ),
                const SizedBox(height: 14),

                // Smart date picker: single date for Hourly, start+end for Daily/Weekly
                if (_unit == 'HOURLY') ...[
                  _DateTapCard(label: 'RENTAL DATE', value: dateFmt.format(_startDate), onTap: () => _pickDate(true)),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: UsrexoColors.ivory, borderRadius: BorderRadius.circular(12)),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Duration', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: UsrexoColors.navy)),
                        Row(
                          children: [
                            IconButton(onPressed: _hours > 2 ? () => setState(() => _hours--) : null, icon: const Icon(Icons.remove_circle_outline_rounded)),
                            Text('$_hours hrs', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: UsrexoColors.navy)),
                            IconButton(onPressed: _hours < 12 ? () => setState(() => _hours++) : null, icon: const Icon(Icons.add_circle_outline_rounded)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ] else
                  Row(
                    children: [
                      Expanded(child: _DateTapCard(label: 'START DATE', value: dateFmt.format(_startDate), onTap: () => _pickDate(true))),
                      const SizedBox(width: 10),
                      Expanded(child: _DateTapCard(label: 'RETURN DATE', value: dateFmt.format(_endDate), onTap: () => _pickDate(false))),
                    ],
                  ),

                const SizedBox(height: 14),
                if (_allowedPickups.length > 1)
                  DropdownButtonFormField<String>(
                    initialValue: _pickupMethod,
                    decoration: const InputDecoration(labelText: 'Pickup Preference'),
                    items: _allowedPickups
                        .map((v) => DropdownMenuItem(value: v, child: Text(_formatPickupLabel(v))))
                        .toList(),
                    onChanged: (v) => setState(() => _pickupMethod = v ?? _allowedPickups.first),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(color: UsrexoColors.ivory, borderRadius: BorderRadius.circular(12)),
                    child: Row(
                      children: [
                        const Icon(Icons.handshake_outlined, size: 16, color: UsrexoColors.navy),
                        const SizedBox(width: 8),
                        const Text('Pickup method', style: TextStyle(fontSize: 12, color: Colors.black54)),
                        const Spacer(),
                        Text(_formatPickupLabel(_pickupMethod), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: UsrexoColors.navy)),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          if (_belowMinDays) ...[
            const SizedBox(height: 12),
            _WarningBanner(text: 'This item requires a minimum rental of $_minRentalDays ${_minRentalDays == 1 ? 'day' : 'days'}.'),
          ],

          if (_hasDateOverlap) ...[
            const SizedBox(height: 12),
            const _WarningBanner(text: 'Selected dates overlap an existing booking or owner-blocked date. Please choose different dates.'),
          ],
          const SizedBox(height: 12),

          // 3. Clean Renter-Only Price Breakdown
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
                const Text('Price Summary', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: UsrexoColors.navy)),
                const SizedBox(height: 10),
                _RowLine(label: '${formatINR(_rate)} × $_quantity $_unitLabel', value: formatINR(subtotal)),
                _RowLine(label: 'Refundable security deposit', value: formatINR(deposit)),
                const Divider(height: 20, color: UsrexoColors.ivoryBorder),
                _RowLine(
                  label: 'Total payable (after acceptance)',
                  value: formatINR(total),
                  bold: true,
                  valueColor: UsrexoColors.navy,
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(color: const Color(0xFFF3F8F5), borderRadius: BorderRadius.circular(10)),
                  child: const Row(
                    children: [
                      Icon(Icons.verified_user_rounded, size: 15, color: Color(0xFF059669)),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '₹0 charged today. Pay only after the owner accepts to unlock your Handover OTP.',
                          style: TextStyle(fontSize: 11, color: Color(0xFF065F46), fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),

      // Always-visible Sticky Bottom Bar
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: const BoxDecoration(
            color: UsrexoColors.white,
            border: Border(top: BorderSide(color: UsrexoColors.ivoryBorder)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(formatINR(total), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: UsrexoColors.navy)),
                    const Text('₹0 charged now', style: TextStyle(fontSize: 11, color: Color(0xFF059669), fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: UsrexoColors.orange,
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                ),
                onPressed: blockedSubmit ? null : _submit,
                child: Text(
                  _submitting ? 'Sending...' : 'Send Request',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DateTapCard extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;
  const _DateTapCard({required this.label, required this.value, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: UsrexoColors.ivory,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: UsrexoColors.ivoryBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.black45, letterSpacing: 0.5)),
            const SizedBox(height: 3),
            Row(
              children: [
                const Icon(Icons.calendar_today_rounded, size: 13, color: UsrexoColors.navy),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(value, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: UsrexoColors.navy)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _WarningBanner extends StatelessWidget {
  final String text;
  const _WarningBanner({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F2),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFECDD3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: Color(0xFFBE123C), size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 11.5, color: Color(0xFFBE123C), fontWeight: FontWeight.w600)),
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
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: bold ? 13 : 12.5, fontWeight: bold ? FontWeight.w800 : FontWeight.w500, color: bold ? UsrexoColors.navy : Colors.black54)),
          Text(value, style: TextStyle(fontSize: bold ? 15 : 12.5, fontWeight: FontWeight.w800, color: valueColor ?? UsrexoColors.navy)),
        ],
      ),
    );
  }
}
