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

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: mapVal(e, 'name')?.toString() ?? '');
    _descCtrl = TextEditingController(text: mapVal(e, 'description')?.toString() ?? '');
    _hourlyCtrl = TextEditingController(text: mapVal(e, 'hourlyPrice')?.toString() ?? '');
    _dailyCtrl = TextEditingController(text: mapVal(e, 'dailyPrice')?.toString() ?? '800');
    _weeklyCtrl = TextEditingController(text: mapVal(e, 'weeklyPrice')?.toString() ?? '');
    _depositCtrl = TextEditingController(text: mapVal(e, 'securityDeposit')?.toString() ?? '2500');
    final activeLoc = ref.read(activeLocationProvider);
    _locationCtrl = TextEditingController(
      text: mapVal(e, 'location')?.toString() ?? (activeLoc == 'All cities' ? '' : activeLoc),
    );
    _instructionsCtrl = TextEditingController(text: mapVal(e, 'instructions')?.toString() ?? 'Handle with care. Verify accessories at handover.');
    _categoryId = mapVal(e, 'categoryId')?.toString();
    _condition = mapVal(e, 'condition')?.toString() ?? 'LIKE_NEW';
    _pickupMethod = mapVal(e, 'pickupMethod')?.toString() ?? 'OWNER_PICKUP';
    _minRentalDays = ((mapVal(e, 'minRentalDays') as num?)?.toInt() ?? 1).clamp(1, 365);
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
        SnackBar(content: Text(_isEdit ? 'Listing updated!' : 'Listing submitted for Admin approval!')),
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

    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Edit Listing' : 'Add Product for Rent')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Photos Section
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: UsrexoColors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: UsrexoColors.ivoryBorder)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Product Photos (${_imageUrls.length}/8)', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                      TextButton.icon(
                        onPressed: (_imageUrls.length >= 8 || _uploadingPhotos) ? null : _pickPhotos,
                        icon: _uploadingPhotos
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.add_a_photo_rounded, size: 16),
                        label: Text(_uploadingPhotos ? 'Uploading...' : 'Add'),
                      ),
                    ],
                  ),
                  const Text('Upload 3–8 clear photos via presigned cloud storage.', style: TextStyle(fontSize: 11, color: Colors.black54)),
                  if (_imageUrls.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _imageUrls
                          .asMap()
                          .entries
                          .map((entry) => Chip(
                                label: Text('Photo ${entry.key + 1}', style: const TextStyle(fontSize: 11)),
                                onDeleted: () => setState(() => _imageUrls.removeAt(entry.key)),
                              ))
                          .toList(),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),

            TextFormField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'Product Name *'),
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
                decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFDE68A))),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, size: 18, color: Color(0xFF92400E)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(mapVal(selectedCat, 'launchNote')?.toString() ?? 'Verification required before activation.', style: const TextStyle(fontSize: 11, color: Color(0xFF92400E))),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextFormField(
              controller: _descCtrl,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Description & Accessories *'),
              validator: (v) => (v == null || v.trim().length < 10) ? 'Add a helpful description (min 10 chars)' : null,
            ),
            const SizedBox(height: 12),
            // Pricing & Rental Rules Card (Daily-first standard)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: UsrexoColors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: UsrexoColors.ivoryBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Pricing & Rental Rules', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: UsrexoColors.navy)),
                  const SizedBox(height: 2),
                  const Text(
                    'Set your daily price as primary. Optional weekly discounts are applied automatically for 7+ day bookings.',
                    style: TextStyle(fontSize: 11, color: Colors.black54),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _dailyCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(labelText: 'Daily Price ₹ *'),
                          validator: (v) => (int.tryParse(v ?? '') ?? 0) < 50 ? 'Min ₹50' : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _depositCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Security Deposit ₹ *'),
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
            ),
            const SizedBox(height: 12),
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
            Builder(
              builder: (_) {
                final savedAddresses = (mapVal(ref.watch(authProvider).user, 'addresses') as List?) ?? [];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: UsrexoColors.orangeDeep,
                              side: BorderSide(color: UsrexoColors.orange.withValues(alpha: 0.5)),
                              backgroundColor: UsrexoColors.orangeSoft,
                              padding: const EdgeInsets.symmetric(vertical: 10),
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
                              _lat != null ? 'Map pinned • Change' : 'Search Google Maps / GPS',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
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
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _locationCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Location / Neighbourhood *',
                        helperText: 'Only your area & approximate distance are shown publicly before booking.',
                      ),
                      validator: (v) => (v == null || v.trim().length < 2) ? 'Enter a pickup location' : null,
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            TextFormField(controller: _instructionsCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Rental Instructions')),
            const SizedBox(height: 12),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              activeColor: UsrexoColors.navy,
              value: _ownershipDeclared,
              onChanged: (v) => setState(() => _ownershipDeclared = v ?? false),
              title: const Text('Ownership Declaration', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              subtitle: const Text('I confirm I legally own this item and authorize it for rent on Usrexo.', style: TextStyle(fontSize: 11)),
            ),
            Builder(
              builder: (_) {
                final u = ref.watch(authProvider).user;
                final method = mapVal(u, 'payoutMethod')?.toString() ?? '';
                final hasPayout = (method == 'UPI' &&
                        (mapVal(u, 'payoutUpiId')?.toString().trim().isNotEmpty ?? false)) ||
                    (method == 'BANK' &&
                        (mapVal(u, 'payoutAccountNumber')?.toString().trim().isNotEmpty ?? false));
                if (hasPayout) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Material(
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
                );
              },
            ),
            const SizedBox(height: 18),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: UsrexoColors.navy, padding: const EdgeInsets.symmetric(vertical: 16)),
              onPressed: _submitting ? null : _submit,
              child: Text(_submitting ? 'Submitting...' : (_isEdit ? 'Save Changes' : 'Publish Listing')),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
