import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/legal_urls.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../data/auth_repository.dart';
import '../providers/auth_provider.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // GoRouter's redirect handles moving away from /splash once authProvider initializes.
    return Scaffold(
      backgroundColor: UsrexoColors.navy,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset('assets/images/usrexo-logo-dark.png', height: 64),
              const SizedBox(height: 16),
              const Text(
                'Own less. Experience more.',
                style: TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                    fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 30),
              const CircularProgressIndicator(
                  color: UsrexoColors.orange, strokeWidth: 2.5),
            ],
          ),
        ),
      ),
    );
  }
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;

  static const _slides = [
    (
      image: 'assets/images/onboarding-rent.jpg',
      badge: 'Rent instead of buying',
      title: 'Access quality gear without buying it',
      desc:
          'Need a DSLR for a wedding or a drill for home repairs? Rent from verified neighbours affordably.',
    ),
    (
      image: 'assets/images/onboarding-earn.jpg',
      badge: 'Earn from your things',
      title: 'Turn unused belongings into income',
      desc:
          'List unused items in 2 minutes using the same account. Keep 90% of every successful rental.',
    ),
    (
      image: 'assets/images/onboarding-trust.jpg',
      badge: 'Built for trust & safety',
      title: 'OTP handovers & deposit protection',
      desc:
          'Verified mobile numbers, handover & return OTPs, condition photos, and transparent refundable deposits.',
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Image.asset('assets/images/usrexo-logo.png', height: 26),
                  TextButton(
                      onPressed: () => context.go('/login'),
                      child: const Text('Skip')),
                ],
              ),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _slides.length,
                  onPageChanged: (i) => setState(() => _page = i),
                  itemBuilder: (_, i) {
                    final s = _slides[i];
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: double.infinity,
                          height: 238,
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: UsrexoColors.ivory,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: UsrexoColors.ivoryBorder),
                            boxShadow: [
                              BoxShadow(
                                color:
                                    UsrexoColors.navy.withValues(alpha: 0.08),
                                blurRadius: 20,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: Image.asset(
                            s.image,
                            fit: BoxFit.cover,
                            width: double.infinity,
                            height: 238,
                          ),
                        ),
                        const SizedBox(height: 26),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: UsrexoColors.orangeSoft,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            s.badge,
                            style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: UsrexoColors.orangeDeep),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(s.title,
                            style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                color: UsrexoColors.navy,
                                height: 1.2)),
                        const SizedBox(height: 10),
                        Text(s.desc,
                            style: const TextStyle(
                                fontSize: 14,
                                color: Colors.black54,
                                height: 1.5)),
                      ],
                    );
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  _slides.length,
                  (i) => AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    height: 6,
                    width: i == _page ? 26 : 8,
                    decoration: BoxDecoration(
                      color: i == _page ? UsrexoColors.orange : Colors.black26,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    if (_page < _slides.length - 1) {
                      _controller.nextPage(
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeOut);
                    } else {
                      context.go('/login');
                    }
                  },
                  child: Text(
                      _page < _slides.length - 1 ? 'Continue' : 'Get Started'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LoginOtpScreen extends ConsumerStatefulWidget {
  const LoginOtpScreen({super.key});

  @override
  ConsumerState<LoginOtpScreen> createState() => _LoginOtpScreenState();
}

class _LoginOtpScreenState extends ConsumerState<LoginOtpScreen> {
  // Set to `true` when WhatsApp / MSG91 SMS OTP is enabled in production.
  static const bool _showMobileOtpLogin = false;

  final _phoneCtrl = TextEditingController(text: '+91 98765 43210');
  final _otpCtrl = TextEditingController(text: '1234');
  bool _otpSent = false;
  bool _busy = false;
  String? _error;

  late final TapGestureRecognizer _termsTap = TapGestureRecognizer()
    ..onTap = () => openLegalUrl(context, LegalUrls.terms);
  late final TapGestureRecognizer _privacyTap = TapGestureRecognizer()
    ..onTap = () => openLegalUrl(context, LegalUrls.privacy);

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _otpCtrl.dispose();
    _termsTap.dispose();
    _privacyTap.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).requestOtp(_phoneCtrl.text.trim());
      if (mounted) setState(() => _otpSent = true);
    } catch (e) {
      if (mounted) setState(() => _error = extractApiError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyOtp() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await ref
          .read(authRepositoryProvider)
          .verifyOtp(_phoneCtrl.text.trim(), _otpCtrl.text.trim());
      if (!mounted) return;
      final user = Map<String, dynamic>.from(res['user'] as Map);
      // GoRouter redirect automatically routes to /profile-setup (if needed) or /home (Home tab 0).
      ref
          .read(authProvider.notifier)
          .setUserSession(user, isNewUser: res['isNewUser'] == true);
    } catch (e) {
      if (mounted) {
        setState(() => _error = extractApiError(e, 'Invalid or expired OTP'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await ref.read(authRepositoryProvider).signInWithGoogle();
      if (res == null || !mounted) return;
      final user = Map<String, dynamic>.from(res['user'] as Map);
      ref
          .read(authProvider.notifier)
          .setUserSession(user, isNewUser: res['isNewUser'] == true);
    } catch (e, st) {
      debugPrint('[GoogleSignIn] Error: $e\n$st');
      if (mounted) {
        setState(() => _error = extractApiError(e, 'Google Sign-In failed'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signInWithApple() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await ref.read(authRepositoryProvider).signInWithApple();
      if (res == null || !mounted) return;
      final user = Map<String, dynamic>.from(res['user'] as Map);
      ref
          .read(authProvider.notifier)
          .setUserSession(user, isNewUser: res['isNewUser'] == true);
    } catch (e) {
      if (mounted) {
        setState(() => _error = extractApiError(e, 'Apple Sign-In failed'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isApplePlatform = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS);

    return Scaffold(
      backgroundColor: UsrexoColors.ivory,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final heroHeight = (constraints.maxHeight * 0.44).clamp(240.0, 380.0);
          return Stack(
            children: [
              // Top editorial hero photography + brand gradient scrim
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: heroHeight + 28,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset('assets/images/onboarding-rent.jpg',
                        fit: BoxFit.cover),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            UsrexoColors.navyDeep.withValues(alpha: 0.56),
                            UsrexoColors.navyDeep.withValues(alpha: 0.34),
                            UsrexoColors.navyDeep.withValues(alpha: 0.94),
                          ],
                        ),
                      ),
                    ),
                    SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 14, 24, 48),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Image.asset(
                                    'assets/images/usrexo-logo-dark.png',
                                    height: 34),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: UsrexoColors.orange,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: const Text(
                                    'BETA',
                                    style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.8),
                                  ),
                                ),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                        color: Colors.white
                                            .withValues(alpha: 0.28)),
                                  ),
                                  child: const Text(
                                    'RENT • SHARE • EARN',
                                    style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.9),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                const Text(
                                  'Access what you need.\nEarn from what you own.',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 25,
                                    fontWeight: FontWeight.w800,
                                    height: 1.2,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Elevated bottom warm-ivory sign-in sheet pinned all the way to bottom
              Positioned(
                top: heroHeight,
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: UsrexoColors.ivory,
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(28)),
                  ),
                  child: SafeArea(
                    top: false,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Center(
                            child: Container(
                              width: 40,
                              height: 4,
                              margin: const EdgeInsets.only(bottom: 18),
                              decoration: BoxDecoration(
                                color: Colors.black12,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                          Text(
                            _otpSent ? 'Verify OTP' : 'Welcome to Usrexo',
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: UsrexoColors.navy,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'One account lets you rent nearby gear and earn by listing your unused belongings.',
                            style: TextStyle(
                                fontSize: 13,
                                color: Colors.black54,
                                height: 1.45),
                          ),
                          const SizedBox(height: 18),

                          // Trust highlight chips
                          const Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _TrustChip(
                                  icon: Icons.verified_user_outlined,
                                  label: 'OTP Handover'),
                              _TrustChip(
                                  icon: Icons.shield_outlined,
                                  label: 'Deposit Safe'),
                              _TrustChip(
                                  icon: Icons.flash_on_rounded,
                                  label: 'Instant Booking'),
                            ],
                          ),
                          const SizedBox(height: 22),

                          if (!_otpSent) ...[
                            // Elevated Google Sign-In button with styled G emblem
                            SizedBox(
                              width: double.infinity,
                              child: Material(
                                color: UsrexoColors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  side: const BorderSide(
                                      color: UsrexoColors.ivoryBorder,
                                      width: 1.3),
                                ),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: _busy ? null : _signInWithGoogle,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 15, horizontal: 18),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        if (_busy)
                                          const SizedBox(
                                            width: 20,
                                            height: 20,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2.2,
                                                color: UsrexoColors.navy),
                                          )
                                        else
                                          Container(
                                            width: 24,
                                            height: 24,
                                            alignment: Alignment.center,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: const Color(0xFF4285F4)
                                                  .withValues(alpha: 0.1),
                                            ),
                                            child: const Text(
                                              'G',
                                              style: TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w900,
                                                color: Color(0xFF4285F4),
                                              ),
                                            ),
                                          ),
                                        const SizedBox(width: 12),
                                        Text(
                                          _busy
                                              ? 'Signing in...'
                                              : 'Continue with Google',
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                            color: UsrexoColors.navy,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (isApplePlatform) ...[
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF0A0A0A),
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 15),
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(16)),
                                  ),
                                  onPressed: _busy ? null : _signInWithApple,
                                  icon:
                                      const Icon(Icons.apple_rounded, size: 22),
                                  label: const Text(
                                    'Continue with Apple',
                                    style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ),
                            ],
                            if (_showMobileOtpLogin)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 18),
                                child: Row(
                                  children: [
                                    Expanded(
                                        child: Divider(
                                            color: UsrexoColors.ivoryBorder)),
                                    Padding(
                                      padding:
                                          EdgeInsets.symmetric(horizontal: 12),
                                      child: Text('OR USE MOBILE OTP',
                                          style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.black45)),
                                    ),
                                    Expanded(
                                        child: Divider(
                                            color: UsrexoColors.ivoryBorder)),
                                  ],
                                ),
                              ),
                          ],

                          if (_showMobileOtpLogin) ...[
                            TextField(
                              controller: _phoneCtrl,
                              enabled: !_otpSent,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                labelText: 'Mobile Number',
                                prefixIcon: Icon(Icons.phone_rounded,
                                    color: UsrexoColors.orange),
                              ),
                            ),
                            if (_otpSent) ...[
                              const SizedBox(height: 16),
                              TextField(
                                controller: _otpCtrl,
                                keyboardType: TextInputType.number,
                                maxLength: 4,
                                decoration: const InputDecoration(
                                  labelText: '4-digit OTP (dev: 1234)',
                                  prefixIcon: Icon(Icons.lock_rounded,
                                      color: UsrexoColors.navy),
                                ),
                              ),
                            ],
                          ],

                          if (_error != null) ...[
                            const SizedBox(height: 14),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF2F2),
                                borderRadius: BorderRadius.circular(12),
                                border:
                                    Border.all(color: const Color(0xFFFECACA)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.error_outline_rounded,
                                      size: 16, color: Color(0xFFDC2626)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(_error!,
                                        style: const TextStyle(
                                            color: Color(0xFFB91C1C),
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500)),
                                  ),
                                ],
                              ),
                            ),
                          ],

                          if (_showMobileOtpLogin) ...[
                            const SizedBox(height: 18),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                    backgroundColor: _otpSent
                                        ? UsrexoColors.orange
                                        : UsrexoColors.navy),
                                onPressed: _busy
                                    ? null
                                    : (_otpSent ? _verifyOtp : _sendOtp),
                                child: Text(_busy
                                    ? 'Please wait...'
                                    : (_otpSent
                                        ? 'Verify & Continue'
                                        : 'Send OTP')),
                              ),
                            ),
                            if (_otpSent)
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  TextButton(
                                      onPressed: () =>
                                          setState(() => _otpSent = false),
                                      child: const Text('Change number')),
                                  TextButton(
                                    onPressed: _busy ? null : _sendOtp,
                                    child: const Text('Resend OTP',
                                        style: TextStyle(
                                            color: UsrexoColors.orangeDeep)),
                                  ),
                                ],
                              ),
                          ],

                          const SizedBox(height: 22),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(
                              color: UsrexoColors.white,
                              borderRadius: BorderRadius.circular(14),
                              border:
                                  Border.all(color: UsrexoColors.ivoryBorder),
                            ),
                            child: const Row(
                              children: [
                                Icon(Icons.lock_outline_rounded,
                                    size: 16, color: UsrexoColors.orangeDeep),
                                SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Protected sign-in powered by Google & Firebase. We never share your personal details.',
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.black54,
                                        height: 1.35),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          Center(
                            child: Text.rich(
                              TextSpan(
                                text: 'By continuing, you agree to Usrexo ',
                                style: const TextStyle(fontSize: 11, color: Colors.black45),
                                children: [
                                  TextSpan(
                                    text: 'Terms',
                                    style: const TextStyle(
                                      color: UsrexoColors.navy,
                                      fontWeight: FontWeight.w700,
                                      decoration: TextDecoration.underline,
                                    ),
                                    recognizer: _termsTap,
                                  ),
                                  const TextSpan(text: ' & '),
                                  TextSpan(
                                    text: 'Privacy Policy',
                                    style: const TextStyle(
                                      color: UsrexoColors.navy,
                                      fontWeight: FontWeight.w700,
                                      decoration: TextDecoration.underline,
                                    ),
                                    recognizer: _privacyTap,
                                  ),
                                  const TextSpan(text: '.'),
                                ],
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class ProfileSetupScreen extends ConsumerStatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  ConsumerState<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<ProfileSetupScreen> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _locationCtrl = TextEditingController(text: 'Noida Sector 62');
  bool _enableOwner = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authProvider).user;
    final name = mapVal(user, 'name')?.toString();
    final email = mapVal(user, 'email')?.toString();
    final phone = mapVal(user, 'phone')?.toString();
    if (name != null && name != 'Usrexo Member') _nameCtrl.text = name;
    if (email != null) _emailCtrl.text = email;
    if (phone != null) _phoneCtrl.text = phone;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _locationCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      await ref.read(authRepositoryProvider).updateProfile(
            name: _nameCtrl.text.trim(),
            email: _emailCtrl.text.trim(),
            phone: _phoneCtrl.text.trim(),
            location: _locationCtrl.text.trim(),
            isOwnerEnabled: _enableOwner,
          );
      await ref.read(authProvider.notifier).refreshUser();
      if (!mounted) return;
      ref.read(activeLocationProvider.notifier).state =
          _locationCtrl.text.trim();
      ref.read(appModeProvider.notifier).state = AppMode.renter;
      ref.read(selectedTabProvider.notifier).state = 0;
      ref.read(authProvider.notifier).completeProfileSetup();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Set up your profile'),
        actions: [
          TextButton(
            onPressed: () {
              ref.read(appModeProvider.notifier).state = AppMode.renter;
              ref.read(selectedTabProvider.notifier).state = 0;
              ref.read(authProvider.notifier).completeProfileSetup();
            },
            child: const Text('Skip'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text('Help owners and renters trust you on Usrexo.',
              style: TextStyle(fontSize: 13, color: Colors.black54)),
          const SizedBox(height: 20),
          TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'Full Name')),
          const SizedBox(height: 14),
          TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                  labelText: 'Mobile Number (for pickup coordination)')),
          const SizedBox(height: 14),
          TextField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                  labelText: 'Email (optional, for receipts)')),
          const SizedBox(height: 14),
          TextField(
              controller: _locationCtrl,
              decoration:
                  const InputDecoration(labelText: 'City / Neighbourhood')),
          const SizedBox(height: 14),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Enable Owner Mode',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            subtitle: const Text(
                'Rent today, list your items tomorrow with the same account.',
                style: TextStyle(fontSize: 12)),
            activeThumbColor: UsrexoColors.orange,
            value: _enableOwner,
            onChanged: (v) => setState(() => _enableOwner = v),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
              onPressed: _busy ? null : _save,
              child: Text(_busy ? 'Saving...' : 'Enter Usrexo')),
        ],
      ),
    );
  }
}

class _TrustChip extends StatelessWidget {
  final IconData icon;
  final String label;
  const _TrustChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: UsrexoColors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: UsrexoColors.ivoryBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: UsrexoColors.orangeDeep),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: UsrexoColors.navy),
          ),
        ],
      ),
    );
  }
}
