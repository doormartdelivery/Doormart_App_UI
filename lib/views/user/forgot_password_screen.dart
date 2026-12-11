import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/utils/validators.dart';
import '../../providers/app_state.dart';

const _kOrange = Color(0xFFE8541A);
const _kOrangeDeep = Color(0xFFB83A0B);
const _kBg = Color(0xFFFFF8F2);
const _kCard = Colors.white;
const _kTextDark = Color(0xFF2B1308);
const _kTextMid = Color(0xFF7A6F6A);
const _kBorder = Color(0xFFF3E4D8);
const _kRed = Color(0xFFEF4444);

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});
  static const routeName = '/forgot-password';

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _identifierFieldKey = GlobalKey<FormFieldState<String>>();
  final _identifierCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _otpSent = false;
  bool _obscurePass = true;
  bool _obscureConfirm = true;
  bool _loading = false;
  String? _error;
  String? _infoMessage;
  late final AnimationController _motionController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _identifierCtrl.dispose();
    _otpCtrl.dispose();
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    _motionController.dispose();
    super.dispose();
  }

  String get _identifier => _identifierCtrl.text.trim();

  String get _normalizedIdentifier {
    final value = _identifier;
    if (value.contains('@')) return value.toLowerCase();
    return Validators.normalizePhone(value);
  }

  Future<void> _sendOtp() async {
    if (!(_identifierFieldKey.currentState?.validate() ?? false)) return;
    final wasResend = _otpSent;
    setState(() {
      _loading = true;
      _error = null;
      _infoMessage = null;
    });
    try {
      await context.read<AppState>().sendPasswordResetOtp(
        identifier: _normalizedIdentifier,
      );
      if (!mounted) return;
      setState(() {
        _otpSent = true;
        _infoMessage = wasResend
            ? 'A new 6-digit OTP has been sent to your registered email.'
            : 'A 6-digit OTP has been sent to your registered email.';
      });
      HapticFeedback.mediumImpact();
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _error = e
            .toString()
            .replaceFirst(RegExp(r'^(Exception|Bad state):\s*'), '')
            .trim(),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resetPassword() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await context.read<AppState>().resetPasswordWithOtp(
        identifier: _normalizedIdentifier,
        otp: _otpCtrl.text.trim(),
        password: _passCtrl.text.trim(),
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password reset successfully')),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _error = e
            .toString()
            .replaceFirst(RegExp(r'^(Exception|Bad state):\s*'), '')
            .trim(),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: Stack(
        children: [
          // Warm cream-to-peach ambient futuristic backdrop
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFFFFBF7),
                  Color(0xFFFFF2E6),
                  Color(0xFFFFE7D3),
                ],
              ),
            ),
          ),
          Positioned(
            top: -90,
            right: -70,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    _kOrange.withValues(alpha: 0.22),
                    _kOrange.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -110,
            left: -80,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFFFF8F52).withValues(alpha: 0.20),
                    const Color(0xFFFF8F52).withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ForgotPasswordAppBar(),
                    const SizedBox(height: 18),
                    // 3D Extruded Futuristic Hero Card
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(26),
                        boxShadow: [
                          BoxShadow(
                            color: _kOrangeDeep.withValues(alpha: 0.30),
                            blurRadius: 24,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: Stack(
                        children: [
                          Positioned.fill(
                            top: 6,
                            child: Container(
                              decoration: BoxDecoration(
                                color: _kOrangeDeep,
                                borderRadius: BorderRadius.circular(26),
                              ),
                            ),
                          ),
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 5),
                            padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [
                                  Color(0xFFD9450F),
                                  Color(0xFFFF6A2A),
                                  Color(0xFFFF8A4C),
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(25),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.28),
                                width: 1.2,
                              ),
                            ),
                            child: Row(
                              children: [
                                AnimatedBuilder(
                                  animation: _motionController,
                                  builder: (context, child) {
                                    final t = Curves.easeInOut.transform(
                                      _motionController.value,
                                    );
                                    final floatY =
                                        math.sin(t * math.pi) * -3.5;
                                    return Transform.translate(
                                      offset: Offset(0, floatY),
                                      child: Transform(
                                        alignment: Alignment.center,
                                        transform: Matrix4.identity()
                                          ..setEntry(3, 2, 0.0018)
                                          ..rotateY(-0.12 + (t * 0.24))
                                          ..rotateX(0.05 - (t * 0.10)),
                                        child: SizedBox(
                                          width: 68,
                                          height: 68,
                                          child: Stack(
                                            alignment: Alignment.center,
                                            children: [
                                              Transform.rotate(
                                                angle: t * math.pi * 2,
                                                child: Container(
                                                  width: 66,
                                                  height: 66,
                                                  decoration: BoxDecoration(
                                                    shape: BoxShape.circle,
                                                    border: Border.all(
                                                      color: Colors.white
                                                          .withValues(
                                                            alpha: 0.35,
                                                          ),
                                                      width: 1.5,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              Container(
                                                width: 56,
                                                height: 56,
                                                decoration: BoxDecoration(
                                                  gradient:
                                                      const LinearGradient(
                                                        begin:
                                                            Alignment.topLeft,
                                                        end: Alignment
                                                            .bottomRight,
                                                        colors: [
                                                          Color(0x55FFFFFF),
                                                          Color(0x18FFFFFF),
                                                        ],
                                                      ),
                                                  borderRadius:
                                                      BorderRadius.circular(18),
                                                  border: Border.all(
                                                    color: Colors.white
                                                        .withValues(
                                                          alpha: 0.55,
                                                        ),
                                                    width: 1.4,
                                                  ),
                                                  boxShadow: const [
                                                    BoxShadow(
                                                      color: Color(0x44000000),
                                                      blurRadius: 12,
                                                      offset: Offset(0, 7),
                                                    ),
                                                  ],
                                                ),
                                                child: const Icon(
                                                  Icons.lock_reset_rounded,
                                                  color: Colors.white,
                                                  size: 29,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                                const SizedBox(width: 15),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(
                                            alpha: 0.18,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                          border: Border.all(
                                            color: Colors.white.withValues(
                                              alpha: 0.30,
                                            ),
                                          ),
                                        ),
                                        child: const Text(
                                          'SECURE RECOVERY',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 1.1,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 7),
                                      const Text(
                                        'Reset your password',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 20,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: -0.3,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        _otpSent
                                            ? 'Enter the 6-digit OTP and set a strong new password.'
                                            : 'Verify via email or mobile OTP to regain instant access.',
                                        style: const TextStyle(
                                          color: Colors.white70,
                                          fontSize: 12.5,
                                          height: 1.35,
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
                    ),
                    const SizedBox(height: 18),
                    _StepCard(otpSent: _otpSent),
                    const SizedBox(height: 18),
                    // 3D Elevated Glass Form Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.96),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: _kBorder, width: 1.2),
                        boxShadow: [
                          BoxShadow(
                            color: _kOrangeDeep.withValues(alpha: 0.08),
                            blurRadius: 24,
                            offset: const Offset(0, 12),
                          ),
                          const BoxShadow(
                            color: Color(0x0A000000),
                            blurRadius: 8,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                _FieldLabel('Registered email or mobile number'),
                const SizedBox(height: 8),
                _Field(
                  fieldKey: _identifierFieldKey,
                  controller: _identifierCtrl,
                  hint: 'Enter your email or mobile number',
                  icon: Icons.alternate_email_rounded,
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) => Validators.emailOrPhone(
                    v,
                    emptyMessage: 'Enter your email or mobile number',
                    invalidMessage: 'Enter a valid email or mobile number',
                  ),
                ),
                const SizedBox(height: 16),
                if (_otpSent) ...[
                  _FieldLabel('OTP'),
                  const SizedBox(height: 8),
                  _Field(
                    controller: _otpCtrl,
                    hint: 'Enter the OTP sent to your registered email',
                    icon: Icons.pin_rounded,
                    keyboardType: TextInputType.number,
                    validator: (v) =>
                        Validators.requiredText(v, message: 'Enter the OTP'),
                  ),
                  const SizedBox(height: 16),
                  _FieldLabel('New password'),
                  const SizedBox(height: 8),
                  _Field(
                    controller: _passCtrl,
                    hint: 'Create a new password',
                    icon: Icons.lock_rounded,
                    obscure: _obscurePass,
                    suffix: IconButton(
                      icon: Icon(
                        _obscurePass
                            ? Icons.visibility_off_rounded
                            : Icons.visibility_rounded,
                        color: _kTextMid,
                      ),
                      onPressed: () =>
                          setState(() => _obscurePass = !_obscurePass),
                    ),
                    validator: (v) {
                      final basic = Validators.password(
                        v,
                        minLength: 8,
                        message: 'Enter a new password',
                      );
                      if (basic != null) return basic;
                      final password = v!.trim();
                      if (!RegExp(r'[A-Za-z]').hasMatch(password) ||
                          !RegExp(r'\d').hasMatch(password)) {
                        return 'Use at least 8 characters with a letter and number';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  _FieldLabel('Confirm password'),
                  const SizedBox(height: 8),
                  _Field(
                    controller: _confirmCtrl,
                    hint: 'Re-enter your new password',
                    icon: Icons.lock_outline_rounded,
                    obscure: _obscureConfirm,
                    suffix: IconButton(
                      icon: Icon(
                        _obscureConfirm
                            ? Icons.visibility_off_rounded
                            : Icons.visibility_rounded,
                        color: _kTextMid,
                      ),
                      onPressed: () =>
                          setState(() => _obscureConfirm = !_obscureConfirm),
                    ),
                    validator: (v) {
                      final required = Validators.requiredText(
                        v,
                        message: 'Confirm your password',
                      );
                      if (required != null) return required;
                      if (v != _passCtrl.text) return 'Passwords do not match';
                      return null;
                    },
                  ),
                ],
                if (_infoMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFF22C55E).withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      _infoMessage!,
                      style: const TextStyle(
                        color: Color(0xFF15803D),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  _ErrorBanner(message: _error!),
                ],
                const SizedBox(height: 24),
                _PrimaryBtn(
                  label: _otpSent ? 'Reset Password' : 'Send OTP',
                  icon: _otpSent
                      ? Icons.lock_reset_rounded
                      : Icons.send_rounded,
                  loading: _loading,
                  onTap: _otpSent ? _resetPassword : _sendOtp,
                ),
                if (_otpSent) ...[
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton(
                        onPressed: _loading
                            ? null
                            : () {
                                setState(() {
                                  _otpSent = false;
                                  _otpCtrl.clear();
                                  _passCtrl.clear();
                                  _confirmCtrl.clear();
                                  _error = null;
                                  _infoMessage = null;
                                });
                              },
                        child: const Text('Change email / mobile'),
                      ),
                      TextButton(
                        onPressed: _loading ? null : _sendOtp,
                        child: const Text('Resend OTP'),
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
            ),
          ),
        ],
      ),
    );
  }
}

class _ForgotPasswordAppBar extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        GestureDetector(
          onTap: () => Navigator.maybePop(context),
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: _kCard,
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .07),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Icon(
              Icons.chevron_left_rounded,
              size: 26,
              color: _kTextDark,
            ),
          ),
        ),
        const SizedBox(width: 14),
        const Text(
          'Forgot password',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: _kTextDark,
            letterSpacing: -.4,
          ),
        ),
      ],
    );
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard({required this.otpSent});
  final bool otpSent;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(
      color: _kCard,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _kBorder),
    ),
    child: Row(
      children: [
        _Step(number: '1', label: 'Identify', active: !otpSent),
        Expanded(
          child: Container(height: 2, color: otpSent ? _kOrange : _kBorder),
        ),
        _Step(number: '2', label: 'Verify & reset', active: otpSent),
      ],
    ),
  );
}

class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.label,
    required this.active,
  });
  final String number;
  final String label;
  final bool active;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      CircleAvatar(
        radius: 15,
        backgroundColor: active ? _kOrange : _kBorder,
        child: Text(
          number,
          style: TextStyle(
            color: active ? Colors.white : _kTextMid,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      const SizedBox(height: 5),
      Text(
        label,
        style: TextStyle(
          fontSize: 11,
          color: active ? _kOrange : _kTextMid,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontWeight: FontWeight.w800,
      color: _kTextDark,
      fontSize: 14,
    ),
  );
}

class _Field extends StatelessWidget {
  const _Field({
    this.fieldKey,
    required this.controller,
    required this.hint,
    required this.icon,
    this.keyboardType,
    this.obscure = false,
    this.suffix,
    this.validator,
  });
  final GlobalKey<FormFieldState<String>>? fieldKey;
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final TextInputType? keyboardType;
  final bool obscure;
  final Widget? suffix;
  final String? Function(String?)? validator;

  @override
  Widget build(BuildContext context) {
    return FormField<String>(
      key: fieldKey,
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
                  colors: [Color(0xFFFFFFFF), Color(0xFFFFF8F2)],
                ),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: hasError ? _kRed : _kBorder,
                  width: 1.4,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (hasError ? _kRed : _kOrange).withValues(alpha: 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: TextField(
                controller: controller,
                obscureText: obscure,
                keyboardType: keyboardType,
                onChanged: field.didChange,
                style: const TextStyle(
                  color: _kTextDark,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  hintText: hint,
                  hintStyle: const TextStyle(
                    color: _kTextMid,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  prefixIcon: Icon(
                    icon,
                    color: hasError ? _kRed : _kOrange,
                    size: 20,
                  ),
                  suffixIcon: suffix,
                ),
              ),
            ),
            if (hasError)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 8, 2),
                child: Text(
                  errorText,
                  style: const TextStyle(
                    color: _kRed,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});
  final String message;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFFEF2F2),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _kRed.withValues(alpha: 0.35)),
    ),
    child: Row(
      children: [
        const Icon(Icons.error_outline_rounded, color: _kRed, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            message,
            style: const TextStyle(
              color: Color(0xFF991B1B),
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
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
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      color: _kOrangeDeep,
      boxShadow: [
        BoxShadow(
          color: _kOrange.withValues(alpha: 0.32),
          blurRadius: 16,
          offset: const Offset(0, 8),
        ),
      ],
    ),
    padding: const EdgeInsets.only(bottom: 4),
    child: Container(
      height: 52,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFF7A2E), _kOrange],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: loading ? null : onTap,
          borderRadius: BorderRadius.circular(18),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (loading)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: Colors.white,
                  ),
                )
              else
                Icon(icon, color: Colors.white, size: 20),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
