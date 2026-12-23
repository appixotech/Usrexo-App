import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/providers/auth_provider.dart';
import '../../bookings/providers/bookings_provider.dart';
import '../../chat/presentation/chat_screens.dart';
import '../../home/data/home_repository.dart';
import '../../owner/providers/owner_provider.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final isOwner = ref.watch(appModeProvider) == AppMode.owner;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: UsrexoColors.navy, borderRadius: BorderRadius.circular(22)),
          child: Column(
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: UsrexoColors.orange,
                    child: Text(
                      (mapVal(user, 'name')?.toString() ?? 'U').substring(0, 1).toUpperCase(),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(mapVal(user, 'name')?.toString() ?? 'Usrexo Member', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                        Text(mapVal(user, 'phone')?.toString() ?? '', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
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
                      child: const Text('Renter Mode', style: TextStyle(fontSize: 12)),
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
                      child: const Text('Owner Mode', style: TextStyle(fontSize: 12)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          decoration: BoxDecoration(color: UsrexoColors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: UsrexoColors.ivoryBorder)),
          child: Column(
            children: [
              _MenuTile(icon: Icons.location_on_outlined, title: 'Saved Addresses', onTap: () => context.push('/profile/addresses')),
              const Divider(height: 1, color: UsrexoColors.ivoryBorder),
              _MenuTile(icon: Icons.credit_card_rounded, title: 'Payment History', onTap: () => context.push('/profile/payments')),
              const Divider(height: 1, color: UsrexoColors.ivoryBorder),
              _MenuTile(icon: Icons.star_outline_rounded, title: 'My Reviews', onTap: () => context.push('/profile/reviews')),
              const Divider(height: 1, color: UsrexoColors.ivoryBorder),
              _MenuTile(icon: Icons.notifications_none_rounded, title: 'Notifications', onTap: () => context.push('/notifications')),
              const Divider(height: 1, color: UsrexoColors.ivoryBorder),
              _MenuTile(icon: Icons.help_outline_rounded, title: 'Help & Support', onTap: () => context.push('/profile/support')),
              const Divider(height: 1, color: UsrexoColors.ivoryBorder),
              _MenuTile(icon: Icons.shield_outlined, title: 'Policies & Terms', onTap: () => context.push('/profile/policies')),
            ],
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: Colors.redAccent),
          onPressed: () async {
            ref.invalidate(renterBookingsProvider);
            ref.invalidate(ownerBookingsProvider);
            ref.invalidate(ownerListingsProvider);
            ref.invalidate(ownerEarningsProvider);
            ref.invalidate(conversationsProvider);
            await ref.read(authProvider.notifier).logout();
          },
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Log out'),
        ),
      ],
    );
  }
}

class _MenuTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  const _MenuTile({required this.icon, required this.title, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: UsrexoColors.navy),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
      trailing: const Icon(Icons.chevron_right_rounded, color: Colors.black38),
      onTap: onTap,
    );
  }
}

class SavedAddressesScreen extends ConsumerStatefulWidget {
  const SavedAddressesScreen({super.key});

  @override
  ConsumerState<SavedAddressesScreen> createState() => _SavedAddressesScreenState();
}

class _SavedAddressesScreenState extends ConsumerState<SavedAddressesScreen> {
  final _labelCtrl = TextEditingController(text: 'Home');
  final _line1Ctrl = TextEditingController();
  final _cityCtrl = TextEditingController(text: 'Noida');
  final _pinCtrl = TextEditingController(text: '201309');

  @override
  Widget build(BuildContext context) {
    final addresses = (mapVal(ref.watch(authProvider).user, 'addresses') as List?) ?? [];

    return Scaffold(
      appBar: AppBar(title: const Text('Saved Addresses')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ...addresses.map((a) {
            final addr = a as Map<String, dynamic>;
            return Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: UsrexoColors.ivoryBorder)),
              child: ListTile(
                title: Text(addr['label']?.toString() ?? 'Address', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                subtitle: Text('${addr['line1']}, ${addr['city']} - ${addr['pincode']}', style: const TextStyle(fontSize: 12)),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                  onPressed: () async {
                    await ref.read(dioProvider).delete('/me/addresses/${addr['id']}');
                    await ref.read(authProvider.notifier).refreshUser();
                  },
                ),
              ),
            );
          }),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: UsrexoColors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: UsrexoColors.ivoryBorder)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Add New Address', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                const SizedBox(height: 10),
                TextField(controller: _labelCtrl, decoration: const InputDecoration(labelText: 'Label')),
                const SizedBox(height: 8),
                TextField(controller: _line1Ctrl, decoration: const InputDecoration(labelText: 'Flat / Street / Area')),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: TextField(controller: _cityCtrl, decoration: const InputDecoration(labelText: 'City'))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: _pinCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'PIN Code'))),
                  ],
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: () async {
                    if (_line1Ctrl.text.trim().isEmpty) return;
                    await ref.read(dioProvider).post('/me/addresses', data: {
                      'label': _labelCtrl.text.trim(),
                      'line1': _line1Ctrl.text.trim(),
                      'city': _cityCtrl.text.trim(),
                      'pincode': _pinCtrl.text.trim(),
                    });
                    _line1Ctrl.clear();
                    await ref.read(authProvider.notifier).refreshUser();
                  },
                  child: const Text('Save Address'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

final myPaymentsProvider = FutureProvider<List<dynamic>>((ref) async {
  final res = await ref.watch(dioProvider).get('/payments');
  return List<dynamic>.from(res.data);
});

class PaymentHistoryScreen extends ConsumerWidget {
  const PaymentHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myPaymentsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Payment History')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Could not load payments')),
        data: (items) => items.isEmpty
            ? const EmptyStateCard(icon: Icons.credit_card_off_rounded, title: 'No transactions yet')
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                itemBuilder: (_, i) {
                  final p = items[i] as Map<String, dynamic>;
                  return Card(
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: UsrexoColors.ivoryBorder)),
                    child: ListTile(
                      title: Text(mapVal(p['booking'], 'code')?.toString() ?? p['gatewayRef'].toString(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                      subtitle: Text('Rental ${formatINR(p['rentalAmount'] as num?)} + Deposit ${formatINR(p['depositAmount'] as num?)}', style: const TextStyle(fontSize: 11)),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(formatINR(p['totalAmount'] as num?), style: const TextStyle(fontWeight: FontWeight.w800)),
                          StatusBadge(status: p['status']?.toString() ?? 'PAID'),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class HelpSupportScreen extends ConsumerStatefulWidget {
  const HelpSupportScreen({super.key});

  @override
  ConsumerState<HelpSupportScreen> createState() => _HelpSupportScreenState();
}

class _HelpSupportScreenState extends ConsumerState<HelpSupportScreen> {
  final _descCtrl = TextEditingController();
  String _subject = 'Payment / Deposit Refund Query';

  @override
  Widget build(BuildContext context) {
    final settings = (mapVal(ref.watch(homeDataProvider).valueOrNull, 'settings') as Map?) ?? {};
    return Scaffold(
      appBar: AppBar(title: const Text('Help & Support')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: UsrexoColors.navy, borderRadius: BorderRadius.circular(18)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Usrexo Care Desk', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(height: 4),
                Text('${settings['supportEmail'] ?? 'care@usrexo.in'} • ${settings['supportPhone'] ?? '+91 1800-102-8790'}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _subject,
            items: const [
              DropdownMenuItem(value: 'Payment / Deposit Refund Query', child: Text('Payment / Deposit Refund Query')),
              DropdownMenuItem(value: 'Handover or Return OTP issue', child: Text('Handover or Return OTP issue')),
              DropdownMenuItem(value: 'Report a suspicious user', child: Text('Report a suspicious user')),
            ],
            onChanged: (v) => setState(() => _subject = v ?? _subject),
          ),
          const SizedBox(height: 10),
          TextField(controller: _descCtrl, maxLines: 4, decoration: const InputDecoration(hintText: 'Share booking code or details...')),
          const SizedBox(height: 14),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: UsrexoColors.orange),
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              await ref.read(dioProvider).post('/reports', data: {
                'targetType': 'USER',
                'targetId': 'support',
                'targetLabel': _subject,
                'reason': _subject,
                'description': _descCtrl.text.trim().isEmpty ? _subject : _descCtrl.text.trim(),
              });
              if (!mounted) return;
              _descCtrl.clear();
              messenger.showSnackBar(const SnackBar(content: Text('Support ticket submitted to Usrexo Admin')));
            },
            child: const Text('Submit Support Ticket'),
          ),
        ],
      ),
    );
  }
}

class PoliciesScreen extends ConsumerWidget {
  const PoliciesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = (mapVal(ref.watch(homeDataProvider).valueOrNull, 'settings') as Map?) ?? {};
    final sections = [
      ('Terms & Conditions', s['termsSummary']?.toString() ?? 'Handover & return require 4-digit OTP and condition photos.'),
      ('Privacy Policy', s['privacySummary']?.toString() ?? 'Usrexo never stores raw Aadhaar documents or payment card numbers.'),
      ('Cancellation Policy', s['cancellationPolicy']?.toString() ?? 'Free cancellation up to 24 hours before rental start.'),
      ('Security Deposit Policy', s['depositPolicy']?.toString() ?? 'Security deposits are tracked separately and refunded after Return OTP confirmation.'),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Policies & Terms')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: sections
            .map((sec) => Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: UsrexoColors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: UsrexoColors.ivoryBorder)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(sec.$1, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: UsrexoColors.navy)),
                      const SizedBox(height: 6),
                      Text(sec.$2, style: const TextStyle(fontSize: 12, height: 1.5, color: Colors.black87)),
                    ],
                  ),
                ))
            .toList(),
      ),
    );
  }
}

final myReviewsProvider = FutureProvider<List<dynamic>>((ref) async {
  final res = await ref.watch(dioProvider).get('/reviews/me');
  return List<dynamic>.from(res.data);
});

class MyReviewsScreen extends ConsumerWidget {
  const MyReviewsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myReviewsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('My Reviews')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Could not load reviews')),
        data: (items) => items.isEmpty
            ? const EmptyStateCard(icon: Icons.star_outline_rounded, title: 'No reviews yet')
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                itemBuilder: (_, i) {
                  final r = items[i] as Map<String, dynamic>;
                  return Card(
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: UsrexoColors.ivoryBorder)),
                    child: ListTile(
                      title: Text(mapVal(r['product'], 'name')?.toString() ?? 'Item', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                      subtitle: Text('${r['comment'] ?? ''}\nBy ${mapVal(r['reviewer'], 'name') ?? 'Member'}', style: const TextStyle(fontSize: 12)),
                      isThreeLine: true,
                      trailing: Text('★ ${r['rating']}.0', style: const TextStyle(fontWeight: FontWeight.w800, color: UsrexoColors.orangeDeep)),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
