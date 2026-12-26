import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/data_sync.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/location_picker_sheet.dart';
import '../../auth/providers/auth_provider.dart';
import '../../home/data/home_repository.dart';
import '../data/owner_repository.dart';

class AddEditProductScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic>? existing;
  const AddEditProductScreen({super.key, this.existing});

  @override
  ConsumerState<AddEditProductScreen> createState() => _AddEditProductScreenState();
}

class _AddEditProductScreenState extends ConsumerState<AddEditProductScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _hourlyCtrl;
  late final TextEditingController _dailyCtrl;
  late final TextEditingController _weeklyCtrl;
  late final TextEditingController _depositCtrl;
  late final TextEditingController _locationCtrl;
  late final TextEditingController _instructionsCtrl;

  String? _categoryId;
  String _condition = 'LIKE_NEW';
  String _pickupMethod = 'OWNER_PICKUP';
  int _minRentalDays = 1;
  bool _ownershipDeclared = true;
  bool _uploadingPhotos = false;
  bool _submitting = false;
  String? _city;
  double? _lat;
  double? _lng;
  List<String> _imageUrls = [];

  bool get _isEdit => widget.existing != null;
  bool get _isRejected => _isEdit && mapVal(widget.existing, 'status')?.toString() == 'REJECTED';

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: mapVal(e, 'name')?.toString() ?? '');
    _descCtrl = TextEditingController(text: mapVal(e, 'description')?.toString() ?? '');
    _hourlyCtrl = TextEditingController(text: mapVal(e, 'hourlyPrice')?.toString() ?? '');
    _dailyCtrl = TextEditingController(text: mapVal(e, 'dailyPrice')?.toString() ?? '');
    _weeklyCtrl = TextEditingController(text: mapVal(e, 'weeklyPrice')?.toString() ?? '');
    _depositCtrl = TextEditingController(text: mapVal(e, 'securityDeposit')?.toString() ?? '');
    final activeLoc = ref.read(activeLocationProvider);
    _locationCtrl = TextEditingController(
      text: mapVal(e, 'location')?.toString() ?? (activeLoc == 'All cities' ? '' : activeLoc),
    );
    _instructionsCtrl = TextEditingController(text: mapVal(e, 'instructions')?.toString() ?? '');
    _categoryId = mapVal(e, 'categoryId')?.toString();
    _condition = mapVal(e, 'condition')?.toString() ?? 'LIKE_NEW';
    _pickupMethod = mapVal(e, 'pickupMethod')?.toString() ?? 'OWNER_PICKUP';
    _minRentalDays = ((mapVal(e, 'minRentalDays') as num?)?.toInt() ?? 1).clamp(1, 30);
    _city = mapVal(e, 'city')?.toString();
    _lat = (mapVal(e, 'lat') as num?)?.toDouble();
    _lng = (mapVal(e, 'lng') as num?)?.toDouble();
    final existingImgs = (mapVal(e, 'images') as List?) ?? [];
    _imageUrls = existingImgs.map((x) => (x as Map)['url'].toString()).toList();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _hourlyCtrl.dispose();
    _dailyCtrl.dispose();
    _weeklyCtrl.dispose();
    _depositCtrl.dispose();
    _locationCtrl.dispose();
    _instructionsCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPhotos() async {
    if (_uploadingPhotos) return;
    final files = await _picker.pickMultiImage(imageQuality: 82);
    if (files.isEmpty) return;

    setState(() => _uploadingPhotos = true);
    final repo = ref.read(ownerRepositoryProvider);
    try {
      for (final file in files.take(8 - _imageUrls.length)) {
        final secureUrl = await repo.uploadImage(file, folder: 'products');
        if (mounted) setState(() => _imageUrls.add(secureUrl));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _uploadingPhotos = false);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_ownershipDeclared) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please confirm the ownership declaration before publishing.')),
      );
      return;
    }
    if (_categoryId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Select a product category')));
      return;
    }
    if (_imageUrls.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please upload at least 1 product photo before publishing.')),
      );
      return;
    }

    setState(() => _submitting = true);
    final now = DateTime.now();
    final hourlyParsed = _hourlyCtrl.text.trim().isEmpty ? null : int.tryParse(_hourlyCtrl.text.trim());
    final weeklyParsed = _weeklyCtrl.text.trim().isEmpty ? null : int.tryParse(_weeklyCtrl.text.trim());
    final payload = <String, dynamic>{
      'name': _nameCtrl.text.trim(),
      'categoryId': _categoryId,
      'description': _descCtrl.text.trim(),
      'images': _imageUrls,
      if (_isEdit || hourlyParsed != null) 'hourlyPrice': hourlyParsed,
      'dailyPrice': int.parse(_dailyCtrl.text.trim()),
      if (_isEdit || weeklyParsed != null) 'weeklyPrice': weeklyParsed,
      'securityDeposit': int.parse(_depositCtrl.text.trim()),
      'minRentalDays': _minRentalDays,
      'location': _locationCtrl.text.trim(),
      if (_city != null && _city!.trim().isNotEmpty) 'city': _city!.trim(),
      if (_lat != null) 'lat': _lat,
      if (_lng != null) 'lng': _lng,
      'condition': _condition,
      'pickupMethod': _pickupMethod,
      'instructions': _instructionsCtrl.text.trim(),
      'availabilityStart': now.toIso8601String(),
      'availabilityEnd': now.add(const Duration(days: 180)).toIso8601String(),
      'ownershipDeclared': true,
    };

    try {
      final repo = ref.read(ownerRepositoryProvider);
      if (_isEdit) {
        await repo.updateListing(widget.existing!['id'].toString(), payload);
      } else {
        await repo.createListing(payload);
      }
      if (!mounted) return;
      DataSync.refreshAfterListingChange(ref);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isRejected
                ? 'Listing updated & resubmitted for review!'
                : (_isEdit ? 'Listing updated!' : 'Listing submitted for Admin approval!'),
          ),
        ),
      );
      context.pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Widget _sectionCard({
    required String title,
    String? subtitle,
    Widget? trailing,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: UsrexoColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: UsrexoColors.ivoryBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: UsrexoColors.navy),
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(subtitle, style: const TextStyle(fontSize: 11, color: Colors.black54, height: 1.35)),
          ],
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final homeData = ref.watch(homeDataProvider).valueOrNull;
    final categories = ((mapVal(homeData, 'categories') as List?) ?? []);
    final commissionPercent = ((mapVal(mapVal(homeData, 'settings'), 'commissionPercent') as num?) ?? 10).toDouble();
    final dailyVal = int.tryParse(_dailyCtrl.text.trim()) ?? 0;
    final weeklyVal = int.tryParse(_weeklyCtrl.text.trim());
    final netPerDay = dailyVal > 0 ? (dailyVal * (1 - commissionPercent / 100)).round() : 0;
    final sevenDayTotal = dailyVal * 7;
    final weeklySavings = (dailyVal > 0 && weeklyVal != null && weeklyVal > 0) ? (sevenDayTotal - weeklyVal) : 0;
    final weeklyNotDiscounted = dailyVal > 0 && weeklyVal != null && weeklyVal >= sevenDayTotal;

    if (_categoryId == null && categories.isNotEmpty) {
      _categoryId = (categories.first as Map)['id'].toString();
    }
    final selectedCat = categories.cast<Map>().where((c) => c['id'].toString() == _categoryId).firstOrNull;
    final needsVerify = mapVal(selectedCat, 'requiresVerification') == true;
    final rejectionReason = mapVal(widget.existing, 'rejectionReason')?.toString().trim() ?? '';

    final user = ref.watch(authProvider).user;
    final savedAddresses = (mapVal(user, 'addresses') as List?) ?? [];
    final payoutMethod = mapVal(user, 'payoutMethod')?.toString() ?? '';
    final hasPayout = (payoutMethod == 'UPI' &&
            (mapVal(user, 'payoutUpiId')?.toString().trim().isNotEmpty ?? false)) ||
        (payoutMethod == 'BANK' &&
            (mapVal(user, 'payoutAccountNumber')?.toString().trim().isNotEmpty ?? false));

    final ctaLabel = _submitting
        ? (_isRejected ? 'Resubmitting...' : (_isEdit ? 'Saving...' : 'Publishing...'))
        : (_isRejected ? 'Save & Resubmit for Review' : (_isEdit ? 'Save Changes' : 'Publish Listing'));

    return Scaffold(
      backgroundColor: UsrexoColors.ivory,
      appBar: AppBar(
        backgroundColor: UsrexoColors.white,
        surfaceTintColor: Colors.transparent,
        title: Text(
          _isEdit ? 'Edit Listing' : 'List an Item',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: UsrexoColors.navy),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          children: [
            if (_isRejected) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF1F2),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFFECDD3)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.error_outline_rounded, size: 18, color: Color(0xFFBE123C)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Changes needed before approval',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFFBE123C)),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            rejectionReason.isNotEmpty
                                ? rejectionReason
                                : 'Please update your listing details and resubmit for review.',
                            style: const TextStyle(fontSize: 11.5, color: Color(0xFF9F1239), height: 1.35),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // 1. Photos Card
            _sectionCard(
              title: 'Product Photos (${_imageUrls.length}/8)',
              subtitle: 'Add up to 8 clear photos. The first photo is your cover image.',
              trailing: TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: UsrexoColors.orangeDeep,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: (_imageUrls.length >= 8 || _uploadingPhotos) ? null : _pickPhotos,
                icon: _uploadingPhotos
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: UsrexoColors.orangeDeep),
                      )
                    : const Icon(Icons.add_a_photo_rounded, size: 16),
                label: Text(
                  _uploadingPhotos ? 'Uploading...' : 'Add Photos',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                ),
              ),
              children: [
                SizedBox(
                  height: 82,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      ..._imageUrls.asMap().entries.map((entry) {
                        final idx = entry.key;
                        final url = entry.value;
                        return Container(
                          width: 82,
                          height: 82,
                          margin: const EdgeInsets.only(right: 10),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              UsrexoImage(url: url, width: 82, height: 82, borderRadius: 14),
                              if (idx == 0)
                                Positioned(
                                  left: 5,
                                  bottom: 5,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: UsrexoColors.navy.withValues(alpha: 0.88),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: const Text(
                                      'Cover',
                                      style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                ),
                              Positioned(
                                top: 4,
                                right: 4,
                                child: InkWell(
                                  onTap: () => setState(() => _imageUrls.removeAt(idx)),
                                  child: Container(
                                    width: 22,
                                    height: 22,
                                    decoration: const BoxDecoration(
                                      color: Colors.black87,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(Icons.close_rounded, size: 13, color: Colors.white),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                      if (_imageUrls.length < 8)
                        InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: _uploadingPhotos ? null : _pickPhotos,
                          child: Container(
                            width: 82,
                            height: 82,
                            decoration: BoxDecoration(
                              color: UsrexoColors.ivory,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: UsrexoColors.ivoryBorder, width: 1.2),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  _uploadingPhotos ? Icons.hourglass_top_rounded : Icons.add_photo_alternate_outlined,
                                  size: 22,
                                  color: UsrexoColors.navy,
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'Add',
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: UsrexoColors.navy),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 2. Item Details Card
            _sectionCard(
              title: 'Item Details',
              subtitle: 'Clear titles and honest descriptions help your item get booked faster.',
              children: [
                TextFormField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Product Name *',
                    hintText: 'e.g. Sony Alpha ZV-E10 Camera Kit',
                  ),
                  validator: (v) => (v == null || v.trim().length < 3) ? 'Enter at least 3 characters' : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _categoryId,
                  decoration: const InputDecoration(labelText: 'Category *'),
                  items: categories
                      .map((c) => DropdownMenuItem(
                            value: (c as Map)['id'].toString(),
                            child: Text(c['name'].toString(), style: const TextStyle(fontSize: 13)),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() => _categoryId = v),
                ),
                if (needsVerify) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded, size: 18, color: Color(0xFF92400E)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            mapVal(selectedCat, 'launchNote')?.toString() ?? 'Verification required before activation.',
                            style: const TextStyle(fontSize: 11, color: Color(0xFF92400E)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Description & Accessories *',
                    hintText: 'Condition, included lens/batteries/charger/bag, or any usage notes',
                  ),
                  validator: (v) => (v == null || v.trim().length < 10) ? 'Add a helpful description (min 10 chars)' : null,
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 3. Pricing & Rental Rules Card
            _sectionCard(
              title: 'Pricing & Rental Rules',
              subtitle: 'Set your daily price as primary. Optional weekly discounts apply automatically for 7+ day bookings.',
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _dailyCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Daily Price ₹ *',
                          hintText: 'e.g. 800',
                        ),
                        validator: (v) => (int.tryParse(v ?? '') ?? 0) < 50 ? 'Min ₹50' : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _depositCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Security Deposit ₹ *',
                          hintText: 'e.g. 2500',
                        ),
                        validator: (v) {
                          final parsed = int.tryParse(v ?? '');
                          return (parsed == null || parsed < 0) ? 'Enter valid amount' : null;
                        },
                      ),
                    ),
                  ],
                ),
                if (dailyVal >= 50) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(color: const Color(0xFFF3F8F5), borderRadius: BorderRadius.circular(10)),
                    child: Row(
                      children: [
                        const Icon(Icons.account_balance_wallet_outlined, size: 15, color: Color(0xFF059669)),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            'You earn ~${formatINR(netPerDay)}/day (after ${commissionPercent.toStringAsFixed(commissionPercent % 1 == 0 ? 0 : 1)}% platform fee). Deposit is separate & refundable.',
                            style: const TextStyle(fontSize: 11, color: Color(0xFF065F46), fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: UsrexoColors.ivory, borderRadius: BorderRadius.circular(12)),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Minimum Rental Days', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: UsrexoColors.navy)),
                            Text('Protects against very short bookings', style: TextStyle(fontSize: 10.5, color: Colors.black54)),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: _minRentalDays > 1 ? () => setState(() => _minRentalDays--) : null,
                        icon: const Icon(Icons.remove_circle_outline_rounded, size: 20),
                      ),
                      Text('$_minRentalDays d', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: UsrexoColors.navy)),
                      IconButton(
                        onPressed: _minRentalDays < 30 ? () => setState(() => _minRentalDays++) : null,
                        icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _weeklyCtrl,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Weekly Price ₹ (Optional)',
                    helperText: 'Leave blank for no weekly discount',
                    suffixIcon: _weeklyCtrl.text.trim().isNotEmpty
                        ? IconButton(
                            tooltip: 'Clear weekly price',
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () => setState(() => _weeklyCtrl.clear()),
                          )
                        : null,
                  ),
                  validator: (v) {
                    final trimmed = v?.trim() ?? '';
                    if (trimmed.isEmpty) return null;
                    final parsed = int.tryParse(trimmed);
                    return (parsed == null || parsed < 1) ? 'Enter a valid amount' : null;
                  },
                ),
                if (dailyVal >= 50) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      ActionChip(
                        label: Text('10% off (${formatINR((sevenDayTotal * 0.9).round())})', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
                        onPressed: () => setState(() => _weeklyCtrl.text = (sevenDayTotal * 0.9).round().toString()),
                      ),
                      ActionChip(
                        label: Text('1 day free (${formatINR(dailyVal * 6)})', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
                        onPressed: () => setState(() => _weeklyCtrl.text = (dailyVal * 6).toString()),
                      ),
                    ],
                  ),
                ],
                if (weeklyNotDiscounted) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Tip: Set below ${formatINR(sevenDayTotal)} (7 × daily) so weekly bookings save renters money.',
                    style: const TextStyle(fontSize: 11, color: Color(0xFFB45309), fontWeight: FontWeight.w600),
                  ),
                ] else if (weeklySavings > 0) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Renters save ${formatINR(weeklySavings)} on 7-day bookings.',
                    style: const TextStyle(fontSize: 11, color: Color(0xFF059669), fontWeight: FontWeight.w700),
                  ),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  controller: _hourlyCtrl,
                  enabled: _minRentalDays <= 1,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Hourly Price ₹ (Optional)',
                    helperText: _minRentalDays > 1
                        ? 'Disabled while minimum rental is more than 1 day'
                        : 'Leave blank to disable same-day hourly bookings',
                    suffixIcon: (_minRentalDays <= 1 && _hourlyCtrl.text.trim().isNotEmpty)
                        ? IconButton(
                            tooltip: 'Clear hourly price',
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () => setState(() => _hourlyCtrl.clear()),
                          )
                        : null,
                  ),
                  validator: (v) {
                    if (_minRentalDays > 1) return null;
                    final trimmed = v?.trim() ?? '';
                    if (trimmed.isEmpty) return null;
                    final parsed = int.tryParse(trimmed);
                    return (parsed == null || parsed < 1) ? 'Enter a valid amount' : null;
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 4. Condition & Pickup Card
            _sectionCard(
              title: 'Condition & Pickup',
              subtitle: 'Only your area and approximate distance are shown publicly before booking.',
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _condition,
                        decoration: const InputDecoration(labelText: 'Condition'),
                        items: const [
                          DropdownMenuItem(value: 'BRAND_NEW', child: Text('Brand New')),
                          DropdownMenuItem(value: 'LIKE_NEW', child: Text('Like New')),
                          DropdownMenuItem(value: 'GOOD', child: Text('Good')),
                          DropdownMenuItem(value: 'FAIR', child: Text('Fair')),
                        ],
                        onChanged: (v) => setState(() => _condition = v ?? 'LIKE_NEW'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _pickupMethod,
                        decoration: const InputDecoration(labelText: 'Pickup'),
                        items: const [
                          DropdownMenuItem(value: 'OWNER_PICKUP', child: Text('Owner Pickup')),
                          DropdownMenuItem(value: 'MEETUP_POINT', child: Text('Meetup Point')),
                          DropdownMenuItem(value: 'BOTH_OPTIONS', child: Text('Both Options')),
                        ],
                        onChanged: (v) => setState(() => _pickupMethod = v ?? 'OWNER_PICKUP'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: UsrexoColors.orangeDeep,
                      side: BorderSide(color: UsrexoColors.orange.withValues(alpha: 0.5)),
                      backgroundColor: UsrexoColors.orangeSoft,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                    onPressed: () async {
                      final picked = await showLocationPickerSheet(
                        context,
                        title: 'Select pickup area',
                        allowAllCities: false,
                      );
                      if (picked == null || !mounted) return;
                      setState(() {
                        _locationCtrl.text = picked.label;
                        _city = picked.city.isNotEmpty ? picked.city : picked.label;
                        _lat = picked.lat;
                        _lng = picked.lng;
                      });
                    },
                    icon: const Icon(Icons.my_location_rounded, size: 16),
                    label: Text(
                      _lat != null ? 'Map pinned • Change location' : 'Search Google Maps / GPS',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                if (savedAddresses.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: savedAddresses.map((raw) {
                        final addr = raw as Map;
                        final label = addr['label']?.toString() ?? 'Saved';
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ActionChip(
                            avatar: const Icon(Icons.bookmark_outline_rounded, size: 14, color: UsrexoColors.navy),
                            label: Text('Use $label', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                            onPressed: () {
                              setState(() {
                                _locationCtrl.text = '${addr['line1']}, ${addr['city']}';
                                _city = addr['city']?.toString();
                                _lat = (addr['lat'] as num?)?.toDouble();
                                _lng = (addr['lng'] as num?)?.toDouble();
                              });
                            },
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                TextFormField(
                  controller: _locationCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Location / Neighbourhood *',
                    hintText: 'e.g. Sector 62, Noida',
                  ),
                  validator: (v) => (v == null || v.trim().length < 2) ? 'Enter a pickup location' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _instructionsCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Handover & Care Notes (Optional)',
                    hintText: 'e.g. Handle with care. Verify accessories at handover.',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 5. Ownership Declaration
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: UsrexoColors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: UsrexoColors.ivoryBorder),
              ),
              child: CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                activeColor: UsrexoColors.navy,
                value: _ownershipDeclared,
                onChanged: (v) => setState(() => _ownershipDeclared = v ?? false),
                title: const Text('Ownership Declaration', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: UsrexoColors.navy)),
                subtitle: const Text('I confirm I legally own this item and authorize it for rent on Usrexo.', style: TextStyle(fontSize: 11, color: Colors.black54)),
              ),
            ),

            if (!hasPayout) ...[
              const SizedBox(height: 10),
              Material(
                color: UsrexoColors.orangeSoft,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => context.push('/owner/earnings'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: UsrexoColors.orange.withValues(alpha: 0.45)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.account_balance_outlined, size: 18, color: UsrexoColors.orangeDeep),
                        SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            'No UPI or Bank Account linked yet. Add one so we can settle your rental payouts.',
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: UsrexoColors.navy),
                          ),
                        ),
                        SizedBox(width: 6),
                        Text(
                          'Add now',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: UsrexoColors.orangeDeep),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 16),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: UsrexoColors.navy,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              onPressed: _submitting ? null : _submit,
              child: Text(ctaLabel, style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
            if (!_isEdit) ...[
              const SizedBox(height: 8),
              const Text(
                'New listings are briefly reviewed by Usrexo before going live.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: Colors.black54),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
