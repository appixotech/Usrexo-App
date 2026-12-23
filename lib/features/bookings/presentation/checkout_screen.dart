import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../owner/providers/owner_provider.dart';
import '../data/bookings_repository.dart';
import '../providers/bookings_provider.dart';

class CheckoutScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic> booking;
  const CheckoutScreen({super.key, required this.booking});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  String _method = 'UPI';
  bool _paying = false;
  late final Razorpay _razorpay;

  static const _methods = [
    ('UPI', 'GPay / PhonePe / Paytm', Icons.phone_android_rounded),
    ('CARD', 'Debit / Credit Card', Icons.credit_card_rounded),
    ('NET_BANKING', 'Net Banking', Icons.account_balance_rounded),
    ('WALLET', 'Usrexo / Partner Wallet', Icons.account_balance_wallet_rounded),
  ];

  @override
  void initState() {
    super.initState();
    _razorpay = Razorpay();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _onPaymentSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _onPaymentError);
    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, _onExternalWallet);
  }

  @override
  void dispose() {
    _razorpay.clear();
    super.dispose();
  }

  Future<void> _confirmOnBackend({
    String? orderId,
    String? paymentId,
    String? signature,
  }) async {
    final id = widget.booking['id'].toString();
    try {
      await ref.read(bookingsRepositoryProvider).payBooking(
            id,
            _method,
            razorpayOrderId: orderId,
            razorpayPaymentId: paymentId,
            razorpaySignature: signature,
          );
      if (!mounted) return;
      ref.invalidate(bookingDetailProvider(id));
      ref.invalidate(renterBookingsProvider);
      ref.invalidate(ownerBookingsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Payment confirmed! Handover OTP is ready.')),
      );
      context.pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  void _onPaymentSuccess(PaymentSuccessResponse response) {
    _confirmOnBackend(
      orderId: response.orderId,
      paymentId: response.paymentId,
      signature: response.signature,
    );
  }

  void _onPaymentError(PaymentFailureResponse response) {
    if (!mounted) return;
    setState(() => _paying = false);
    final msg = (response.message?.isNotEmpty ?? false)
        ? response.message!
        : 'Payment was cancelled or failed. Please try again.';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _onExternalWallet(ExternalWalletResponse response) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Selected wallet: ${response.walletName ?? ''}')),
    );
  }

  Future<void> _pay() async {
    setState(() => _paying = true);
    final id = widget.booking['id'].toString();
    try {
      final order = await ref.read(bookingsRepositoryProvider).createRazorpayOrder(id);
      if (order['configured'] == true) {
        final prefill = (order['prefill'] as Map?) ?? {};
        _razorpay.open({
          'key': order['keyId'].toString(),
          'amount': order['amount'],
          'currency': order['currency']?.toString() ?? 'INR',
          'name': order['name']?.toString() ?? 'Usrexo',
          'description': order['description']?.toString() ?? 'Usrexo Rental',
          'order_id': order['orderId'].toString(),
          'theme': {'color': '#102A43'},
          'prefill': {
            if ((prefill['name']?.toString() ?? '').isNotEmpty) 'name': prefill['name'],
            if ((prefill['email']?.toString() ?? '').isNotEmpty) 'email': prefill['email'],
            if ((prefill['contact']?.toString() ?? '').isNotEmpty) 'contact': prefill['contact'],
          },
        });
      } else {
        // Fallback when gateway keys are not configured on backend yet
        await _confirmOnBackend();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _paying = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.booking;
    return Scaffold(
      appBar: AppBar(title: Text('Checkout • ${b['code']}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: UsrexoColors.navy, borderRadius: BorderRadius.circular(20)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(mapVal(b['product'], 'name')?.toString() ?? 'Rental Payment', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                const SizedBox(height: 6),
                Text(formatINR(b['totalPayable'] as num?), style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Rental: ${formatINR(b['rentalSubtotal'] as num?)}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    Text('Deposit: ${formatINR(b['securityDeposit'] as num?)}', style: const TextStyle(color: UsrexoColors.orange, fontWeight: FontWeight.w700, fontSize: 12)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text('Select Payment Method', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: UsrexoColors.navy)),
          const SizedBox(height: 10),
          RadioGroup<String>(
            groupValue: _method,
            onChanged: (v) => setState(() => _method = v ?? 'UPI'),
            child: Column(
              children: _methods
                  .map((m) => Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: _method == m.$1 ? UsrexoColors.orange : UsrexoColors.ivoryBorder, width: _method == m.$1 ? 1.5 : 1),
                        ),
                        child: RadioListTile<String>(
                          value: m.$1,
                          activeColor: UsrexoColors.orange,
                          secondary: Icon(m.$3, color: UsrexoColors.navy),
                          title: Text(m.$1.replaceAll('_', ' '), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                          subtitle: Text(m.$2, style: const TextStyle(fontSize: 11)),
                        ),
                      ))
                  .toList(),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(12)),
            child: const Text(
              'Razorpay secured checkout. Deposits are tracked separately from rental revenue and raw card details are never stored.',
              style: TextStyle(fontSize: 11, color: Color(0xFF065F46)),
            ),
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: UsrexoColors.orange, padding: const EdgeInsets.symmetric(vertical: 16)),
            onPressed: _paying ? null : _pay,
            child: Text(_paying ? 'Opening Razorpay...' : 'Pay ${formatINR(b['totalPayable'] as num?)}'),
          ),
        ],
      ),
    );
  }
}
