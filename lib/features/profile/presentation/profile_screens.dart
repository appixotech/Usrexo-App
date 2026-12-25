import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../../core/config/legal_urls.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/data_sync.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/location_picker_sheet.dart';
import '../../auth/providers/auth_provider.dart';
import '../../home/data/home_repository.dart';
import '../../owner/data/owner_repository.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _deleting = false;

  Future<void> _confirmLogout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You will need to sign in again to manage bookings and messages.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: UsrexoColors.navy),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    DataSync.refreshAllOnLogout(ref);
    await ref.read(authProvider.notifier).logout();
  }

  Future<void> _confirmDeleteAccount() async {
    if (_deleting) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete account permanently?'),
        content: const Text(
          'Your personal profile, saved addresses, and active listings will be permanently removed or paused. '
          'Accounts with active bookings or pending payouts cannot be deleted until settled.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFBE123C)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete Account'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _deleting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(dioProvider).delete('/me');
      if (!mounted) return;
      DataSync.refreshAllOnLogout(ref);
      await ref.read(authProvider.notifier).logout();
      messenger.showSnackBar(const SnackBar(content: Text('Your account has been deleted.')));
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final isOwner = ref.watch(appModeProvider) == AppMode.owner;

    final name = mapVal(user, 'name')?.toString().trim().isNotEmpty == true
        ? mapVal(user, 'name').toString().trim()
        : 'Usrexo Member';
    final phone = mapVal(user, 'phone')?.toString().trim() ?? '';
    final email = mapVal(user, 'email')?.toString().trim() ?? '';
    final contactSubtitle = phone.isNotEmpty ? phone : email;
    final avatarUrl = mapVal(user, 'avatarUrl')?.toString().trim() ?? '';
    final hasAvatar = avatarUrl.startsWith('http');
    final reviewCount = (mapVal(user, 'reviewCount') as num?)?.toInt() ?? 0;
    final rating = (mapVal(user, 'rating') as num?) ?? 0;
    final kycStatus = mapVal(user, 'kycStatus')?.toString() ?? 'UNVERIFIED';

    return RefreshIndicator(
      onRefresh: () => ref.read(authProvider.notifier).refreshUser(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          // Navy Profile Header Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: UsrexoColors.navy,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: UsrexoColors.orange,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: hasAvatar
                          ? Image.network(
                              avatarUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Center(
                                child: Text(
                                  name.substring(0, 1).toUpperCase(),
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 20),
                                ),
                              ),
                            )
                          : Center(
                              child: Text(
                                name.substring(0, 1).toUpperCase(),
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 20),
                              ),
                            ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16.5),
                          ),
                          if (contactSubtitle.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              contactSubtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                          ],
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            children: [
                              if (reviewCount > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(999)),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.star_rounded, size: 12, color: UsrexoColors.orange),
                                      const SizedBox(width: 3),
                                      Text(
                                        '${rating.toStringAsFixed(1)} ($reviewCount)',
                                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                                      ),
                                    ],
                                  ),
                                ),
                              if (kycStatus == 'VERIFIED')
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(color: const Color(0xFF059669), borderRadius: BorderRadius.circular(999)),
                                  child: const Text(
                                    'Verified',
                                    style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Edit Profile',
                      style: IconButton.styleFrom(backgroundColor: Colors.white12, foregroundColor: Colors.white),
                      onPressed: () => context.push('/profile/edit'),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: !isOwner ? Colors.white : Colors.white12,
                          foregroundColor: !isOwner ? UsrexoColors.navy : Colors.white70,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        onPressed: () {
                          ref.read(appModeProvider.notifier).state = AppMode.renter;
                          ref.read(selectedTabProvider.notifier).state = 0;
                        },
                        child: const Text('Renter Mode', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isOwner ? UsrexoColors.orange : Colors.white12,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        onPressed: () {
                          ref.read(appModeProvider.notifier).state = AppMode.owner;
                          ref.read(selectedTabProvider.notifier).state = 0;
                        },
                        child: const Text('Owner Mode', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),
          const _SectionLabel('ACCOUNT'),
          _MenuGroup(
            children: [
              _MenuTile(icon: Icons.person_outline_rounded, title: 'Edit Profile', subtitle: 'Name, phone number & photo', onTap: () => context.push('/profile/edit')),
              const Divider(height: 1, color: UsrexoColors.ivoryBorder),
              _MenuTile(icon: Icons.location_on_outlined, title: 'Saved Addresses', subtitle: 'Manage pickup & delivery locations', onTap: () => context.push('/profile/addresses')),
            ],
          ),

          const SizedBox(height: 16),
          _SectionLabel(isOwner ? 'OWNER & ACTIVITY' : 'PAYMENTS & ACTIVITY'),
          _MenuGroup(
            children: [
              if (isOwner) ...[
                _MenuTile(
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'Earnings & Payouts',
                  subtitle: 'Track net income & settlement status',
                  accentColor: UsrexoColors.orangeDeep,
                  onTap: () => context.push('/owner/earnings'),
                ),
                const Divider(height: 1, color: UsrexoColors.ivoryBorder),
              ],
              _MenuTile(icon: Icons.credit_card_rounded, title: 'Payment History', subtitle: 'Your rental payments & deposits', onTap: () => context.push('/profile/payments')),
              const Divider(height: 1, color: UsrexoColors.ivoryBorder),
              _MenuTile(icon: Icons.star_outline_rounded, title: 'My Reviews', onTap: () => context.push('/profile/reviews')),
            ],
          ),

          const SizedBox(height: 16),
          const _SectionLabel('SUPPORT & LEGAL'),
          _MenuGroup(
            children: [
              _MenuTile(icon: Icons.help_outline_rounded, title: 'Help & Support', onTap: () => context.push('/profile/support')),
              const Divider(height: 1, color: UsrexoColors.ivoryBorder),
              _MenuTile(icon: Icons.shield_outlined, title: 'Policies & Terms', onTap: () => context.push('/profile/policies')),
            ],
          ),

          const SizedBox(height: 18),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: UsrexoColors.navy,
              side: const BorderSide(color: UsrexoColors.ivoryBorder),
              backgroundColor: UsrexoColors.white,
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
            onPressed: _deleting ? null : _confirmLogout,
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Log out', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFBE123C)),
            onPressed: _deleting ? null : _confirmDeleteAccount,
            icon: _deleting
                ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFBE123C)))
                : const Icon(Icons.delete_forever_outlined, size: 18),
            label: Text(
              _deleting ? 'Deleting account...' : 'Delete Account',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
            ),
          ),
          const SizedBox(height: 6),
          const Center(
            child: Text(
              'Usrexo v1.0.0',
              style: TextStyle(fontSize: 11, color: Colors.black38, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 7),
      child: Text(
        text,
        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.black45, letterSpacing: 0.7),
      ),
    );
  }
}

class _MenuGroup extends StatelessWidget {
  final List<Widget> children;
  const _MenuGroup({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: UsrexoColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: UsrexoColors.ivoryBorder),
      ),
      child: Column(children: children),
    );
  }
}

class _MenuTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? accentColor;
  final VoidCallback onTap;

  const _MenuTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: accentColor ?? UsrexoColors.navy, size: 22),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: UsrexoColors.navy)),
      subtitle: subtitle != null
          ? Text(subtitle!, style: const TextStyle(fontSize: 11, color: Colors.black54))
          : null,
      trailing: const Icon(Icons.chevron_right_rounded, color: Colors.black38),
      onTap: onTap,
    );
  }
}

// ---- EDIT PROFILE ----

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _locationCtrl;
  String? _avatarUrl;
  bool _avatarChanged = false;
  bool _uploadingAvatar = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authProvider).user;
    _nameCtrl = TextEditingController(text: mapVal(user, 'name')?.toString() ?? '');
    _phoneCtrl = TextEditingController(text: mapVal(user, 'phone')?.toString() ?? '');
    _locationCtrl = TextEditingController(text: mapVal(user, 'location')?.toString() ?? '');
    _avatarUrl = mapVal(user, 'avatarUrl')?.toString();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _locationCtrl.dispose();
    super.dispose();
  }

  Future<void> _showAvatarSheet() async {
    if (_uploadingAvatar) return;
    final hasPhoto = _avatarUrl != null && _avatarUrl!.startsWith('http');
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: UsrexoColors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined, color: UsrexoColors.navy),
                title: const Text('Take Photo', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                onTap: () => Navigator.pop(ctx, 'camera'),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined, color: UsrexoColors.navy),
                title: const Text('Choose from Gallery', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                onTap: () => Navigator.pop(ctx, 'gallery'),
              ),
              if (hasPhoto)
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded, color: Color(0xFFBE123C)),
                  title: const Text('Remove Photo', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: Color(0xFFBE123C))),
                  onTap: () => Navigator.pop(ctx, 'remove'),
                ),
            ],
          ),
        ),
      ),
    );
    if (action == null || !mounted) return;
    if (action == 'remove') {
      setState(() {
        _avatarUrl = null;
        _avatarChanged = true;
      });
      return;
    }

    final file = await _picker.pickImage(
      source: action == 'camera' ? ImageSource.camera : ImageSource.gallery,
      imageQuality: 80,
    );
    if (file == null || !mounted) return;
    setState(() => _uploadingAvatar = true);
    try {
      final url = await ref.read(ownerRepositoryProvider).uploadImage(file, folder: 'avatars');
      if (mounted) {
        setState(() {
          _avatarUrl = url;
          _avatarChanged = true;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final phone = _phoneCtrl.text.trim();
      final location = _locationCtrl.text.trim();
      await ref.read(dioProvider).patch('/me', data: {
        'name': _nameCtrl.text.trim(),
        if (phone.isNotEmpty) 'phone': phone,
        if (location.isNotEmpty) 'location': location,
        if (_avatarChanged) 'avatarUrl': _avatarUrl,
      });
      await ref.read(authProvider.notifier).refreshUser();
      if (!mounted) return;
      messenger.showSnackBar(const SnackBar(content: Text('Profile updated!')));
      context.pop();
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = mapVal(ref.watch(authProvider).user, 'email')?.toString() ?? '';
    final hasAvatar = _avatarUrl != null && _avatarUrl!.startsWith('http');
    final initial = _nameCtrl.text.trim().isNotEmpty ? _nameCtrl.text.trim().substring(0, 1).toUpperCase() : 'U';

    return Scaffold(
      backgroundColor: UsrexoColors.ivory,
      appBar: AppBar(
        backgroundColor: UsrexoColors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text('Edit Profile', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: UsrexoColors.navy)),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: InkWell(
                onTap: _uploadingAvatar ? null : _showAvatarSheet,
                borderRadius: BorderRadius.circular(999),
                child: Stack(
                  children: [
                    Container(
                      width: 88,
                      height: 88,
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: UsrexoColors.navy),
                      clipBehavior: Clip.antiAlias,
                      child: hasAvatar
                          ? Image.network(
                              _avatarUrl!,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Center(
                                child: Text(initial, style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800)),
                              ),
                            )
                          : Center(
                              child: Text(initial, style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800)),
                            ),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: UsrexoColors.orange,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: _uploadingAvatar
                            ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.camera_alt_rounded, size: 15, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: UsrexoColors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: UsrexoColors.ivoryBorder),
              ),
              child: Column(
                children: [
                  TextFormField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(labelText: 'Full Name *'),
                    validator: (v) => (v == null || v.trim().length < 2) ? 'Enter at least 2 characters' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Mobile Number',
                      hintText: '+91 98765 43210',
                      helperText: 'Used for handover & return coordination',
                    ),
                    validator: (v) {
                      final trimmed = v?.trim() ?? '';
                      if (trimmed.isEmpty) return null;
                      return RegExp(r'^[+\d\s-]{10,16}$').hasMatch(trimmed) ? null : 'Enter a valid mobile number';
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _locationCtrl,
                    decoration: const InputDecoration(labelText: 'Neighbourhood / City', hintText: 'e.g. Indiranagar, Bengaluru'),
                  ),
                  if (email.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: email,
                      enabled: false,
                      decoration: const InputDecoration(labelText: 'Email (Linked Account)'),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: UsrexoColors.orange, padding: const EdgeInsets.symmetric(vertical: 15)),
              onPressed: (_saving || _uploadingAvatar) ? null : _save,
              child: Text(_saving ? 'Saving...' : 'Save Profile', style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ),
    );
  }
}

// ---- SAVED ADDRESSES ----

class SavedAddressesScreen extends ConsumerStatefulWidget {
  const SavedAddressesScreen({super.key});

  @override
  ConsumerState<SavedAddressesScreen> createState() => _SavedAddressesScreenState();
}

class _SavedAddressesScreenState extends ConsumerState<SavedAddressesScreen> {
  final _formKey = GlobalKey<FormState>();
  final _labelCtrl = TextEditingController(text: 'Home');
  final _line1Ctrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  double? _lat;
  double? _lng;
  bool _saving = false;
  final Set<String> _deletingIds = {};

  static const _labelPresets = ['Home', 'Work', 'Other'];

  Future<void> _pickAddressFromMap() async {
    final picked = await showLocationPickerSheet(
      context,
      title: 'Search address or use GPS',
      allowAllCities: false,
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (_line1Ctrl.text.trim().isEmpty) {
        _line1Ctrl.text = picked.formattedAddress.isNotEmpty
            ? picked.formattedAddress.replaceFirst(RegExp(r',?\s*India$', caseSensitive: false), '')
            : picked.label;
      }
      if (picked.city.isNotEmpty) _cityCtrl.text = picked.city;
      if (picked.pincode.isNotEmpty) _pinCtrl.text = picked.pincode;
      _lat = picked.lat;
      _lng = picked.lng;
    });
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _line1Ctrl.dispose();
    _cityCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveAddress() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(dioProvider).post('/me/addresses', data: {
        'label': _labelCtrl.text.trim(),
        'line1': _line1Ctrl.text.trim(),
        'city': _cityCtrl.text.trim(),
        'pincode': _pinCtrl.text.trim(),
        if (_lat != null) 'lat': _lat,
        if (_lng != null) 'lng': _lng,
      });
      await ref.read(authProvider.notifier).refreshUser();
      if (!mounted) return;
      _line1Ctrl.clear();
      _cityCtrl.clear();
      _pinCtrl.clear();
      _lat = null;
      _lng = null;
      messenger.showSnackBar(const SnackBar(content: Text('Address saved!')));
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deleteAddress(Map<String, dynamic> addr) async {
    final id = addr['id'].toString();
    if (_deletingIds.contains(id)) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove address?'),
        content: Text('Delete "${addr['label'] ?? 'Address'}" from your saved addresses?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFBE123C)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _deletingIds.add(id));
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(dioProvider).delete('/me/addresses/$id');
      await ref.read(authProvider.notifier).refreshUser();
      if (!mounted) return;
      messenger.showSnackBar(const SnackBar(content: Text('Address removed.')));
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _deletingIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final addresses = (mapVal(ref.watch(authProvider).user, 'addresses') as List?) ?? [];

    return Scaffold(
      backgroundColor: UsrexoColors.ivory,
      appBar: AppBar(
        backgroundColor: UsrexoColors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text('Saved Addresses', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: UsrexoColors.navy)),
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.read(authProvider.notifier).refreshUser(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (addresses.isEmpty)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                decoration: BoxDecoration(
                  color: UsrexoColors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: UsrexoColors.ivoryBorder),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.location_off_outlined, size: 28, color: Colors.black38),
                    SizedBox(height: 8),
                    Text('No saved addresses yet', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: UsrexoColors.navy)),
                    SizedBox(height: 2),
                    Text('Add your pickup or delivery address below.', style: TextStyle(fontSize: 11.5, color: Colors.black54)),
                  ],
                ),
              )
            else
              ...addresses.map((a) {
                final addr = a as Map<String, dynamic>;
                final id = addr['id'].toString();
                final isBusy = _deletingIds.contains(id);
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: UsrexoColors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: UsrexoColors.ivoryBorder),
                  ),
                  child: ListTile(
                    leading: const CircleAvatar(
                      radius: 18,
                      backgroundColor: UsrexoColors.navySoft,
                      child: Icon(Icons.location_on_outlined, size: 18, color: UsrexoColors.navy),
                    ),
                    title: Text(addr['label']?.toString() ?? 'Address', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: UsrexoColors.navy)),
                    subtitle: Text('${addr['line1']}, ${addr['city']} - ${addr['pincode']}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                    trailing: IconButton(
                      icon: isBusy
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.delete_outline_rounded, color: Color(0xFFBE123C)),
                      onPressed: isBusy ? null : () => _deleteAddress(addr),
                    ),
                  ),
                );
              }),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: UsrexoColors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: UsrexoColors.ivoryBorder),
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Add New Address', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: UsrexoColors.navy)),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: UsrexoColors.orangeDeep,
                        side: BorderSide(color: UsrexoColors.orange.withValues(alpha: 0.5)),
                        backgroundColor: UsrexoColors.orangeSoft,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                      ),
                      onPressed: _saving ? null : _pickAddressFromMap,
                      icon: const Icon(Icons.my_location_rounded, size: 17),
                      label: Text(
                        _lat != null ? 'Location pinned • Tap to change' : 'Search via Google Maps / Use GPS',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: _labelPresets
                          .map((preset) => ChoiceChip(
                                label: Text(preset, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                                selected: _labelCtrl.text.trim() == preset,
                                onSelected: (_) => setState(() => _labelCtrl.text = preset),
                              ))
                          .toList(),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _labelCtrl,
                      decoration: const InputDecoration(labelText: 'Label *'),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a label' : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _line1Ctrl,
                      decoration: const InputDecoration(labelText: 'Flat / Street / Area *', hintText: 'e.g. Tower B, Flat 904, MG Road'),
                      validator: (v) => (v == null || v.trim().length < 5) ? 'Enter a full street address' : null,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _cityCtrl,
                            decoration: const InputDecoration(labelText: 'City *', hintText: 'e.g. Bengaluru'),
                            validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            controller: _pinCtrl,
                            keyboardType: TextInputType.number,
                            maxLength: 6,
                            decoration: const InputDecoration(labelText: 'PIN Code *', counterText: ''),
                            validator: (v) {
                              final t = v?.trim() ?? '';
                              return RegExp(r'^\d{6}$').hasMatch(t) ? null : '6-digit PIN';
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: UsrexoColors.navy, padding: const EdgeInsets.symmetric(vertical: 14)),
                      onPressed: _saving ? null : _saveAddress,
                      child: Text(_saving ? 'Saving...' : 'Save Address', style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---- PAYMENT HISTORY ----

final myPaymentsProvider = FutureProvider<List<dynamic>>((ref) async {
  final res = await ref.watch(dioProvider).get('/payments');
  return List<dynamic>.from(res.data);
});

class PaymentHistoryScreen extends ConsumerStatefulWidget {
  const PaymentHistoryScreen({super.key});

  @override
  ConsumerState<PaymentHistoryScreen> createState() => _PaymentHistoryScreenState();
}

class _PaymentHistoryScreenState extends ConsumerState<PaymentHistoryScreen> {
  String _filter = 'all'; // all | held | refunded

  bool _matchesFilter(String depositStatus) {
    return switch (_filter) {
      'held' => depositStatus == 'HELD',
      'refunded' => depositStatus == 'REFUNDED',
      _ => true,
    };
  }

  Widget _depositPill(String status) {
    final (bg, fg, label) = switch (status) {
      'REFUNDED' => (const Color(0xFFECFDF5), const Color(0xFF065F46), 'Deposit Refunded'),
      'DEDUCTED' || 'FORFEITED' => (const Color(0xFFFFF1F2), const Color(0xFFBE123C), 'Deposit Adjusted'),
      'RELEASED' => (const Color(0xFFECFDF5), const Color(0xFF065F46), 'Deposit Released'),
      _ => (const Color(0xFFFFFBEB), const Color(0xFF92400E), 'Deposit Held'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(label, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: fg)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(myPaymentsProvider);
    final dateFmt = DateFormat('d MMM yyyy');

    return Scaffold(
      backgroundColor: UsrexoColors.ivory,
      appBar: AppBar(
        backgroundColor: UsrexoColors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text('Payment History', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: UsrexoColors.navy)),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator(color: UsrexoColors.navy)),
        error: (_, __) => EmptyStateCard(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load payments',
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(myPaymentsProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return RefreshIndicator(
              onRefresh: () => ref.refresh(myPaymentsProvider.future),
              child: ListView(
                children: const [
                  SizedBox(height: 60),
                  EmptyStateCard(
                    icon: Icons.credit_card_off_rounded,
                    title: 'No payments yet',
                    subtitle: 'Payments you make for rentals and refundable deposits will appear here.',
                  ),
                ],
              ),
            );
          }

          final totalSpent = items.fold<num>(0, (s, p) => s + ((p as Map)['totalAmount'] as num? ?? 0));
          final heldDeposit = items
              .where((p) => (p as Map)['depositStatus'] == 'HELD')
              .fold<num>(0, (s, p) => s + ((p as Map)['depositAmount'] as num? ?? 0));
          final refundedDeposit = items
              .where((p) => ['REFUNDED', 'RELEASED'].contains((p as Map)['depositStatus']))
              .fold<num>(0, (s, p) => s + ((p as Map)['depositAmount'] as num? ?? 0));
          final heldCount = items.where((p) => (p as Map)['depositStatus'] == 'HELD').length;
          final refundedCount = items.where((p) => ['REFUNDED', 'RELEASED'].contains((p as Map)['depositStatus'])).length;
          final filtered = items
              .where((p) => _matchesFilter((p as Map)['depositStatus']?.toString() ?? 'HELD'))
              .toList();

          return RefreshIndicator(
            onRefresh: () => ref.refresh(myPaymentsProvider.future),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Summary Strip
                Row(
                  children: [
                    _PaymentStatBox(label: 'Total Paid', value: formatINR(totalSpent), color: UsrexoColors.navy),
                    const SizedBox(width: 8),
                    _PaymentStatBox(label: 'Deposits Held', value: formatINR(heldDeposit), color: const Color(0xFFB45309)),
                    const SizedBox(width: 8),
                    _PaymentStatBox(label: 'Refunded', value: formatINR(refundedDeposit), color: const Color(0xFF065F46)),
                  ],
                ),
                const SizedBox(height: 12),

                // Filter Pills
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _PayFilterChip(label: 'All (${items.length})', selected: _filter == 'all', onTap: () => setState(() => _filter = 'all')),
                      const SizedBox(width: 8),
                      _PayFilterChip(label: 'Held ($heldCount)', selected: _filter == 'held', onTap: () => setState(() => _filter = 'held')),
                      const SizedBox(width: 8),
                      _PayFilterChip(label: 'Refunded ($refundedCount)', selected: _filter == 'refunded', onTap: () => setState(() => _filter = 'refunded')),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                if (filtered.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 32),
                    child: EmptyStateCard(
                      icon: Icons.filter_list_off_rounded,
                      title: 'No matching payments',
                      subtitle: 'Try switching back to All to see your full history.',
                    ),
                  )
                else
                  ...filtered.map((raw) {
                    final p = raw as Map<String, dynamic>;
                    final bookingId = p['bookingId']?.toString();
                    final prodName = mapVal(mapVal(p['booking'], 'product'), 'name')?.toString();
                    final code = mapVal(p['booking'], 'code')?.toString() ?? '';
                    final refId = p['gatewayRef']?.toString() ?? '';
                    final dt = DateTime.tryParse(p['createdAt']?.toString() ?? '')?.toLocal();
                    final method = (p['method']?.toString() ?? '').replaceAll('_', ' ');
                    final depositStatus = p['depositStatus']?.toString() ?? 'HELD';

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
                                      prodName ?? (code.isNotEmpty ? code : refId),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: UsrexoColors.navy),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    formatINR(p['totalAmount'] as num?),
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: UsrexoColors.navy),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                [if (code.isNotEmpty) code, if (dt != null) dateFmt.format(dt), if (method.isNotEmpty) method].join(' • '),
                                style: const TextStyle(fontSize: 11, color: Colors.black54),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Rental ${formatINR(p['rentalAmount'] as num?)} + Dep ${formatINR(p['depositAmount'] as num?)}',
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.black54),
                                    ),
                                  ),
                                  _depositPill(depositStatus),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  if (refId.isNotEmpty)
                                    Expanded(
                                      child: Text(
                                        'Ref: $refId',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 10, color: Colors.black38, fontFamily: 'monospace'),
                                      ),
                                    )
                                  else
                                    const Spacer(),
                                  StatusBadge(status: p['status']?.toString() ?? 'PAID'),
                                ],
                              ),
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
      ),
    );
  }
}

class _PaymentStatBox extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _PaymentStatBox({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
        decoration: BoxDecoration(
          color: UsrexoColors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: UsrexoColors.ivoryBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.black54)),
            const SizedBox(height: 3),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: color),
            ),
          ],
        ),
      ),
    );
  }
}

class _PayFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _PayFilterChip({required this.label, required this.selected, required this.onTap});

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

// ---- HELP & SUPPORT ----

final myReportsProvider = FutureProvider<List<dynamic>>((ref) async {
  final res = await ref.watch(dioProvider).get('/reports/me');
  return List<dynamic>.from(res.data);
});

class HelpSupportScreen extends ConsumerStatefulWidget {
  const HelpSupportScreen({super.key});

  @override
  ConsumerState<HelpSupportScreen> createState() => _HelpSupportScreenState();
}

class _HelpSupportScreenState extends ConsumerState<HelpSupportScreen> {
  final _descCtrl = TextEditingController();
  String _subject = 'Payment / Deposit Refund Query';
  bool _submitting = false;

  static const _faqs = <(String q, String a)>[
    (
      'When is my security deposit refunded?',
      'Deposits are held separately and released after the owner confirms the 4-digit Return OTP and item condition.',
    ),
    (
      'Why does my payout show Pending for 24h?',
      'Completed rental payouts stay in a 24-hour cooling window to protect both renters and owners before settlement.',
    ),
    (
      'How do Handover & Return OTPs work?',
      'Share your Handover OTP when picking up the item, and the owner verifies the Return OTP when you hand it back.',
    ),
    (
      'How do cancellations work?',
      'Free cancellation is available before the rental start window shown in Policies & Terms. Refunds depend on booking status.',
    ),
  ];

  @override
  void dispose() {
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _copyText(String label, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label copied: $value')),
    );
  }

  Future<void> _submitTicket() async {
    if (_submitting) return;
    final desc = _descCtrl.text.trim();
    if (desc.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please share at least 10 characters so we can help you faster.')),
      );
      return;
    }
    setState(() => _submitting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(dioProvider).post('/reports', data: {
        'targetType': 'USER',
        'targetId': 'support',
        'targetLabel': _subject,
        'reason': _subject,
        'description': desc,
      });
      if (!mounted) return;
      _descCtrl.clear();
      ref.invalidate(myReportsProvider);
      messenger.showSnackBar(const SnackBar(content: Text('Support ticket submitted to Usrexo Admin.')));
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = (mapVal(ref.watch(homeDataProvider).valueOrNull, 'settings') as Map?) ?? {};
    final email = settings['supportEmail']?.toString().trim() ?? '';
    final phone = settings['supportPhone']?.toString().trim() ?? '';
    final reportsAsync = ref.watch(myReportsProvider);
    final dateFmt = DateFormat('d MMM yyyy');

    return Scaffold(
      backgroundColor: UsrexoColors.ivory,
      appBar: AppBar(
        backgroundColor: UsrexoColors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text('Help & Support', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: UsrexoColors.navy)),
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(myReportsProvider.future),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Contact card with tap-to-copy email & phone
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: UsrexoColors.navy, borderRadius: BorderRadius.circular(18)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Usrexo Care Desk', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 4),
                  Text(
                    (email.isEmpty && phone.isEmpty)
                        ? 'Submit a ticket below and our team will respond shortly.'
                        : 'Tap below to copy contact details, or submit a ticket directly.',
                    style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                  ),
                  if (email.isNotEmpty || phone.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (email.isNotEmpty)
                          InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: () => _copyText('Email', email),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(999)),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.email_outlined, size: 14, color: UsrexoColors.orange),
                                  const SizedBox(width: 6),
                                  Text(email, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
                                  const SizedBox(width: 5),
                                  const Icon(Icons.copy_rounded, size: 12, color: Colors.white60),
                                ],
                              ),
                            ),
                          ),
                        if (phone.isNotEmpty)
                          InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: () => _copyText('Phone', phone),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(999)),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.phone_outlined, size: 14, color: UsrexoColors.orange),
                                  const SizedBox(width: 6),
                                  Text(phone, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
                                  const SizedBox(width: 5),
                                  const Icon(Icons.copy_rounded, size: 12, color: Colors.white60),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 16),
            const _SectionLabel('QUICK FAQS'),
            Container(
              decoration: BoxDecoration(
                color: UsrexoColors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: UsrexoColors.ivoryBorder),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (int i = 0; i < _faqs.length; i++) ...[
                    if (i > 0) const Divider(height: 1, color: UsrexoColors.ivoryBorder),
                    Theme(
                      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
                        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                        title: Text(
                          _faqs[i].$1,
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: UsrexoColors.navy),
                        ),
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              _faqs[i].$2,
                              style: const TextStyle(fontSize: 12, color: Colors.black54, height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 16),
            const _SectionLabel('SUBMIT A TICKET'),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: UsrexoColors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: UsrexoColors.ivoryBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: _subject,
                    decoration: const InputDecoration(labelText: 'Topic'),
                    items: const [
                      DropdownMenuItem(value: 'Payment / Deposit Refund Query', child: Text('Payment / Deposit Refund Query')),
                      DropdownMenuItem(value: 'Handover or Return OTP issue', child: Text('Handover or Return OTP issue')),
                      DropdownMenuItem(value: 'Report a suspicious user', child: Text('Report a suspicious user')),
                      DropdownMenuItem(value: 'Account or listing help', child: Text('Account or listing help')),
                    ],
                    onChanged: (v) => setState(() => _subject = v ?? _subject),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _descCtrl,
                    maxLines: 4,
                    decoration: const InputDecoration(hintText: 'Share booking code or details...'),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: UsrexoColors.orange, padding: const EdgeInsets.symmetric(vertical: 14)),
                    onPressed: _submitting ? null : _submitTicket,
                    child: Text(_submitting ? 'Submitting...' : 'Submit Support Ticket', style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),
            const _SectionLabel('MY TICKETS'),
            reportsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2, color: UsrexoColors.navy)),
              ),
              error: (_, __) => EmptyStateCard(
                icon: Icons.cloud_off_rounded,
                title: 'Could not load tickets',
                actionLabel: 'Retry',
                onAction: () => ref.invalidate(myReportsProvider),
              ),
              data: (tickets) {
                if (tickets.isEmpty) {
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: UsrexoColors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: UsrexoColors.ivoryBorder),
                    ),
                    child: const Text(
                      'No support tickets submitted yet.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Colors.black45, fontWeight: FontWeight.w600),
                    ),
                  );
                }

                return Column(
                  children: tickets.map((raw) {
                    final t = raw as Map<String, dynamic>;
                    final dt = DateTime.tryParse(t['createdAt']?.toString() ?? '')?.toLocal();
                    final note = t['resolutionNote']?.toString().trim() ?? '';

                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: UsrexoColors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: UsrexoColors.ivoryBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                t['code']?.toString() ?? 'TICKET',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.black54),
                              ),
                              if (dt != null) ...[
                                const Text(' • ', style: TextStyle(fontSize: 11, color: Colors.black38)),
                                Text(dateFmt.format(dt), style: const TextStyle(fontSize: 11, color: Colors.black45)),
                              ],
                              const Spacer(),
                              StatusBadge(status: t['status']?.toString() ?? 'OPEN'),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            t['reason']?.toString() ?? t['targetLabel']?.toString() ?? 'Support Ticket',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: UsrexoColors.navy),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            t['description']?.toString() ?? '',
                            style: const TextStyle(fontSize: 12, color: Colors.black54, height: 1.35),
                          ),
                          if (note.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(9),
                              decoration: BoxDecoration(
                                color: const Color(0xFFECFDF5),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                'Admin reply: $note',
                                style: const TextStyle(fontSize: 11.5, color: Color(0xFF065F46), fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  }).toList(),
                );
              },
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

// ---- POLICIES ----

class PoliciesScreen extends ConsumerWidget {
  const PoliciesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = (mapVal(ref.watch(homeDataProvider).valueOrNull, 'settings') as Map?) ?? {};
    final sections = <(String title, String summary, String url, IconData icon)>[
      (
        'Terms & Conditions',
        s['termsSummary']?.toString() ?? 'Handover & return require 4-digit OTP and condition photos.',
        LegalUrls.terms,
        Icons.description_outlined,
      ),
      (
        'Privacy Policy',
        s['privacySummary']?.toString() ?? 'Usrexo never stores raw Aadhaar documents or payment card numbers.',
        LegalUrls.privacy,
        Icons.privacy_tip_outlined,
      ),
      (
        'Cancellation & Refund Policy',
        s['cancellationPolicy']?.toString() ?? 'Free cancellation up to 24 hours before rental start.',
        LegalUrls.refundPolicy,
        Icons.currency_rupee_rounded,
      ),
      (
        'Security Deposit Policy',
        s['depositPolicy']?.toString() ?? 'Security deposits are tracked separately and refunded after Return OTP confirmation.',
        LegalUrls.refundPolicy,
        Icons.verified_user_outlined,
      ),
      (
        'Account Deletion Guide',
        'How to permanently delete your account and personal data from Usrexo.',
        LegalUrls.deleteAccount,
        Icons.person_remove_outlined,
      ),
      (
        'Contact & Grievance Officer',
        'Reach our support desk for bookings, payments, refunds, or privacy requests.',
        LegalUrls.contact,
        Icons.support_agent_outlined,
      ),
    ];

    return Scaffold(
      backgroundColor: UsrexoColors.ivory,
      appBar: AppBar(
        backgroundColor: UsrexoColors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text('Policies & Terms', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: UsrexoColors.navy)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ...sections.map(
            (sec) => Container(
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: UsrexoColors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: UsrexoColors.ivoryBorder),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => openLegalUrl(context, sec.$3),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(sec.$4, size: 18, color: UsrexoColors.navy),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              sec.$1,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: UsrexoColors.navy),
                            ),
                          ),
                          const Icon(Icons.open_in_new_rounded, size: 16, color: UsrexoColors.orangeDeep),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        sec.$2,
                        style: const TextStyle(fontSize: 12, height: 1.45, color: Colors.black54),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Read full policy',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: UsrexoColors.orangeDeep),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          const Center(
            child: Text(
              'Last updated: December 25, 2026',
              style: TextStyle(fontSize: 11, color: Colors.black38, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

// ---- MY REVIEWS ----

final myReviewsProvider = FutureProvider<List<dynamic>>((ref) async {
  final res = await ref.watch(dioProvider).get('/reviews/me');
  return List<dynamic>.from(res.data);
});

class MyReviewsScreen extends ConsumerStatefulWidget {
  const MyReviewsScreen({super.key});

  @override
  ConsumerState<MyReviewsScreen> createState() => _MyReviewsScreenState();
}

class _MyReviewsScreenState extends ConsumerState<MyReviewsScreen> {
  String _filter = 'all'; // all | received | given

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(myReviewsProvider);
    final myId = mapVal(ref.watch(authProvider).user, 'id')?.toString();
    final dateFmt = DateFormat('d MMM yyyy');

    return Scaffold(
      backgroundColor: UsrexoColors.ivory,
      appBar: AppBar(
        backgroundColor: UsrexoColors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text('My Reviews', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: UsrexoColors.navy)),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator(color: UsrexoColors.navy)),
        error: (_, __) => EmptyStateCard(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load reviews',
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(myReviewsProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return RefreshIndicator(
              onRefresh: () => ref.refresh(myReviewsProvider.future),
              child: ListView(
                children: const [
                  SizedBox(height: 60),
                  EmptyStateCard(
                    icon: Icons.star_outline_rounded,
                    title: 'No reviews yet',
                    subtitle: 'Reviews from completed rentals will appear here.',
                  ),
                ],
              ),
            );
          }

          bool isGiven(Map r) => myId != null && r['reviewerId']?.toString() == myId;
          final received = items.where((r) => !isGiven(r as Map)).toList();
          final given = items.where((r) => isGiven(r as Map)).toList();
          final avgReceived = received.isEmpty
              ? 0.0
              : received.fold<double>(0, (s, r) => s + ((r as Map)['rating'] as num? ?? 0).toDouble()) / received.length;

          final filtered = switch (_filter) {
            'received' => received,
            'given' => given,
            _ => items,
          };

          return RefreshIndicator(
            onRefresh: () => ref.refresh(myReviewsProvider.future),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Summary Card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: UsrexoColors.navy,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(14)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.star_rounded, color: UsrexoColors.orange, size: 22),
                            const SizedBox(width: 5),
                            Text(
                              received.isEmpty ? 'New' : avgReceived.toStringAsFixed(1),
                              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Average Rating',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${received.length} received • ${given.length} written by you',
                              style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Filter Pills
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _PayFilterChip(label: 'All (${items.length})', selected: _filter == 'all', onTap: () => setState(() => _filter = 'all')),
                      const SizedBox(width: 8),
                      _PayFilterChip(label: 'Received (${received.length})', selected: _filter == 'received', onTap: () => setState(() => _filter = 'received')),
                      const SizedBox(width: 8),
                      _PayFilterChip(label: 'Given (${given.length})', selected: _filter == 'given', onTap: () => setState(() => _filter = 'given')),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                if (filtered.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 28),
                    child: EmptyStateCard(
                      icon: Icons.filter_list_off_rounded,
                      title: 'No reviews in this tab',
                      subtitle: 'Switch back to All to view every review.',
                    ),
                  )
                else
                  ...filtered.map((raw) {
                    final r = raw as Map<String, dynamic>;
                    final wroteIt = isGiven(r);
                    final product = r['product'] as Map?;
                    final productId = product?['id']?.toString();
                    final prodImgs = (product?['images'] as List?) ?? [];
                    final thumb = prodImgs.isNotEmpty ? (prodImgs.first as Map)['url']?.toString() : null;
                    final dt = DateTime.tryParse(r['createdAt']?.toString() ?? '')?.toLocal();
                    final reviewerName = mapVal(r['reviewer'], 'name')?.toString() ?? 'Member';
                    final targetName = mapVal(r['targetUser'], 'name')?.toString() ?? 'owner';
                    final byline = wroteIt ? 'You reviewed $targetName' : 'By $reviewerName';

                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: UsrexoColors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: UsrexoColors.ivoryBorder),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: (productId != null && productId.isNotEmpty)
                            ? () => context.push('/products/$productId')
                            : null,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  UsrexoImage(url: thumb, width: 42, height: 42, borderRadius: 10),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          product?['name']?.toString() ?? 'Item',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: UsrexoColors.navy),
                                        ),
                                        const SizedBox(height: 3),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                          decoration: BoxDecoration(
                                            color: wroteIt ? UsrexoColors.navySoft : const Color(0xFFECFDF5),
                                            borderRadius: BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            wroteIt ? 'GIVEN' : 'RECEIVED',
                                            style: TextStyle(
                                              fontSize: 8.5,
                                              fontWeight: FontWeight.w800,
                                              color: wroteIt ? UsrexoColors.navy : const Color(0xFF065F46),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(color: UsrexoColors.orangeSoft, borderRadius: BorderRadius.circular(999)),
                                    child: Text(
                                      '★ ${r['rating']}.0',
                                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11, color: UsrexoColors.orangeDeep),
                                    ),
                                  ),
                                ],
                              ),
                              if ((r['comment']?.toString() ?? '').trim().isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text(r['comment'].toString(), style: const TextStyle(fontSize: 12.5, color: Colors.black87, height: 1.4)),
                              ],
                              const SizedBox(height: 6),
                              Text(
                                [byline, if (dt != null) dateFmt.format(dt)].join(' • '),
                                style: const TextStyle(fontSize: 11, color: Colors.black45, fontWeight: FontWeight.w600),
                              ),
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
      ),
    );
  }
}
