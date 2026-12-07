import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../providers/app_state.dart';
import '../../services/app_update_service.dart';
import 'login_screen.dart';
import '../../features/delivery/screens/delivery_home_screen.dart';
import '../../features/delivery/screens/delivery_status_screen.dart';
import '../admin/admin_dashboard_screen.dart';
import '../super_admin/super_admin_dashboard_screen.dart';
import '../vendor/vendor_dashboard_screen.dart';
import 'user_home_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  static const routeName = '/splash';

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final VideoPlayerController _controller;
  late final Future<void> _videoInitFuture;
  late final AnimationController _motionController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat(reverse: true);
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _controller =
        VideoPlayerController.asset('assets/animations/doormart_splash.mp4')
          ..setLooping(true)
          ..setVolume(0.0);
    _videoInitFuture = _controller.initialize().then((_) => _controller.play());
  }

  @override
  void dispose() {
    _controller.dispose();
    _motionController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = context.watch<AppState>();
    if (_navigated || !state.initialized) return;
    _navigated = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      // Single navigation path: _finishStartup performs the optional update
      // check and then routes to the role-specific dashboard exactly once.
      await _finishStartup(state);
    });
  }

  Future<void> _finishStartup(AppState state) async {
    final update = await AppUpdateService(
      apiService: state.apiService,
    ).checkForUpdate();
    if (!mounted) return;
    if (update != null) {
      final shouldLeaveSplash = await showDialog<bool>(
        context: context,
        barrierDismissible: !update.forceUpdate,
        builder: (dialogContext) => PopScope(
          canPop: !update.forceUpdate,
          child: _PremiumUpdateDialog(
            update: update,
            onLater: () => Navigator.pop(dialogContext, false),
            onUpdate: () async {
              await AppUpdateService(
                apiService: state.apiService,
              ).openStore(update);
              if (dialogContext.mounted) Navigator.pop(dialogContext, true);
            },
          ),
        ),
      );
      if (update.forceUpdate || shouldLeaveSplash == true) return;
    }

    if (!mounted) return;
    final approvalStatus = (state.user?.approvalStatus ?? 'approved')
        .toLowerCase();
    final target = switch (state.user?.role) {
      'delivery_person' =>
        approvalStatus == 'approved'
            ? const DeliveryHomeScreen()
            : const DeliveryStatusScreen(),
      'admin' => const AdminDashboardScreen(),
      'vendor' => const VendorDashboardScreen(),
      'super_admin' => const SuperAdminDashboardScreen(),
      'user' => const UserHomeScreen(),
      _ => const LoginScreen(),
    };
    Navigator.of(
      context,
    ).pushReplacement(MaterialPageRoute(builder: (_) => target));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFFFFFBF8), Color(0xFFFFF1EA)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: AnimatedBuilder(
                  animation: _motionController,
                  builder: (context, child) {
                    final value = Curves.easeInOut.transform(
                      _motionController.value,
                    );
                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned(
                          top: 70 + (value * 16),
                          right: -45,
                          child: _GlowOrb(
                            size: 180,
                            color: const Color(0xFFFFB08D).withValues(
                              alpha: 0.24,
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 70 - (value * 12),
                          left: -55,
                          child: _GlowOrb(
                            size: 210,
                            color: const Color(0xFFFFD6C5).withValues(
                              alpha: 0.35,
                            ),
                          ),
                        ),
                        Transform.translate(
                          offset: Offset(0, -5 + (value * 10)),
                          child: child,
                        ),
                      ],
                    );
                  },
                  child: FutureBuilder<void>(
                    future: _videoInitFuture,
                    builder: (context, snapshot) {
                      final ready =
                          snapshot.connectionState == ConnectionState.done &&
                          _controller.value.isInitialized &&
                          !_controller.value.hasError;
                      return Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 158,
                            height: 158,
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.90),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFFFFD8C8),
                                width: 2,
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x22E8541A),
                                  blurRadius: 30,
                                  spreadRadius: 5,
                                ),
                              ],
                            ),
                            child: ClipOval(
                              child: ready
                                  ? VideoPlayer(_controller)
                                  : Image.asset(
                                      'assets/images/doormartLogo.jpeg',
                                      fit: BoxFit.cover,
                                    ),
                            ),
                          ),
                          const SizedBox(height: 28),
                          const Text(
                            'DoorMart',
                            style: TextStyle(
                              color: Color(0xFF1F2937),
                              fontSize: 34,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -1.2,
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'DELIVERY',
                            style: TextStyle(
                              color: Color(0xFFE8541A),
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 4.2,
                            ),
                          ),
                          const SizedBox(height: 22),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Color(0xFFE8541A),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                'Preparing your delivery',
                                style: TextStyle(
                                  color: Colors.black.withValues(alpha: 0.55),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Powered by',
                      style: TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Image.asset(
                      'assets/images/least_action_company.png',
                      height: 58,
                      fit: BoxFit.contain,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GlowOrb extends StatelessWidget {
  const _GlowOrb({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
          boxShadow: [
            BoxShadow(color: color, blurRadius: 40, spreadRadius: 12),
          ],
        ),
      ),
    );
  }
}

class _PremiumUpdateDialog extends StatefulWidget {
  const _PremiumUpdateDialog({
    required this.update,
    required this.onLater,
    required this.onUpdate,
  });

  final AppUpdateInfo update;
  final VoidCallback onLater;
  final VoidCallback onUpdate;

  @override
  State<_PremiumUpdateDialog> createState() => _PremiumUpdateDialogState();
}

class _PremiumUpdateDialogState extends State<_PremiumUpdateDialog>
    with TickerProviderStateMixin {
  late final AnimationController _entryCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 680),
  )..forward();

  late final AnimationController _loopCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  late final Animation<double> _cardScale = CurvedAnimation(
    parent: _entryCtrl,
    curve: Curves.easeOutBack,
  );

  late final Animation<double> _contentFade = CurvedAnimation(
    parent: _entryCtrl,
    curve: const Interval(0.25, 1.0, curve: Curves.easeOutCubic),
  );

  @override
  void dispose() {
    _entryCtrl.dispose();
    _loopCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final update = widget.update;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20),
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.86, end: 1.0).animate(_cardScale),
        child: FadeTransition(
          opacity: CurvedAnimation(parent: _entryCtrl, curve: Curves.easeOut),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(30),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.85),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFE8541A).withValues(alpha: 0.24),
                  blurRadius: 34,
                  offset: const Offset(0, 16),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.16),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: AnimatedBuilder(
              animation: _loopCtrl,
              builder: (context, _) {
                final t = _loopCtrl.value;
                final floatY = math.sin(t * 2 * math.pi) * 4.5;
                final arrowShift = math.sin(t * 2 * math.pi) * 3.5;
                final pulse1 = t;
                final pulse2 = (t + 0.5) % 1.0;

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // ── Animated Hero Header ───────────────────────────────
                    Container(
                      width: double.infinity,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Color(0xFFFF7833),
                            Color(0xFFE8541A),
                            Color(0xFFC1380C),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: Stack(
                        children: [
                          Positioned(
                            top: -28,
                            right: -24,
                            child: Container(
                              width: 120,
                              height: 120,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withValues(alpha: 0.10),
                              ),
                            ),
                          ),
                          Positioned(
                            bottom: -36,
                            left: -20,
                            child: Container(
                              width: 96,
                              height: 96,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withValues(alpha: 0.08),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(22, 20, 22, 24),
                            child: Column(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.32,
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 7,
                                        height: 7,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: update.forceUpdate
                                              ? const Color(0xFFFDE047)
                                              : const Color(0xFF4ADE80),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        update.forceUpdate
                                            ? 'REQUIRED UPDATE'
                                            : 'NEW UPDATE AVAILABLE',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 0.9,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 18),
                                SizedBox(
                                  width: 108,
                                  height: 108,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      _PulseRing(progress: pulse1),
                                      _PulseRing(progress: pulse2),
                                      Transform.translate(
                                        offset: Offset(0, floatY),
                                        child: Stack(
                                          clipBehavior: Clip.none,
                                          children: [
                                            Container(
                                              width: 76,
                                              height: 76,
                                              padding: const EdgeInsets.all(5),
                                              decoration: BoxDecoration(
                                                color: Colors.white,
                                                borderRadius:
                                                    BorderRadius.circular(23),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: Colors.black
                                                        .withValues(
                                                          alpha: 0.22,
                                                        ),
                                                    blurRadius: 18,
                                                    offset: const Offset(0, 8),
                                                  ),
                                                ],
                                              ),
                                              child: ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(18),
                                                child: Image.asset(
                                                  'assets/images/doormartLogo.jpeg',
                                                  fit: BoxFit.cover,
                                                ),
                                              ),
                                            ),
                                            Positioned(
                                              top: -6,
                                              right: -6,
                                              child: Container(
                                                width: 28,
                                                height: 28,
                                                decoration: BoxDecoration(
                                                  gradient:
                                                      const LinearGradient(
                                                        colors: [
                                                          Color(0xFFFDE047),
                                                          Color(0xFFF59E0B),
                                                        ],
                                                        begin:
                                                            Alignment.topLeft,
                                                        end: Alignment
                                                            .bottomRight,
                                                      ),
                                                  shape: BoxShape.circle,
                                                  border: Border.all(
                                                    color: Colors.white,
                                                    width: 2,
                                                  ),
                                                  boxShadow: [
                                                    BoxShadow(
                                                      color: Colors.black
                                                          .withValues(
                                                            alpha: 0.18,
                                                          ),
                                                      blurRadius: 6,
                                                      offset: const Offset(
                                                        0,
                                                        2,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                child: const Icon(
                                                  Icons.rocket_launch_rounded,
                                                  color: Color(0xFF7C2D12),
                                                  size: 14,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  'A Fresh DoorMart is Ready!',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 21,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  update.forceUpdate
                                      ? 'Update now to continue shopping with the latest fixes and improvements.'
                                      : 'Enjoy faster browsing, smoother checkout, and new improvements.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.88),
                                    fontSize: 13,
                                    height: 1.38,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // ── Body & Actions ─────────────────────────────────────
                    FadeTransition(
                      opacity: _contentFade,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: _VersionPill(
                                    label: 'CURRENT',
                                    version: update.currentVersion,
                                    muted: true,
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  child: Transform.translate(
                                    offset: Offset(arrowShift, 0),
                                    child: Container(
                                      width: 34,
                                      height: 34,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFFF0EB),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: const Color(0xFFFFD5C6),
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.arrow_forward_rounded,
                                        color: Color(0xFFE8541A),
                                        size: 18,
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: _VersionPill(
                                    label: 'NEW VERSION',
                                    version: update.latestVersion,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF8F5),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: const Color(0xFFFFE4D9),
                                ),
                              ),
                              child: const Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceAround,
                                children: [
                                  _UpdateHighlight(
                                    icon: Icons.bolt_rounded,
                                    label: 'Faster',
                                  ),
                                  _UpdateHighlight(
                                    icon: Icons.auto_awesome_rounded,
                                    label: 'Smoother UI',
                                  ),
                                  _UpdateHighlight(
                                    icon: Icons.verified_rounded,
                                    label: 'Bug Fixes',
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),
                            _ShimmerUpdateButton(
                              shimmerProgress: t,
                              enabled: update.hasStoreUrl,
                              label: update.hasStoreUrl
                                  ? 'Update Now'
                                  : 'Store link unavailable',
                              onPressed: update.hasStoreUrl
                                  ? widget.onUpdate
                                  : null,
                            ),
                            if (!update.forceUpdate) ...[
                              const SizedBox(height: 10),
                              TextButton(
                                onPressed: widget.onLater,
                                style: TextButton.styleFrom(
                                  foregroundColor: const Color(0xFF6B7280),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                    vertical: 8,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: const Text(
                                  'Maybe later',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _PulseRing extends StatelessWidget {
  const _PulseRing({required this.progress});
  final double progress;

  @override
  Widget build(BuildContext context) {
    final size = 74.0 + (34.0 * progress);
    final opacity = (1.0 - progress).clamp(0.0, 1.0) * 0.42;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withValues(alpha: opacity),
          width: 2.2,
        ),
      ),
    );
  }
}

class _UpdateHighlight extends StatelessWidget {
  const _UpdateHighlight({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: const Color(0xFFE8541A)),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFF4B5563),
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _ShimmerUpdateButton extends StatelessWidget {
  const _ShimmerUpdateButton({
    required this.shimmerProgress,
    required this.enabled,
    required this.label,
    required this.onPressed,
  });

  final double shimmerProgress;
  final bool enabled;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final sweep = (shimmerProgress * 2.6) - 0.8;
    return Container(
      width: double.infinity,
      height: 54,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: enabled
              ? const [Color(0xFFFF7A1A), Color(0xFFE8541A), Color(0xFFD63E0E)]
              : const [Color(0xFFE5E7EB), Color(0xFFD1D5DB)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: enabled
            ? [
                BoxShadow(
                  color: const Color(0xFFE8541A).withValues(alpha: 0.38),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ]
            : const [],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (enabled)
              IgnorePointer(
                child: FractionallySizedBox(
                  alignment: Alignment(sweep, 0),
                  widthFactor: 0.35,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.white.withValues(alpha: 0.0),
                          Colors.white.withValues(alpha: 0.24),
                          Colors.white.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onPressed,
                borderRadius: BorderRadius.circular(18),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.system_update_rounded,
                      color: enabled ? Colors.white : const Color(0xFF6B7280),
                      size: 21,
                    ),
                    const SizedBox(width: 9),
                    Text(
                      label,
                      style: TextStyle(
                        color: enabled ? Colors.white : const Color(0xFF6B7280),
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.2,
                      ),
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

class _VersionPill extends StatelessWidget {
  const _VersionPill({
    required this.label,
    required this.version,
    this.muted = false,
  });
  final String label;
  final String version;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: muted ? const Color(0xFFF3F4F6) : const Color(0xFFFFF0EB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: muted ? const Color(0xFFE5E7EB) : const Color(0xFFFFD5C6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFF8A9490),
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'v$version',
            style: TextStyle(
              color: muted ? const Color(0xFF374151) : const Color(0xFFE8541A),
              fontSize: 15,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}
