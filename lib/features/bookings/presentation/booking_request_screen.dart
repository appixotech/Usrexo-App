import 'dart:async';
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
  bool _isHourly = false;
  DateTime _startDate = DateTime.now().add(const Duration(days: 1));
  DateTime _endDate = DateTime.now().add(const Duration(days: 3));
  int _hours = 4;
  late String _pickupMethod;
  bool _submitting = false;

  Map<String, dynamic>? _quote;
  bool _quoteLoading = true;
  String? _quoteError;
  int _quoteSeq = 0;
  Timer? _debounce;

  int get _minRentalDays => ((widget.product['minRentalDays'] as num?)?.toInt() ?? 1).clamp(1, 365);

  bool get _hourlyEnabled {
    final hp = (widget.product['hourlyPrice'] as num?) ?? 0;
    return hp > 0 && _minRentalDays <= 1;
  }

  List<String> get _allowedPickups {
    final pm = widget.product['pickupMethod']?.toString() ?? 'OWNER_PICKUP';
    if (pm == 'MEETUP_POINT') return const ['MEETUP_POINT'];
    if (pm == 'BOTH_OPTIONS') return const ['OWNER_PICKUP', 'MEETUP_POINT'];
    return const ['OWNER_PICKUP'];
  }

  bool _isDayUnavailable(DateTime day) {
    final target = DateTime(day.year, day.month, day.day);
    final blockedList = (widget.product['blockedDates'] as List?) ?? const [];
    for (final raw in blockedList) {
      final dt = DateTime.tryParse((raw as Map)['date']?.toString() ?? '')?.toLocal();
      if (dt != null && DateTime(dt.year, dt.month, dt.day) == target) return true;
    }
    final bookingsList = (widget.product['bookings'] as List?) ?? const [];
    for (final raw in bookingsList) {
      final m = raw as Map;
      final s = DateTime.tryParse(m['startDate']?.toString() ?? '')?.toLocal();
      final e = DateTime.tryParse(m['endDate']?.toString() ?? '')?.toLocal();
      if (s == null || e == null) continue;
      final sDay = DateTime(s.year, s.month, s.day);
      final eDay = DateTime(e.year, e.month, e.day);
      if (!target.isBefore(sDay) && !target.isAfter(eDay)) return true;
    }
    return false;
  }

  DateTime _firstSelectableFrom(DateTime from, DateTime last) {
    var cursor = DateTime(from.year, from.month, from.day);
    for (var i = 0; i < 60 && !cursor.isAfter(last); i++) {
      if (!_isDayUnavailable(cursor)) return cursor;
      cursor = cursor.add(const Duration(days: 1));
    }
    return from;
  }

  @override
  void initState() {
    super.initState();
    _pickupMethod = _allowedPickups.first;
    final lastAllowed = DateTime.now().add(const Duration(days: 365));
    _startDate = _firstSelectableFrom(_startDate, lastAllowed);
    final minEnd = _startDate.add(Duration(days: _minRentalDays - 1));
    _endDate = _firstSelectableFrom(_endDate.isBefore(minEnd) ? minEnd : _endDate, lastAllowed);
    _fetchQuoteNow();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _scheduleQuote() {
    _debounce?.cancel();
    setState(() {
      _quoteLoading = true;
      _quoteError = null;
    });
    _debounce = Timer(const Duration(milliseconds: 250), _fetchQuoteNow);
  }

  Future<void> _fetchQuoteNow() async {
    final seq = ++_quoteSeq;
    final fmt = DateFormat('yyyy-MM-dd');
    final effectiveEnd = _isHourly ? _startDate : _endDate;
    try {
      final result = await ref.read(bookingsRepositoryProvider).fetchQuote(
            productId: widget.product['id'].toString(),
            startDate: fmt.format(_startDate),
            endDate: fmt.format(effectiveEnd),
            mode: _isHourly ? 'HOURLY' : 'DATE',
            hours: _isHourly ? _hours : null,
          );
      if (!mounted || seq != _quoteSeq) return;
      setState(() {
        _quote = result;
        _quoteLoading = false;
        _quoteError = null;
      });
    } catch (e) {
      if (!mounted || seq != _quoteSeq) return;
      setState(() {
        _quoteLoading = false;
        _quoteError = extractApiError(e);
      });
    }
  }

  int get _localDaySpan {
    final s = DateTime(_startDate.year, _startDate.month, _startDate.day);
    final e = DateTime(_endDate.year, _endDate.month, _endDate.day);
    return (e.difference(s).inDays + 1).clamp(1, 365);
  }

  String _formatPickupLabel(String val) => val == 'MEETUP_POINT' ? 'Meetup Point' : 'Owner Pickup';

  String _planBadgeLabel(String plan) {
    if (plan == 'WEEKLY') return 'Weekly Rate Applied';
    if (plan == 'HOURLY') return 'Hourly';
    return 'Daily Rate';
  }

  Future<void> _pickDate(bool isStart) async {
    final today = DateTime.now();
    final last = today.add(const Duration(days: 365));
    final rawInitial = isStart ? _startDate : _endDate;
    final first = isStart ? DateTime(today.year, today.month, today.day) : _startDate;
    final candidate = rawInitial.isBefore(first) ? first : rawInitial;
    final safeInitial = _firstSelectableFrom(candidate, last);
    final picked = await showDatePicker(
      context: context,
      initialDate: safeInitial,
      firstDate: first,
      lastDate: last,
      selectableDayPredicate: (day) => !_isDayUnavailable(day),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_isHourly || _endDate.isBefore(_startDate)) {
          _endDate = _startDate;
        }
      } else {
        _endDate = picked;
      }
    });
    _scheduleQuote();
  }

  Future<void> _submit() async {
    setState(() => _submitting = true);
    try {
      final fmt = DateFormat('yyyy-MM-dd');
      final effectiveEnd = _isHourly ? _startDate : _endDate;
      final created = await ref.read(bookingsRepositoryProvider).createBooking(
            productId: widget.product['id'].toString(),
            startDate: fmt.format(_startDate),
            endDate: fmt.format(effectiveEnd),
            mode: _isHourly ? 'HOURLY' : 'DATE',
            hours: _isHourly ? _hours : null,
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

    final q = _quote;
    final dateFmt = DateFormat('EEE, d MMM');
    final appliedPlan = q?['appliedPlan']?.toString() ?? (_isHourly ? 'HOURLY' : 'DAILY');
    final daySpan = (q?['daySpan'] as num?)?.toInt() ?? _localDaySpan;
    final subtotal = (q?['rentalSubtotal'] as num?) ?? 0;
    final dailyEquivalent = (q?['dailyEquivalentTotal'] as num?) ?? subtotal;
    final deposit = (q?['securityDeposit'] as num?) ?? ((p['securityDeposit'] as num?) ?? 0);
    final total = (q?['totalPayable'] as num?) ?? (subtotal + deposit);
    final savings = (q?['savings'] as num?) ?? 0;
    final breakdownLabel = q?['breakdownLabel']?.toString() ?? '';
    final weeklyTip = q?['weeklyTip']?.toString();
    final validationError = q?['validationError']?.toString();
    final conflictReason = q?['conflictReason']?.toString();
    final available = q?['available'] == true;

    final warningText = conflictReason ?? validationError;
    final blockedSubmit = _submitting || _quoteLoading || (_quoteError != null) || !available;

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

          // 2. Smart Date & Pickup Card (best price applied automatically by backend)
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
                    const Text('When do you need it?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: UsrexoColors.navy)),
                    if (!_isHourly)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: UsrexoColors.navySoft, borderRadius: BorderRadius.circular(999)),
                        child: Text(
                          '$daySpan ${daySpan == 1 ? 'day' : 'days'}',
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: UsrexoColors.navy),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'Best daily or weekly rate is applied automatically.',
                  style: TextStyle(fontSize: 11.5, color: Colors.black54),
                ),
                const SizedBox(height: 12),

                if (_isHourly) ...[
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
                            IconButton(
                              onPressed: _hours > 2
                                  ? () {
                                      setState(() => _hours--);
                                      _scheduleQuote();
                                    }
                                  : null,
                              icon: const Icon(Icons.remove_circle_outline_rounded),
                            ),
                            Text('$_hours hrs', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: UsrexoColors.navy)),
                            IconButton(
                              onPressed: _hours < 12
                                  ? () {
                                      setState(() => _hours++);
                                      _scheduleQuote();
                                    }
                                  : null,
                              icon: const Icon(Icons.add_circle_outline_rounded),
                            ),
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

                // Optional same-day hourly toggle (only when owner offers hourly pricing)
                if (_hourlyEnabled) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: _isHourly ? UsrexoColors.orangeSoft : UsrexoColors.ivory,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _isHourly ? UsrexoColors.orange : UsrexoColors.ivoryBorder),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.schedule_rounded, size: 17, color: UsrexoColors.orangeDeep),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Need it for just a few hours?',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: UsrexoColors.navy),
                          ),
                        ),
                        Switch.adaptive(
                          value: _isHourly,
                          activeThumbColor: UsrexoColors.orange,
                          onChanged: (val) {
                            setState(() {
                              _isHourly = val;
                              if (val) {
                                _endDate = _startDate;
                              } else if (_endDate.isBefore(_startDate.add(Duration(days: _minRentalDays - 1)))) {
                                _endDate = _startDate.add(Duration(days: _minRentalDays - 1));
                              }
                            });
                            _scheduleQuote();
                          },
                        ),
                      ],
                    ),
                  ),
                ],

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

          if (!_quoteLoading && warningText != null) ...[
            const SizedBox(height: 12),
            _WarningBanner(text: warningText),
          ],

          if (!_quoteLoading && warningText == null && savings > 0 && appliedPlan == 'WEEKLY') ...[
            const SizedBox(height: 12),
            _InfoBanner(
              icon: Icons.savings_outlined,
              bgColor: const Color(0xFFECFDF5),
              borderColor: const Color(0xFFA7F3D0),
              fgColor: const Color(0xFF065F46),
              text: 'Weekly rate applied • You save ${formatINR(savings)} compared to daily pricing!',
            ),
          ],

          if (!_quoteLoading && warningText == null && weeklyTip != null) ...[
            const SizedBox(height: 12),
            _InfoBanner(
              icon: Icons.lightbulb_outline_rounded,
              bgColor: UsrexoColors.navySoft,
              borderColor: const Color(0xFFCBD5E1),
              fgColor: UsrexoColors.navy,
              text: weeklyTip,
            ),
          ],

          const SizedBox(height: 12),

          // 3. Server-Calculated Renter-Only Price Summary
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
                  children: [
                    const Text('Price Summary', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: UsrexoColors.navy)),
                    const Spacer(),
                    if (!_quoteLoading && _quoteError == null && q != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: appliedPlan == 'WEEKLY' ? const Color(0xFFECFDF5) : UsrexoColors.ivory,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          _planBadgeLabel(appliedPlan),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: appliedPlan == 'WEEKLY' ? const Color(0xFF065F46) : UsrexoColors.navy,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_quoteLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: UsrexoColors.orange)),
                        SizedBox(width: 10),
                        Text('Calculating best price...', style: TextStyle(fontSize: 12.5, color: Colors.black54, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  )
                else if (_quoteError != null)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_quoteError!, style: const TextStyle(fontSize: 12, color: Color(0xFFBE123C), fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _scheduleQuote,
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text('Retry Quote'),
                      ),
                    ],
                  )
                else ...[
                  if (savings > 0 && appliedPlan == 'WEEKLY') ...[
                    _RowLine(
                      label: 'Standard daily rate ($daySpan days)',
                      value: formatINR(dailyEquivalent),
                    ),
                    _RowLine(
                      label: 'Weekly discount',
                      value: '-${formatINR(savings)}',
                      valueColor: const Color(0xFF059669),
                    ),
                    if (breakdownLabel.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          breakdownLabel,
                          style: const TextStyle(fontSize: 11, color: Colors.black45, fontWeight: FontWeight.w500),
                        ),
                      ),
                  ] else
                    _RowLine(label: breakdownLabel.isNotEmpty ? breakdownLabel : 'Rental subtotal', value: formatINR(subtotal)),
                  _RowLine(label: 'Refundable security deposit', value: formatINR(deposit)),
                  const Divider(height: 20, color: UsrexoColors.ivoryBorder),
                  _RowLine(
                    label: 'Total payable (after acceptance)',
                    value: formatINR(total),
                    bold: true,
                    valueColor: UsrexoColors.navy,
                  ),
                ],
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
                    Text(
                      _quoteLoading
                          ? '...'
                          : (_quoteError != null ? '—' : formatINR(total)),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: UsrexoColors.navy),
                    ),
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
    return _InfoBanner(
      icon: Icons.warning_amber_rounded,
      bgColor: const Color(0xFFFFF1F2),
      borderColor: const Color(0xFFFECDD3),
      fgColor: const Color(0xFFBE123C),
      text: text,
    );
  }
}

class _InfoBanner extends StatelessWidget {
  final IconData icon;
  final Color bgColor;
  final Color borderColor;
  final Color fgColor;
  final String text;
  const _InfoBanner({
    required this.icon,
    required this.bgColor,
    required this.borderColor,
    required this.fgColor,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Icon(icon, color: fgColor, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: TextStyle(fontSize: 11.5, color: fgColor, fontWeight: FontWeight.w600)),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: bold ? 13 : 12.5, fontWeight: bold ? FontWeight.w800 : FontWeight.w500, color: bold ? UsrexoColors.navy : Colors.black54),
            ),
          ),
          const SizedBox(width: 12),
          Text(value, style: TextStyle(fontSize: bold ? 15 : 12.5, fontWeight: FontWeight.w800, color: valueColor ?? UsrexoColors.navy)),
        ],
      ),
    );
  }
}
