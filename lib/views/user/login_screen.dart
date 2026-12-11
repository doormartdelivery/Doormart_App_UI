import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/utils/validators.dart';
import '../../providers/app_state.dart';
import 'forgot_password_screen.dart';
import 'user_home_screen.dart';

// ── Image assets (add these to assets/images/ and list them in pubspec.yaml) ──
const _kBagAsset = 'assets/images/login_bag.png';
const _kStoreAsset = 'assets/images/signup_store.png';

// ── Palette ───────────────────────────────────────────────────────────────────
const _kOrange = Color(0xFFF26522);
const _kOrangeDeep = Color(0xFFE04A12);
const _kOrangeEdge = Color(0xFFB83B12);
const _kOrangeLight = Color(0xFFFFF0EB);
const _kBg = Color(0xFFFFF4EC);
const _kTextDark = Color(0xFF2B1308);
const _kTextMid = Color(0xFF7A6F6A);
const _kBorder = Color(0xFFE9E2DE);
const _kEdge = Color(0xFFE6D8CF);
const _kGreen = Color(0xFF22C55E);
const _kRed = Color(0xFFEF4444);

enum _LoginMode { password, otp }

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  static const routeName = '/login';

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with TickerProviderStateMixin {
  // ── Which page is showing ─────────────────────────────────────────────────
  bool _isLogin = true;

  // ── Form keys ─────────────────────────────────────────────────────────────
  final _loginFormKey = GlobalKey<FormState>();
  final _signupFormKey = GlobalKey<FormState>();

  // ── Login controllers ─────────────────────────────────────────────────────
  final _loginEmailCtrl = TextEditingController();
  final _loginPassCtrl = TextEditingController();
  final _loginOtpCtrl = TextEditingController();
  bool _otpSent = false;
  _LoginMode _loginMode = _LoginMode.password;
  bool _obscureLoginPass = true;

  // ── Signup controllers ────────────────────────────────────────────────────
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  // ── State ─────────────────────────────────────────────────────────────────
  bool _obscurePass = true;
  bool _agreed = false;
  bool _loading = false;
  bool _loginSubmitted = false;
  bool _signupSubmitted = false;
  String? _loginError;
  String? _signupError;

  // ── Animations ────────────────────────────────────────────────────────────
  late final AnimationController _entryCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  )..forward();

  late final AnimationController _floatCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat(reverse: true);

  late final Animation<double> _fade = CurvedAnimation(
    parent: _entryCtrl,
    curve: Curves.easeOut,
  );

  late final Animation<Offset> _slide = Tween<Offset>(
    begin: const Offset(0, 0.03),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _entryCtrl, curve: Curves.easeOut));

  @override
  void dispose() {
    _entryCtrl.dispose();
    _floatCtrl.dispose();
    _loginEmailCtrl.dispose();
    _loginPassCtrl.dispose();
    _loginOtpCtrl.dispose();
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  void _switchTo(bool login) {
    FocusScope.of(context).unfocus();
    setState(() {
      _isLogin = login;
      _loginError = null;
      _signupError = null;
    });
    _entryCtrl
      ..reset()
      ..forward();
  }

  // ── Password strength ─────────────────────────────────────────────────────
  int _strength(String pwd) {
    if (pwd.isEmpty) return 0;
    var s = 0;
    if (pwd.length >= 6) s++;
    if (pwd.length >= 10 &&
        RegExp(r'[A-Z]').hasMatch(pwd) &&
        RegExp(r'[0-9]').hasMatch(pwd)) {
      s++;
    }
    if (pwd.length >= 8 && RegExp(r'[!@#\$%^&*(),.?":{}|<>]').hasMatch(pwd)) {
      s++;
    }
    return s.clamp(0, 3);
  }

  String get _loginIdentifier => _loginEmailCtrl.text.trim();

  String _friendlyError(Object error) {
    var message = error
        .toString()
        .replaceFirst(RegExp(r'^(Exception|Bad state):\s*'), '')
        .replaceFirst(RegExp(r'^\[[^\]]+\]\s*'), '')
        .trim();
    final lower = message.toLowerCase();
    if (lower.contains('socketexception') ||
        lower.contains('connection refused') ||
        lower.contains('failed host lookup') ||
        lower.contains('network-request-failed') ||
        lower.contains('network error')) {
      return 'No internet connection. Please check your network and try again.';
    }
    if (lower.contains('timed out') || lower.contains('timeout')) {
      return 'Connection timed out. Please try again.';
    }
    if (lower.contains('formatexception')) {
      return 'Unable to process server response. Please try again.';
    }
    if (message.isEmpty) return 'Something went wrong. Please try again.';
    if (lower.contains('user-not-found') ||
        lower.contains('no doormart account exists')) {
      return 'No account was found with this email address.';
    }
    if (lower.contains('wrong-password') ||
        lower.contains('invalid-credential') ||
        lower.contains('invalid credentials') ||
        lower.contains('invalid email or password')) {
      return 'Incorrect email/mobile or password. Please try again.';
    }
    if (lower.contains('invalid-email')) {
      return 'Please enter a valid email address.';
    }
    if (lower.contains('invalid or expired otp')) {
      return 'The OTP is invalid or has expired. Please try again.';
    }
    if (lower.contains('account is inactive') ||
        lower.contains('user-disabled')) {
      return 'Your account is inactive. Please contact support for help.';
    }
    if (lower.contains('too-many-requests')) {
      return 'Too many attempts. Please wait a moment and try again.';
    }
    if (lower.contains('phone number or email already registered')) {
      return 'This email or mobile number is already registered. Please log in instead.';
    }
    if (lower.contains('phone number already registered')) {
      return 'This mobile number is already registered. Please log in instead.';
    }
    if (lower.contains('email-already-in-use') ||
        lower.contains('email already registered')) {
      return 'This email is already registered. Please log in instead.';
    }
    if (lower.contains('linked to another account')) {
      return 'This email is already linked to a different account.';
    }
    if (lower.contains('weak-password')) {
      return 'Password is too weak. Use at least 6 characters.';
    }
    if (lower.contains('operation-not-allowed') ||
        lower.contains('provider is disabled')) {
      return 'This sign-in method is currently unavailable. Please try another option.';
    }
    if (lower.contains('api10') ||
        lower.contains('developer_error') ||
        lower.contains('not configured for this android build')) {
      return 'Google Sign-In is not configured for this build. Please use email or mobile login.';
    }
    if (lower.contains('sign_in_canceled') ||
        lower.contains('cancelled') ||
        lower.contains('canceled')) {
      return 'Sign-in was cancelled.';
    }
    if (lower.contains('verification email sent')) return message;
    return message;
  }

  void _clearInlineError({bool? isLogin}) {
    final targetLogin = isLogin ?? _isLogin;
    if (targetLogin && _loginError != null) {
      setState(() => _loginError = null);
    } else if (!targetLogin && _signupError != null) {
      setState(() => _signupError = null);
    }
  }

  void _showMessageError(String message) {
    setState(() {
      if (_isLogin) {
        _loginError = message;
      } else {
        _signupError = message;
      }
    });
  }

  void _showError(Object error) {
    _showMessageError(_friendlyError(error));
  }

  String? _loginIdentifierValidation() {
    if (_loginMode == _LoginMode.password) {
      return Validators.emailOrPhone(
        _loginIdentifier,
        emptyMessage: 'Enter your email or mobile number',
        invalidMessage: 'Enter a valid email or mobile number',
      );
    }
    return Validators.email(
      _loginIdentifier,
      emptyMessage: 'Enter your email address',
      invalidMessage: 'Enter a valid email address',
    );
  }

  Future<void> _sendLoginOtp() async {
    setState(() {
      _loginSubmitted = true;
      _loginError = null;
    });
    final validation = _loginIdentifierValidation();
    if (validation != null) {
      _loginFormKey.currentState?.validate();
      _showMessageError(validation);
      return;
    }

    setState(() {
      _loading = true;
    });
    try {
      await context.read<AppState>().sendOtp(
        email: _loginIdentifier.toLowerCase(),
      );
      if (!mounted) return;
      setState(() {
        _otpSent = true;
        _loginError = null;
      });
    } catch (e) {
      if (!mounted) return;
      _showError(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ── Actions ───────────────────────────────────────────────────────────────
  Future<void> _login() async {
    setState(() {
      _loginSubmitted = true;
      _loginError = null;
    });
    if (!_loginFormKey.currentState!.validate()) {
      _showMessageError('Please check the highlighted fields below.');
      return;
    }
    setState(() {
      _loading = true;
    });
    try {
      if (_loginMode == _LoginMode.otp && !_otpSent) {
        await context.read<AppState>().sendOtp(
          email: _loginIdentifier.toLowerCase(),
        );
        if (!mounted) return;
        setState(() => _otpSent = true);
        return;
      }
      final identifier = _loginIdentifier;
      final isEmail = identifier.contains('@');
      final normalizedPhone = Validators.normalizePhone(identifier);
      if (_loginMode == _LoginMode.password) {
        if (isEmail) {
          try {
            await context.read<AppState>().loginWithFirebaseEmail(
              email: identifier.toLowerCase(),
              password: _loginPassCtrl.text.trim(),
            );
          } catch (error) {
            // Preserve access for legacy customer accounts that predate
            // Firebase Authentication.
            final firebaseError = error.toString().toLowerCase();
            if (firebaseError.contains('user-not-found') ||
                firebaseError.contains('configuration_not_found') ||
                firebaseError.contains('configuration-not-found') ||
                firebaseError.contains('operation-not-allowed') ||
                firebaseError.contains('provider is disabled')) {
              await context.read<AppState>().loginWithPassword(
                email: identifier.toLowerCase(),
                password: _loginPassCtrl.text.trim(),
              );
            } else {
              rethrow;
            }
          }
        } else {
          await context.read<AppState>().loginWithPassword(
            phone: normalizedPhone,
            password: _loginPassCtrl.text.trim(),
          );
        }
      } else {
        await context.read<AppState>().verifyOtp(
          email: _loginIdentifier.toLowerCase(),
          otp: _loginOtpCtrl.text.trim(),
        );
      }
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Navigator.of(
        context,
      ).pushNamedAndRemoveUntil(UserHomeScreen.routeName, (route) => false);
    } catch (e) {
      if (!mounted) return;
      _showError(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _continueAsGuest() async {
    if (_loading) return;
    HapticFeedback.mediumImpact();
    final state = context.read<AppState>();
    if (state.signedIn) {
      await state.logout();
    }
    await state.ensureGuestToken();
    if (!mounted) return;
    Navigator.of(
      context,
    ).pushNamedAndRemoveUntil(UserHomeScreen.routeName, (route) => false);
  }

  Future<void> _signUp() async {
    setState(() {
      _signupSubmitted = true;
      _signupError = null;
    });
    if (!_signupFormKey.currentState!.validate()) {
      _showMessageError('Please check the highlighted fields below.');
      return;
    }
    if (!_agreed) {
      _showMessageError(
        'Please agree to the Terms of Service and Privacy Policy.',
      );
      return;
    }
    setState(() => _loading = true);
    final state = context.read<AppState>();
    final name = _nameCtrl.text.trim();
    final phone = Validators.normalizePhone(_phoneCtrl.text);
    final email = _emailCtrl.text.trim();
    final password = _passCtrl.text;
    try {
      // Customer accounts are created by the DoorMart backend. Firebase email
      // authentication is optional and must not block signup when that provider
      // is disabled in the current Firebase project.
      await state.register(
        name: name,
        phone: phone,
        email: email,
        password: password,
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Navigator.of(
        context,
      ).pushNamedAndRemoveUntil(UserHomeScreen.routeName, (route) => false);
    } catch (e) {
      if (!mounted) return;
      _showError(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loginWithGoogle() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      await context.read<AppState>().loginWithGoogle();
      if (!mounted) return;
      Navigator.of(
        context,
      ).pushNamedAndRemoveUntil(UserHomeScreen.routeName, (route) => false);
    } catch (error) {
      if (!mounted) return;
      if (error.toString().contains('Phone number is required')) {
        final phone = await showDialog<String>(
          context: context,
          barrierDismissible: true,
          builder: (dialogContext) {
            final controller = TextEditingController();
            final formKey = GlobalKey<FormState>();
            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 24,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(26),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.14),
                        blurRadius: 28,
                        offset: const Offset(0, 14),
                      ),
                    ],
                  ),
                  child: Form(
                    key: formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 58,
                            height: 58,
                            decoration: BoxDecoration(
                              color: _kOrange.withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.phone_iphone_rounded,
                              color: _kOrange,
                              size: 28,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'Complete your account',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: _kTextDark,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Add your 10-digit mobile number for order updates and smooth delivery.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: Color(0xFF6B7280),
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 18),
                        TextFormField(
                          controller: controller,
                          keyboardType: TextInputType.phone,
                          autofocus: true,
                          maxLength: 10,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: _kTextDark,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Mobile number',
                            hintText: '10-digit mobile number',
                            counterText: '',
                            prefixIcon: const Icon(
                              Icons.phone_rounded,
                              color: _kOrange,
                            ),
                            filled: true,
                            fillColor: const Color(0xFFFFF8F5),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 14,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(
                                color: Color(0xFFE5E7EB),
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(
                                color: Color(0xFFE5E7EB),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(
                                color: _kOrange,
                                width: 1.5,
                              ),
                            ),
                          ),
                          validator: (value) => Validators.phone(
                            value,
                            emptyMessage: 'Enter your phone number',
                          ),
                        ),
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => Navigator.pop(dialogContext),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF4B5563),
                                  side: const BorderSide(
                                    color: Color(0xFFE5E7EB),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 13,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                child: const Text(
                                  'Cancel',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: FilledButton(
                                onPressed: () {
                                  if (formKey.currentState?.validate() !=
                                      true) {
                                    return;
                                  }
                                  Navigator.pop(
                                    dialogContext,
                                    Validators.normalizePhone(controller.text),
                                  );
                                },
                                style: FilledButton.styleFrom(
                                  backgroundColor: _kOrange,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 13,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                child: const Text(
                                  'Continue',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
        if (phone != null && phone.isNotEmpty) {
          try {
            await context.read<AppState>().loginWithGoogle(phone: phone);
            if (!mounted) return;
            Navigator.of(context).pushNamedAndRemoveUntil(
              UserHomeScreen.routeName,
              (route) => false,
            );
            return;
          } catch (retryError) {
            _showError(retryError);
          }
        }
      } else {
        _showError(error);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: _kBg,
        // The page is laid out on a fixed canvas that is scaled to fit the
        // screen, so it never scrolls. It only becomes scrollable while the
        // keyboard is open so the focused field stays visible.
        resizeToAvoidBottomInset: false,
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFFFFFFF), Color(0xFFFFF1E6), Color(0xFFFFDFC7)],
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: IgnorePointer(child: _BottomDecor(isLogin: _isLogin)),
              ),
              if (_isLogin)
                Positioned(
                  top: 44,
                  right: 18,
                  child: IgnorePointer(
                    child: Row(
                      children: [
                        Transform.rotate(
                          angle: -0.4,
                          child: Icon(
                            Icons.eco_outlined,
                            size: 40,
                            color: _kOrange.withValues(alpha: 0.18),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Icon(
                          Icons.shopping_basket_outlined,
                          size: 52,
                          color: _kOrange.withValues(alpha: 0.2),
                        ),
                      ],
                    ),
                  ),
                ),
              SafeArea(
                child: LayoutBuilder(
                  builder: (context, c) {
                    return SingleChildScrollView(
                      physics: keyboard > 0
                          ? const ClampingScrollPhysics()
                          : const NeverScrollableScrollPhysics(),
                      padding: EdgeInsets.only(bottom: keyboard),
                      child: SizedBox(
                        width: c.maxWidth,
                        height: c.maxHeight,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: SizedBox(
                            width: 390,
                            child: FadeTransition(
                              opacity: _fade,
                              child: SlideTransition(
                                position: _slide,
                                child: _isLogin
                                    ? _buildLogin()
                                    : _buildSignup(),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              if ((_isLogin ? _loginError : _signupError) != null)
                Positioned(
                  top: 8,
                  left: 16,
                  right: 16,
                  child: SafeArea(
                    bottom: false,
                    child: _ErrorBanner(
                      message: (_isLogin ? _loginError : _signupError)!,
                      onDismiss: () => _clearInlineError(),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Login page ────────────────────────────────────────────────────────────
  Widget _buildLogin() {
    final isPassword = _loginMode == _LoginMode.password;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Form(
        key: _loginFormKey,
        autovalidateMode: _loginSubmitted
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const _BrandLogo(),
                  _CloudSkipButton(
                    loading: _loading,
                    onTap: _continueAsGuest,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 170,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(left: 6),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Welcome Back 👋',
                            style: TextStyle(
                              fontSize: 27,
                              fontWeight: FontWeight.w900,
                              color: _kTextDark,
                              letterSpacing: -0.4,
                              shadows: [
                                Shadow(
                                  color: Color(0x22000000),
                                  blurRadius: 6,
                                  offset: Offset(0, 3),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Login to continue your shopping\nwith Doormart.',
                            style: TextStyle(
                              fontSize: 14.5,
                              height: 1.35,
                              color: _kTextDark,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  _Illustration(
                    asset: _kBagAsset,
                    width: 175,
                    height: 170,
                    fallbackIcon: Icons.shopping_bag_rounded,
                    anim: _floatCtrl,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),

            // ── Form card ──────────────────────────────────────────────
            _Card3D(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _FieldLabel(
                    isPassword ? 'Email or Mobile Number' : 'Email Address',
                  ),
                  const SizedBox(height: 8),
                  _Field(
                    controller: _loginEmailCtrl,
                    hint: isPassword
                        ? 'Enter your email or mobile'
                        : 'Enter your email',
                    icon: Icons.mail_outline_rounded,
                    keyboardType: TextInputType.emailAddress,
                    onChanged: (_) => _clearInlineError(isLogin: true),
                    validator: (v) {
                      if (isPassword) {
                        return Validators.emailOrPhone(
                          v,
                          emptyMessage: 'Enter your email or mobile number',
                          invalidMessage:
                              'Enter a valid email or mobile number',
                        );
                      }
                      return Validators.email(
                        v,
                        emptyMessage: 'Enter your email address',
                        invalidMessage: 'Enter a valid email address',
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  if (isPassword) ...[
                    const _FieldLabel('Password'),
                    const SizedBox(height: 8),
                    _Field(
                      controller: _loginPassCtrl,
                      hint: 'Enter your password',
                      icon: Icons.lock_outline_rounded,
                      obscure: _obscureLoginPass,
                      onChanged: (_) => _clearInlineError(isLogin: true),
                      suffix: _EyeToggle(
                        obscure: _obscureLoginPass,
                        onToggle: () => setState(
                          () => _obscureLoginPass = !_obscureLoginPass,
                        ),
                      ),
                      validator: (v) => Validators.password(v),
                    ),
                  ] else ...[
                    const _FieldLabel('OTP'),
                    const SizedBox(height: 8),
                    _Field(
                      controller: _loginOtpCtrl,
                      hint: 'Enter the 6 digit OTP',
                      icon: Icons.password_rounded,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => _clearInlineError(isLogin: true),
                      validator: (v) {
                        if (!_otpSent) return null;
                        final trimmed = (v ?? '').trim();
                        if (trimmed.isEmpty) return 'Enter the 6-digit OTP';
                        if (!RegExp(r'^\d{6}$').hasMatch(trimmed)) {
                          return 'Enter a valid 6-digit OTP';
                        }
                        return null;
                      },
                    ),
                  ],
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _LinkBtn(
                        label: isPassword
                            ? 'Login with Email OTP'
                            : 'Login with Password',
                        color: _kTextMid,
                        onTap: () {
                          setState(() {
                            _loginMode = isPassword
                                ? _LoginMode.otp
                                : _LoginMode.password;
                            _otpSent = false;
                            _loginError = null;
                            _loginSubmitted = false;
                          });
                        },
                      ),
                      if (isPassword)
                        _LinkBtn(
                          label: 'Forgot Password?',
                          color: _kOrangeDeep,
                          onTap: () => Navigator.of(
                            context,
                          ).pushNamed(ForgotPasswordScreen.routeName),
                        )
                      else
                        _LinkBtn(
                          label: 'Resend OTP',
                          color: _otpSent ? _kOrangeDeep : _kBorder,
                          onTap: _otpSent ? _sendLoginOtp : null,
                        ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            Row(
              children: [
                Expanded(
                  child: _PrimaryBtn(
                    label: isPassword
                        ? 'Login'
                        : (_otpSent ? 'Verify OTP' : 'Send OTP'),
                    icon: isPassword
                        ? Icons.login_rounded
                        : (_otpSent
                              ? Icons.verified_rounded
                              : Icons.send_rounded),
                    loading: _loading,
                    onTap: _login,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _GuestBtn(
                    label: 'Skip Login',
                    loading: _loading,
                    onTap: _continueAsGuest,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 10),
            const _OrDivider(),
            const SizedBox(height: 10),
            _GoogleBtn(loading: _loading, onTap: _loginWithGoogle),
            const SizedBox(height: 12),
            _SwitchPrompt(
              question: "Don't have an account? ",
              action: 'Sign Up',
              onTap: () => _switchTo(false),
            ),
            const SizedBox(height: 56),
          ],
        ),
      ),
    );
  }

  // ── Sign up page ──────────────────────────────────────────────────────────
  Widget _buildSignup() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Form(
        key: _signupFormKey,
        autovalidateMode: _signupSubmitted
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),
            SizedBox(
              height: 194,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    right: -4,
                    top: 34,
                    child: _Illustration(
                      asset: _kStoreAsset,
                      width: 162,
                      height: 132,
                      fallbackIcon: Icons.storefront_rounded,
                      anim: _floatCtrl,
                    ),
                  ),
                  const Positioned(left: 6, top: 0, child: _BrandLogo()),
                  Positioned(
                    right: 2,
                    top: 0,
                    child: _CloudSkipButton(
                      loading: _loading,
                      onTap: _continueAsGuest,
                    ),
                  ),
                  const Positioned(
                    left: 6,
                    top: 94,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Create an Account',
                          style: TextStyle(
                            fontSize: 27,
                            fontWeight: FontWeight.w900,
                            color: _kTextDark,
                            letterSpacing: -0.4,
                            shadows: [
                              Shadow(
                                color: Color(0x22000000),
                                blurRadius: 6,
                                offset: Offset(0, 3),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Join Doormart and start shopping\nfor your daily needs.',
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.35,
                            color: _kTextDark,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            _Field(
              controller: _nameCtrl,
              hint: 'Full Name',
              icon: Icons.person_outline_rounded,
              keyboardType: TextInputType.name,
              onChanged: (_) => _clearInlineError(isLogin: false),
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return 'Enter your full name';
                }
                if (v.trim().length < 2) {
                  return 'Name must be at least 2 characters';
                }
                return null;
              },
            ),
            const SizedBox(height: 10),
            _Field(
              controller: _phoneCtrl,
              hint: 'Mobile Number',
              icon: Icons.phone_outlined,
              keyboardType: TextInputType.phone,
              onChanged: (_) => _clearInlineError(isLogin: false),
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return 'Enter your mobile number';
                }
                final digits = v.replaceAll(RegExp(r'\D'), '');
                if (digits.length < 10) {
                  return 'Enter a valid 10-digit mobile number';
                }
                return null;
              },
            ),
            const SizedBox(height: 10),
            _Field(
              controller: _emailCtrl,
              hint: 'Email Address',
              icon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              onChanged: (_) => _clearInlineError(isLogin: false),
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return 'Enter your email address';
                }
                if (!RegExp(
                  r'^[\w\.\-]+@[\w\-]+\.[\w\.\-]+$',
                ).hasMatch(v.trim())) {
                  return 'Enter a valid email address';
                }
                return null;
              },
            ),
            const SizedBox(height: 10),
            _Field(
              controller: _passCtrl,
              hint: 'Create Password',
              icon: Icons.lock_outline_rounded,
              obscure: _obscurePass,
              suffix: _EyeToggle(
                obscure: _obscurePass,
                onToggle: () => setState(() => _obscurePass = !_obscurePass),
              ),
              onChanged: (_) => setState(() => _signupError = null),
              validator: (v) {
                if (v == null || v.isEmpty) return 'Create a password';
                if (v.length < 6) {
                  return 'Password must be at least 6 characters';
                }
                return null;
              },
            ),
            SizedBox(
              height: 22,
              child: _passCtrl.text.isNotEmpty
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
                      child: _StrengthBar(strength: _strength(_passCtrl.text)),
                    )
                  : null,
            ),
            _TermsRow(
              agreed: _agreed,
              onToggle: () => setState(() {
                _agreed = !_agreed;
                _signupError = null;
              }),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _PrimaryBtn(
                    label: 'Sign Up',
                    icon: Icons.person_add_alt_1_rounded,
                    loading: _loading,
                    onTap: _signUp,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _GuestBtn(
                    label: 'Skip Sign Up',
                    loading: _loading,
                    onTap: _continueAsGuest,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const _OrDivider(),
            const SizedBox(height: 10),
            _GoogleBtn(loading: _loading, onTap: _loginWithGoogle),
            const SizedBox(height: 12),
            _SwitchPrompt(
              question: 'Already have an account? ',
              action: 'Login',
              onTap: () => _switchTo(true),
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Shared widgets
// ═════════════════════════════════════════════════════════════════════════════

/// Raised glass card used behind the login form.
class _Card3D extends StatelessWidget {
  const _Card3D({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFFFFF), Color(0xFFFFF7F1)],
        ),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.white, width: 1.5),
        boxShadow: [
          const BoxShadow(color: _kEdge, offset: Offset(0, 5)),
          BoxShadow(
            color: _kOrange.withValues(alpha: 0.18),
            blurRadius: 26,
            offset: const Offset(0, 14),
          ),
          const BoxShadow(
            color: Colors.white,
            blurRadius: 8,
            offset: Offset(-3, -3),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Floating, gently rotating image illustration with a ground shadow.
class _Illustration extends StatelessWidget {
  const _Illustration({
    required this.asset,
    required this.width,
    required this.height,
    required this.fallbackIcon,
    required this.anim,
  });

  final String asset;
  final double width;
  final double height;
  final IconData fallbackIcon;
  final Animation<double> anim;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: AnimatedBuilder(
        animation: anim,
        builder: (context, _) {
          final t = Curves.easeInOut.transform(anim.value);
          return Stack(
            alignment: Alignment.bottomCenter,
            children: [
              // Ground shadow shrinks as the image floats up
              Positioned(
                bottom: 0,
                child: Container(
                  width: width * (0.62 - 0.08 * t),
                  height: 12,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(40),
                    boxShadow: [
                      BoxShadow(
                        color: _kOrangeEdge.withValues(alpha: 0.28 - 0.08 * t),
                        blurRadius: 14,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Transform.translate(
                  offset: Offset(0, -8 * t),
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.0012)
                      ..rotateY((t - 0.5) * 0.16)
                      ..rotateX(-(t - 0.5) * 0.05),
                    child: asset.isEmpty
                        ? Icon(
                            fallbackIcon,
                            size: math.min(width, height) * 0.6,
                            color: _kOrange,
                          )
                        : Image.asset(
                            asset,
                            width: width,
                            height: height - 8,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => Icon(
                              fallbackIcon,
                              size: math.min(width, height) * 0.6,
                              color: _kOrange,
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

class _BrandLogo extends StatelessWidget {
  const _BrandLogo();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 12,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Image.asset(
              'assets/images/doormartLogo.jpeg',
              width: 76,
              height: 76,
              fit: BoxFit.cover,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Doormart',
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w900,
                color: _kTextDark,
                letterSpacing: -0.6,
                height: 1.0,
                shadows: [
                  Shadow(
                    color: Color(0x33000000),
                    blurRadius: 6,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFFF8A3D), Color(0xFFE8541A)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: const [
                  BoxShadow(color: _kOrangeEdge, offset: Offset(0, 3)),
                ],
              ),
              child: const Text(
                'Delivery',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ── Bottom decoration ─────────────────────────────────────────────────────────
class _BottomDecor extends StatelessWidget {
  const _BottomDecor({required this.isLogin});
  final bool isLogin;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 120,
      child: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _WavePainter())),
          if (isLogin) ...[
            const Positioned(
              left: 2,
              bottom: 6,
              child: Text('🥬', style: TextStyle(fontSize: 46)),
            ),
            const Positioned(
              left: 32,
              bottom: 0,
              child: Text('🍅', style: TextStyle(fontSize: 42)),
            ),
            const Positioned(
              right: 58,
              bottom: 0,
              child: Text('🫑', style: TextStyle(fontSize: 44)),
            ),
            const Positioned(
              right: 4,
              bottom: 4,
              child: Text('🍌', style: TextStyle(fontSize: 50)),
            ),
          ] else
            const Positioned(
              right: 4,
              bottom: 0,
              child: Text('🌿', style: TextStyle(fontSize: 48)),
            ),
        ],
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final back = Path()
      ..moveTo(0, size.height * 0.45)
      ..quadraticBezierTo(
        size.width * 0.3,
        size.height * 0.15,
        size.width * 0.6,
        size.height * 0.45,
      )
      ..quadraticBezierTo(
        size.width * 0.85,
        size.height * 0.68,
        size.width,
        size.height * 0.4,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      back,
      Paint()..color = const Color(0xFFFFB878).withValues(alpha: 0.45),
    );

    final front = Path()
      ..moveTo(0, size.height * 0.72)
      ..quadraticBezierTo(
        size.width * 0.35,
        size.height * 0.5,
        size.width * 0.65,
        size.height * 0.78,
      )
      ..quadraticBezierTo(
        size.width * 0.85,
        size.height * 0.92,
        size.width,
        size.height * 0.7,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      front,
      Paint()..color = const Color(0xFFFF9A4D).withValues(alpha: 0.5),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ── Labels, fields, small widgets ─────────────────────────────────────────────
class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        text,
        style: const TextStyle(
          color: _kTextDark,
          fontSize: 14.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// Raised pill-shaped input.
class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.hint,
    required this.icon,
    this.keyboardType,
    this.obscure = false,
    this.suffix,
    this.onChanged,
    this.validator,
  });

  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final TextInputType? keyboardType;
  final bool obscure;
  final Widget? suffix;
  final ValueChanged<String>? onChanged;
  final String? Function(String?)? validator;

  @override
  Widget build(BuildContext context) {
    return FormField<String>(
      initialValue: controller.text,
      validator: validator == null ? null : (_) => validator!(controller.text),
      builder: (field) {
        final errorText = field.errorText;
        final hasError = errorText != null && errorText.isNotEmpty;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFFFFFFF), Color(0xFFF8F1EC)],
                ),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(
                  color: hasError ? _kRed : Colors.white,
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: hasError ? _kRed.withValues(alpha: 0.22) : _kEdge,
                    offset: const Offset(0, 3),
                  ),
                  BoxShadow(
                    color: (hasError ? _kRed : _kOrangeEdge)
                        .withValues(alpha: 0.12),
                    blurRadius: 12,
                    offset: const Offset(0, 7),
                  ),
                  const BoxShadow(
                    color: Colors.white,
                    blurRadius: 5,
                    offset: Offset(-2, -2),
                  ),
                ],
              ),
              child: TextField(
                controller: controller,
                keyboardType: keyboardType,
                obscureText: obscure,
                onChanged: (value) {
                  field.didChange(value);
                  onChanged?.call(value);
                },
                style: const TextStyle(
                  color: _kTextDark,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
                decoration: InputDecoration(
                  hintText: hint,
                  hintStyle: const TextStyle(
                    color: _kTextMid,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: 14,
                    horizontal: 14,
                  ),
                  prefixIcon: Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Icon(
                      icon,
                      color: hasError ? _kRed : _kTextDark,
                      size: 22,
                    ),
                  ),
                  prefixIconConstraints: const BoxConstraints(minWidth: 48),
                  suffixIcon: suffix,
                ),
              ),
            ),
            if (hasError)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 12, 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 1.5),
                      child: Icon(
                        Icons.error_outline_rounded,
                        color: _kRed,
                        size: 14,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        errorText,
                        style: const TextStyle(
                          color: _kRed,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onDismiss});
  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _kRed.withValues(alpha: 0.45),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: _kRed.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.error_outline_rounded,
              color: _kRed,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFF991B1B),
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
          InkWell(
            onTap: onDismiss,
            borderRadius: BorderRadius.circular(12),
            child: const Padding(
              padding: EdgeInsets.all(2),
              child: Icon(
                Icons.close_rounded,
                color: Color(0xFF991B1B),
                size: 18,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EyeToggle extends StatelessWidget {
  const _EyeToggle({required this.obscure, required this.onToggle});
  final bool obscure;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(
        obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        color: _kTextDark,
        size: 22,
      ),
      onPressed: onToggle,
    );
  }
}

class _LinkBtn extends StatelessWidget {
  const _LinkBtn({required this.label, required this.color, this.onTap});
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: color,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 13.5,
          color: color,
        ),
      ),
    );
  }
}

class _StrengthBar extends StatelessWidget {
  const _StrengthBar({required this.strength});
  final int strength;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (strength) {
      1 => ('Weak', _kRed),
      2 => ('Fair', const Color(0xFFF59E0B)),
      _ => ('Strong', _kGreen),
    };

    return Row(
      children: [
        Expanded(
          child: Row(
            children: List.generate(3, (i) {
              final filled = i < strength;
              return Expanded(
                child: Container(
                  margin: EdgeInsets.only(right: i < 2 ? 6 : 0),
                  height: 5,
                  decoration: BoxDecoration(
                    color: filled ? color : const Color(0xFFE5E5EA),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              );
            }),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _OrDivider extends StatelessWidget {
  const _OrDivider();

  @override
  Widget build(BuildContext context) {
    final line = Expanded(
      child: Container(height: 1, color: _kTextMid.withValues(alpha: 0.25)),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          line,
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14),
            child: Text(
              'Or continue with',
              style: TextStyle(
                color: _kTextDark,
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          line,
        ],
      ),
    );
  }
}

/// Generic 3D pill button that sinks when pressed.
class _Pill3D extends StatefulWidget {
  const _Pill3D({
    required this.height,
    required this.edgeColor,
    required this.decoration,
    required this.child,
    required this.onTap,
    this.shadowColor,
  });

  final double height;
  final Color edgeColor;
  final BoxDecoration decoration;
  final Widget child;
  final VoidCallback? onTap;
  final Color? shadowColor;

  @override
  State<_Pill3D> createState() => _Pill3DState();
}

class _Pill3DState extends State<_Pill3D> {
  bool _down = false;
  static const double _depth = 5;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => setState(() => _down = true) : null,
      onTapUp: enabled
          ? (_) {
              setState(() => _down = false);
              widget.onTap!();
            }
          : null,
      onTapCancel: () => setState(() => _down = false),
      child: SizedBox(
        width: double.infinity,
        height: widget.height + _depth,
        child: Stack(
          children: [
            // Bottom edge / base
            Positioned(
              left: 0,
              right: 0,
              top: _depth,
              height: widget.height,
              child: Container(
                decoration: BoxDecoration(
                  color: widget.edgeColor,
                  borderRadius: BorderRadius.circular(30),
                  boxShadow: [
                    BoxShadow(
                      color: (widget.shadowColor ?? Colors.black).withValues(
                        alpha: 0.28,
                      ),
                      blurRadius: 14,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
              ),
            ),
            // Face
            AnimatedPositioned(
              duration: const Duration(milliseconds: 80),
              left: 0,
              right: 0,
              top: _down ? _depth - 1 : 0,
              height: widget.height,
              child: Container(
                decoration: widget.decoration,
                child: Center(child: widget.child),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PrimaryBtn extends StatelessWidget {
  const _PrimaryBtn({
    required this.label,
    required this.icon,
    required this.loading,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _Pill3D(
      height: 56,
      edgeColor: loading ? const Color(0xFFBDBDBD) : _kOrangeEdge,
      shadowColor: _kOrange,
      onTap: loading ? null : onTap,
      decoration: BoxDecoration(
        gradient: loading
            ? null
            : const LinearGradient(
                colors: [Color(0xFFFF9A52), Color(0xFFE8541A)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
        color: loading ? const Color(0xFFE0E0E0) : null,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.35),
          width: 1.2,
        ),
      ),
      child: loading
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                valueColor: AlwaysStoppedAnimation(Colors.white),
              ),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: Colors.white, size: 24),
                const SizedBox(width: 10),
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    shadows: [
                      Shadow(
                        color: Color(0x44000000),
                        blurRadius: 4,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _GoogleBtn extends StatelessWidget {
  const _GoogleBtn({required this.loading, required this.onTap});
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _Pill3D(
      height: 50,
      edgeColor: _kEdge,
      onTap: loading ? null : onTap,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Colors.white, Color(0xFFF8F1EC)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.white, width: 1.2),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ShaderMask(
            shaderCallback: (r) => const LinearGradient(
              colors: [
                Color(0xFF4285F4),
                Color(0xFFEA4335),
                Color(0xFFFBBC05),
                Color(0xFF34A853),
              ],
            ).createShader(r),
            child: const Text(
              'G',
              style: TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(width: 12),
          const Text(
            'Continue with Google',
            style: TextStyle(
              color: _kTextDark,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _CloudSkipButton extends StatefulWidget {
  const _CloudSkipButton({required this.loading, required this.onTap});

  final bool loading;
  final VoidCallback onTap;

  @override
  State<_CloudSkipButton> createState() => _CloudSkipButtonState();
}

class _CloudSkipButtonState extends State<_CloudSkipButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: widget.loading ? null : (_) => setState(() => _down = true),
      onTapUp: widget.loading
          ? null
          : (_) {
              setState(() => _down = false);
              HapticFeedback.selectionClick();
              widget.onTap();
            },
      onTapCancel: () => setState(() => _down = false),
      child: AnimatedScale(
        scale: _down ? 0.93 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: SizedBox(
          width: 104,
          height: 52,
          child: CustomPaint(
            painter: const _CloudPainter(),
            child: const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Skip',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.1,
                    ),
                  ),
                  SizedBox(width: 3),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    color: Colors.white,
                    size: 11,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CloudPainter extends CustomPainter {
  const _CloudPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final leftLobe = Path()
      ..addOval(
        Rect.fromCircle(center: Offset(w * 0.27, h * 0.56), radius: h * 0.28),
      );
    final topLobe = Path()
      ..addOval(
        Rect.fromCircle(center: Offset(w * 0.49, h * 0.36), radius: h * 0.33),
      );
    final rightLobe = Path()
      ..addOval(
        Rect.fromCircle(center: Offset(w * 0.73, h * 0.50), radius: h * 0.27),
      );
    final base = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.10, h * 0.46, w * 0.80, h * 0.42),
          Radius.circular(h * 0.21),
        ),
      );

    var cloud = Path.combine(PathOperation.union, base, leftLobe);
    cloud = Path.combine(PathOperation.union, cloud, topLobe);
    cloud = Path.combine(PathOperation.union, cloud, rightLobe);

    // 3D warm shadow underneath
    final shadowPaint = Paint()
      ..color = _kOrangeEdge.withValues(alpha: 0.38)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    canvas.save();
    canvas.translate(0, 4);
    canvas.drawPath(cloud, shadowPaint);
    canvas.restore();

    // Rich orange shaded gradient fill
    final fillPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFFFF9A44),
          Color(0xFFF26522),
          Color(0xFFD94412),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawPath(cloud, fillPaint);

    // Subtle luminous highlight border
    final strokePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawPath(cloud, strokePaint);
  }

  @override
  bool shouldRepaint(_CloudPainter oldDelegate) => false;
}

class _GuestBtn extends StatelessWidget {
  const _GuestBtn({
    required this.loading,
    required this.onTap,
    this.label = 'Continue as Guest',
  });
  final bool loading;
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    return _Pill3D(
      height: 56,
      edgeColor: const Color(0xFFF6C9A8),
      shadowColor: _kOrange,
      onTap: loading ? null : onTap,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFFFFF), Color(0xFFFFF1E6)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: _kOrange.withValues(alpha: 0.7), width: 1.4),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.person_outline_rounded,
              color: _kTextDark,
              size: 20,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _kTextDark,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SwitchPrompt extends StatelessWidget {
  const _SwitchPrompt({
    required this.question,
    required this.action,
    required this.onTap,
  });
  final String question, action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: GestureDetector(
        onTap: onTap,
        child: RichText(
          text: TextSpan(
            style: const TextStyle(fontSize: 15),
            children: [
              TextSpan(
                text: question,
                style: const TextStyle(
                  color: _kTextDark,
                  fontWeight: FontWeight.w500,
                ),
              ),
              TextSpan(
                text: action,
                style: const TextStyle(
                  color: _kOrangeDeep,
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Terms ─────────────────────────────────────────────────────────────────────
class _TermsRow extends StatelessWidget {
  const _TermsRow({required this.agreed, required this.onToggle});
  final bool agreed;
  final VoidCallback onToggle;

  void _showPolicySheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return DraggableScrollableSheet(
          initialChildSize: 0.86,
          minChildSize: 0.55,
          maxChildSize: 0.96,
          builder: (context, scrollController) {
            return Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Terms of Service & Privacy Policy',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                color: _kTextDark,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => Navigator.pop(sheetContext),
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: _kOrangeLight,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.close_rounded,
                                color: _kOrange,
                                size: 20,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: ListView(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                        children: const [
                          _PolicyBlock(
                            title: 'Terms of Service',
                            body:
                                'By using Doormart, you agree to use the app responsibly, provide accurate information, and comply with applicable laws. Orders, offers, availability, and delivery times may change based on stock, location, and operational conditions.',
                          ),
                          _PolicyBlock(
                            title: 'Account Responsibility',
                            body:
                                'You are responsible for keeping your login details secure and for any activity carried out under your account. Please notify support immediately if you suspect unauthorised access.',
                          ),
                          _PolicyBlock(
                            title: 'Privacy Policy',
                            body:
                                'We collect the information needed to process orders, deliver items, provide support, and improve the service. This includes name, phone number, email, delivery address, and order history.',
                          ),
                          _PolicyBlock(
                            title: 'How We Use Data',
                            body:
                                'Your information helps us fulfil orders, coordinate delivery, communicate order updates, prevent fraud, and support product improvements. We do not sell your personal data.',
                          ),
                          _PolicyBlock(
                            title: 'Sharing & Security',
                            body:
                                'We only share information with trusted service providers and delivery personnel when required to complete your order or operate the app. We use reasonable safeguards, but no system is completely secure.',
                          ),
                          _PolicyBlock(
                            title: 'Updates',
                            body:
                                'We may update these terms and the privacy policy from time to time. Continued use of the app after updates means you accept the revised terms.',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    const linkStyle = TextStyle(
      color: _kOrangeDeep,
      fontWeight: FontWeight.w800,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: onToggle,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                gradient: agreed
                    ? const LinearGradient(
                        colors: [Color(0xFFFF9A52), Color(0xFFE8541A)],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      )
                    : const LinearGradient(
                        colors: [Colors.white, Color(0xFFF8F1EC)],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: agreed ? Colors.transparent : _kBorder,
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: agreed ? _kOrangeEdge : _kEdge,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: agreed
                  ? const Icon(
                      Icons.check_rounded,
                      color: Colors.white,
                      size: 20,
                    )
                  : null,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: const TextStyle(
                  color: _kTextDark,
                  fontSize: 14,
                  height: 1.45,
                  fontWeight: FontWeight.w500,
                ),
                children: [
                  const TextSpan(text: 'I agree to the '),
                  TextSpan(
                    text: 'Terms & Conditions',
                    style: linkStyle,
                    recognizer: TapGestureRecognizer()
                      ..onTap = () => _showPolicySheet(context),
                  ),
                  const TextSpan(text: ' and\n'),
                  TextSpan(
                    text: 'Privacy Policy',
                    style: linkStyle,
                    recognizer: TapGestureRecognizer()
                      ..onTap = () => _showPolicySheet(context),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PolicyBlock extends StatelessWidget {
  const _PolicyBlock({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFDFDFD),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8E8E8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: _kTextDark,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style: TextStyle(
              fontSize: 13,
              height: 1.6,
              color: Colors.black.withValues(alpha: 0.70),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
