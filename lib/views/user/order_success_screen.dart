import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/utils/network_image_url.dart';
import '../../models/order_model.dart';
import '../../models/product_model.dart';
import '../../providers/app_state.dart';
import '../user/login_screen.dart';
import '../user/my_orders_screen.dart';
import '../user/user_home_screen.dart';

const _brand = Color(0xFFE8541A);
const _brandSoft = Color(0xFFFF8A4C);
const _ink = Color(0xFF16161D);
const _green = Color(0xFF16A34A);

class OrderSuccessScreen extends StatelessWidget {
  const OrderSuccessScreen({super.key});

  static const routeName = '/order-success';

  /// Plays a multi-stage 3D confirmation celebration between checkout/payment
  /// and the order confirmation summary screen.
  static Future<void> navigateWithAnimation(BuildContext context) {
    return Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 380),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (context, animation, secondaryAnimation) =>
            const _OrderConfirmingTransitionScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final fade = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: fade,
            child: AnimatedBuilder(
              animation: fade,
              builder: (context, child) => Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.001)
                  ..rotateX((1 - fade.value) * 0.18)
                  ..scaleByDouble(
                    0.94 + 0.06 * fade.value,
                    0.94 + 0.06 * fade.value,
                    1.0,
                    1.0,
                  ),
                child: child,
              ),
              child: child,
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFF8F4),
      body: Stack(
        children: [
          const Positioned.fill(child: _PremiumBackground()),
          SafeArea(
            child: Consumer<AppState>(
              builder: (context, state, _) {
                final confirmedOrders = state.lastCheckoutOrders.isNotEmpty
                    ? state.lastCheckoutOrders
                    : (state.orders.isEmpty
                          ? const <OrderModel>[]
                          : [state.orders.first]);
                final latest = confirmedOrders.isEmpty
                    ? null
                    : confirmedOrders.first;
                final totalItems = confirmedOrders.fold<int>(
                  0,
                  (sum, order) => sum + _quantity(order),
                );
                final subtotal = confirmedOrders.fold<double>(
                  0,
                  (sum, order) => sum + _subtotal(order),
                );
                final deliveryFee = confirmedOrders.fold<double>(
                  0,
                  (sum, order) => sum + order.deliveryFee,
                );
                final gst = confirmedOrders.fold<double>(
                  0,
                  (sum, order) => sum + order.gstAmount,
                );
                final grandTotal = confirmedOrders.fold<double>(
                  0,
                  (sum, order) => sum + order.total,
                );
                return SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _Hero3D(
                        imageUrl: latest != null && latest.products.isNotEmpty
                            ? latest.products.first.imageUrl
                            : null,
                      ),
                      const SizedBox(height: 6),

                      // Title
                      _Tilt3DEntrance(
                        delayMs: 500,
                        child: Column(
                          children: [
                            ShaderMask(
                              shaderCallback: (rect) => const LinearGradient(
                                colors: [Color(0xFF111118), Color(0xFF3A2A24)],
                              ).createShader(rect),
                              child: const Text(
                                'Order Confirmed',
                                style: TextStyle(
                                  fontSize: 32,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                  letterSpacing: -0.8,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Your order is on the way',
                              style: TextStyle(
                                fontSize: 14,
                                color: Color(0xFF8A8A94),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFFECFDF5), Color(0xFFD1FAE5)],
                                ),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: const Color(0xFF86EFAC),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: _green.withValues(alpha: 0.18),
                                    blurRadius: 14,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.bolt_rounded,
                                    color: _green,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Arriving in ${_estimatedDelivery()}',
                                    style: const TextStyle(
                                      color: Color(0xFF15803D),
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 26),

                      if (confirmedOrders.isNotEmpty) ...[
                        _Tilt3DEntrance(
                          delayMs: 640,
                          child: _SectionCard(
                            title: 'Items ordered',
                            icon: Icons.shopping_bag_outlined,
                            child: Column(
                              children: [
                                for (
                                  var index = 0;
                                  index < confirmedOrders.length;
                                  index++
                                ) ...[
                                  _OrderDetailsCard(
                                    order: confirmedOrders[index],
                                  ),
                                  if (index != confirmedOrders.length - 1)
                                    const SizedBox(height: 14),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                      ],

                      _Tilt3DEntrance(
                        delayMs: 780,
                        child: _SectionCard(
                          title: 'Order details',
                          icon: Icons.receipt_long_outlined,
                          child: Column(
                            children: [
                              _SummaryRow(
                                label: 'Items',
                                value: '$totalItems',
                              ),
                              const SizedBox(height: 12),
                              _SummaryRow(
                                label:
                                    'Order ID${confirmedOrders.length > 1 ? 's' : ''}',
                                value: confirmedOrders.isEmpty
                                    ? '—'
                                    : confirmedOrders
                                          .map((order) => order.displayOrderId)
                                          .join(', '),
                              ),
                              const SizedBox(height: 12),
                              _SummaryRow(
                                label: 'Payment',
                                value: latest?.paymentMethod == 'cod'
                                    ? 'Cash on delivery'
                                    : 'Paid online',
                              ),
                              const SizedBox(height: 12),
                              _SummaryRow(
                                label: 'Delivering to',
                                value: (latest?.customerAddress ?? '').isNotEmpty
                                    ? latest!.customerAddress
                                    : (latest?.address ?? '').isNotEmpty
                                    ? latest!.address
                                    : '—',
                                maxLines: 8,
                              ),
                              const SizedBox(height: 12),
                              _SummaryRow(
                                label: 'Estimated delivery',
                                value: _estimatedDelivery(),
                              ),
                              if (confirmedOrders.isNotEmpty) ...[
                                const Divider(height: 28),
                                _PriceRow(label: 'Subtotal', value: subtotal),
                                const SizedBox(height: 8),
                                _PriceRow(
                                  label: 'Delivery fee',
                                  value: deliveryFee,
                                ),
                                const SizedBox(height: 8),
                                _PriceRow(label: 'GST', value: gst),
                                const Divider(height: 28),
                                _PriceRow(
                                  label: 'Total paid / payable',
                                  value: grandTotal,
                                  emphasize: true,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 32),

                      _Tilt3DEntrance(
                        delayMs: 920,
                        child: _PremiumButton(
                          label: 'Return to Home',
                          icon: Icons.home_rounded,
                          primary: true,
                          onTap: () => Navigator.pushNamedAndRemoveUntil(
                            context,
                            UserHomeScreen.routeName,
                            (route) => false,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      _Tilt3DEntrance(
                        delayMs: 1020,
                        child: _PremiumButton(
                          label: 'Track My Order',
                          icon: Icons.local_shipping_outlined,
                          primary: false,
                          onTap: () {
                            Navigator.pushNamedAndRemoveUntil(
                              context,
                              MyOrdersScreen.routeName,
                              (route) =>
                                  route.settings.name ==
                                  UserHomeScreen.routeName,
                            );
                          },
                        ),
                      ),
                      if (state.isGuest) ...[
                        const SizedBox(height: 16),
                        _Tilt3DEntrance(
                          delayMs: 1120,
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFFFFF5F0), Color(0xFFFFEADF)],
                              ),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: _brand.withValues(alpha: 0.25),
                              ),
                            ),
                            child: Column(
                              children: [
                                const Text(
                                  'Create an account to manage your orders and enjoy a faster checkout next time.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: Color(0xFF4A4A5A),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextButton(
                                  onPressed: () => Navigator.pushNamed(
                                    context,
                                    LoginScreen.routeName,
                                  ),
                                  child: const Text(
                                    'Create an account',
                                    style: TextStyle(
                                      color: _brand,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],

                      const SizedBox(height: 18),

                      const _Tilt3DEntrance(
                        delayMs: 1220,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.verified_rounded,
                              color: Color(0xFF2EAA5A),
                              size: 16,
                            ),
                            SizedBox(width: 6),
                            Text(
                              'Your order has been confirmed successfully',
                              style: TextStyle(
                                fontSize: 13,
                                color: Color(0xFF2EAA5A),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  String _estimatedDelivery() {
    return '30–40 mins';
  }

  static int _quantity(OrderModel order) =>
      order.quantities.fold<int>(0, (sum, value) => sum + value);

  static double _subtotal(OrderModel order) {
    var total = 0.0;
    for (var index = 0; index < order.products.length; index++) {
      final quantity = index < order.quantities.length
          ? order.quantities[index]
          : 1;
      total += order.products[index].price * quantity;
    }
    return total;
  }
}

// ─── Premium animated background ─────────────────────────────────────────────

class _PremiumBackground extends StatefulWidget {
  const _PremiumBackground();

  @override
  State<_PremiumBackground> createState() => _PremiumBackgroundState();
}

class _PremiumBackgroundState extends State<_PremiumBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  )..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFF3EA), Color(0xFFFFFAF7), Color(0xFFF7F9FB)],
        ),
      ),
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) => CustomPaint(
            painter: _OrbsPainter(progress: _ctrl.value),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _OrbsPainter extends CustomPainter {
  const _OrbsPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final a = progress * math.pi * 2;
    void orb(Offset c, double r, Color color) {
      final paint = Paint()
        ..color = color
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 70);
      canvas.drawCircle(c, r, paint);
    }

    orb(
      Offset(
        size.width * 0.15 + math.cos(a) * 30,
        size.height * 0.12 + math.sin(a) * 26,
      ),
      120,
      _brand.withValues(alpha: 0.20),
    );
    orb(
      Offset(
        size.width * 0.92 + math.sin(a * 1.3) * 26,
        size.height * 0.30 + math.cos(a * 1.3) * 34,
      ),
      110,
      const Color(0xFF22C55E).withValues(alpha: 0.13),
    );
    orb(
      Offset(
        size.width * 0.30 + math.cos(a * 0.8) * 40,
        size.height * 0.78 + math.sin(a * 0.8) * 30,
      ),
      130,
      const Color(0xFFF59E0B).withValues(alpha: 0.14),
    );
  }

  @override
  bool shouldRepaint(_OrbsPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

// ─── 3D hero ─────────────────────────────────────────────────────────────────

class _Hero3D extends StatefulWidget {
  const _Hero3D({this.imageUrl});

  final String? imageUrl;

  @override
  State<_Hero3D> createState() => _Hero3DState();
}

class _Hero3DState extends State<_Hero3D> with TickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 7000),
  )..repeat();
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  late final AnimationController _release = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );
  double _drag = 0;
  double _dragFrom = 0;
  bool _hapticFired = false;

  @override
  void initState() {
    super.initState();
    _release.addListener(() {
      setState(() {
        _drag = _dragFrom * (1 - Curves.elasticOut.transform(_release.value));
      });
    });
    _enter.addListener(() {
      if (!_hapticFired && _enter.value >= 0.4) {
        _hapticFired = true;
        HapticFeedback.mediumImpact();
      }
    });
    _enter.forward();
  }

  @override
  void dispose() {
    _loop.dispose();
    _enter.dispose();
    _release.dispose();
    super.dispose();
  }

  List<Widget> _orbit(double t, double e, bool front) {
    final items = <Widget>[
      const _OrbitBadge(icon: Icons.shopping_bag_rounded, color: _brand),
      const _OrbitBadge(icon: Icons.local_shipping_rounded, color: _green),
      const _OrbitBadge(
        icon: Icons.inventory_2_rounded,
        color: Color(0xFFF59E0B),
      ),
      widget.imageUrl != null
          ? _OrbitBadge(
              icon: Icons.star_rounded,
              color: const Color(0xFF3B82F6),
              image: widget.imageUrl,
            )
          : const _OrbitBadge(
              icon: Icons.favorite_rounded,
              color: Color(0xFFEC4899),
            ),
    ];
    final out = <Widget>[];
    final appear = Curves.easeOut.transform(((e - 0.35) / 0.5).clamp(0.0, 1.0));
    for (var i = 0; i < items.length; i++) {
      final a = t * math.pi * 2 + i * math.pi / 2;
      final z = math.sin(a);
      if ((z >= 0) != front) continue;
      final depth = (z + 1) / 2;
      final radius = 118.0 * appear;
      out.add(
        Transform.translate(
          offset: Offset(math.cos(a) * radius, z * 26 - 4),
          child: Transform.scale(
            scale: 0.74 + 0.30 * depth,
            child: Opacity(
              opacity: (0.5 + 0.5 * depth) * appear,
              child: items[i],
            ),
          ),
        ),
      );
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => _release.stop(),
      onHorizontalDragUpdate: (d) {
        setState(() => _drag = (_drag + d.delta.dx * 0.014).clamp(-1.3, 1.3));
      },
      onHorizontalDragEnd: (_) {
        _dragFrom = _drag;
        _release.forward(from: 0);
      },
      child: SizedBox(
        height: 290,
        width: double.infinity,
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: Listenable.merge([_loop, _enter]),
            builder: (context, _) {
              final t = _loop.value;
              final e = _enter.value;
              final pop = Curves.elasticOut.transform((e / 0.7).clamp(0.0, 1.0));
              final lift = math.sin(t * math.pi * 2) * 7;
              final rotY = math.sin(t * math.pi * 2) * 0.34 + _drag;
              final rotX = math.cos(t * math.pi * 2) * 0.10;
              final checkP = Curves.easeOutCubic.transform(
                ((e - 0.35) / 0.4).clamp(0.0, 1.0),
              );

              final layers = <Widget>[];
              const depthLayers = 9;
              for (var i = depthLayers; i >= 1; i--) {
                layers.add(
                  Transform.translate(
                    offset: Offset(-math.sin(rotY) * i * 1.7, i * 0.9),
                    child: Container(
                      width: 140,
                      height: 140,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color.lerp(
                          const Color(0xFF166534),
                          const Color(0xFF14532D),
                          i / depthLayers,
                        ),
                      ),
                    ),
                  ),
                );
              }

              final shineX = -170 + 340 * ((t * 2.0) % 1.0);

              final face = Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF4ADE80),
                      Color(0xFF22C55E),
                      Color(0xFF15803D),
                    ],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.85),
                    width: 4,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: _green.withValues(alpha: 0.35),
                      blurRadius: 30,
                      offset: const Offset(0, 16),
                    ),
                  ],
                ),
                child: ClipOval(
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        margin: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.35),
                            width: 2,
                          ),
                        ),
                      ),
                      CustomPaint(
                        size: const Size(66, 66),
                        painter: _CheckPainter(progress: checkP),
                      ),
                      Positioned.fill(
                        child: Transform.translate(
                          offset: Offset(shineX, 0),
                          child: Transform(
                            transform: Matrix4.skewX(-0.35),
                            alignment: Alignment.center,
                            child: Align(
                              alignment: Alignment.center,
                              child: Container(
                                width: 34,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      Colors.white.withValues(alpha: 0),
                                      Colors.white.withValues(alpha: 0.35),
                                      Colors.white.withValues(alpha: 0),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
              layers.add(face);

              final medallion = Transform.scale(
                scale: 0.2 + 0.8 * pop,
                child: Transform.translate(
                  offset: Offset(0, lift),
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.0016)
                      ..rotateX(rotX)
                      ..rotateY(rotY),
                    child: Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: layers,
                    ),
                  ),
                ),
              );

              return Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 230 + math.sin(t * math.pi * 4) * 8,
                    height: 230 + math.sin(t * math.pi * 4) * 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          const Color(0xFF22C55E).withValues(alpha: 0.22 * pop.clamp(0, 1)),
                          const Color(0xFF22C55E).withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                  _RippleRing(progress: ((e - 0.4) / 0.6).clamp(0.0, 1.0)),
                  _RippleRing(progress: ((e - 0.55) / 0.45).clamp(0.0, 1.0)),
                  // Ground shadow that breathes with the float.
                  Positioned(
                    bottom: 22,
                    child: Container(
                      width: 120 - lift * 1.5,
                      height: 14,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(100),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: (0.20 - lift * 0.006).clamp(0.05, 0.3),
                            ),
                            blurRadius: 20,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                    ),
                  ),
                  ..._orbit(t, e, false),
                  medallion,
                  ..._orbit(t, e, true),
                  IgnorePointer(
                    child: CustomPaint(
                      size: const Size(320, 290),
                      painter: _ConfirmationBurstPainter(
                        progress: ((e - 0.35) / 0.65).clamp(0.0, 1.0),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  const _CheckPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * 0.14, size.height * 0.54)
      ..lineTo(size.width * 0.40, size.height * 0.78)
      ..lineTo(size.width * 0.88, size.height * 0.26);
    final metric = path.computeMetrics().first;
    final extracted = metric.extractPath(0, metric.length * progress);
    canvas.drawPath(
      extracted.shift(const Offset(0, 3)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawPath(
      extracted,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _OrbitBadge extends StatelessWidget {
  const _OrbitBadge({required this.icon, required this.color, this.image});

  final IconData icon;
  final Color color;
  final String? image;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 50,
      height: 50,
      padding: image != null ? const EdgeInsets.all(6) : EdgeInsets.zero,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: color.withValues(alpha: 0.18)),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.30),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.9),
            blurRadius: 2,
            offset: const Offset(-1, -1),
          ),
        ],
      ),
      child: image != null
          ? ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: _OrderImage(imageUrl: image!),
            )
          : Icon(icon, color: color, size: 25),
    );
  }
}

// ─── Entrance animation with 3D tilt ─────────────────────────────────────────

class _Tilt3DEntrance extends StatefulWidget {
  const _Tilt3DEntrance({required this.delayMs, required this.child});

  final int delayMs;
  final Widget child;

  @override
  State<_Tilt3DEntrance> createState() => _Tilt3DEntranceState();
}

class _Tilt3DEntranceState extends State<_Tilt3DEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 760),
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _ctrl,
    curve: Curves.easeOutCubic,
  );

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(Duration(milliseconds: widget.delayMs), () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curve,
      child: widget.child,
      builder: (context, child) {
        final v = _curve.value;
        return Opacity(
          opacity: v.clamp(0.0, 1.0),
          child: Transform(
            alignment: Alignment.topCenter,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..translateByDouble(0.0, (1 - v) * 40, 0.0, 1.0)
              ..rotateX((1 - v) * 0.45),
            child: child,
          ),
        );
      },
    );
  }
}

// ─── Premium button ──────────────────────────────────────────────────────────

class _PremiumButton extends StatefulWidget {
  const _PremiumButton({
    required this.label,
    required this.icon,
    required this.onTap,
    required this.primary,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool primary;

  @override
  State<_PremiumButton> createState() => _PremiumButtonState();
}

class _PremiumButtonState extends State<_PremiumButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shine = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  )..repeat();
  bool _down = false;

  @override
  void dispose() {
    _shine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primary = widget.primary;
    final radius = BorderRadius.circular(primary ? 30 : 22);
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: () {
        HapticFeedback.selectionClick();
        widget.onTap();
      },
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: _down ? 1 : 0),
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        builder: (context, press, child) => Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.002)
            ..rotateX(press * 0.18)
            ..scaleByDouble(1 - press * 0.04, 1 - press * 0.04, 1.0, 1.0),
          child: child,
        ),
        child: Container(
          width: double.infinity,
          height: primary ? 58 : 52,
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: primary
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [_brandSoft, _brand, Color(0xFFC63F0C)],
                  )
                : null,
            color: primary ? null : Colors.white,
            border: primary
                ? null
                : Border.all(color: _brand.withValues(alpha: 0.7), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: _brand.withValues(alpha: primary ? 0.40 : 0.12),
                blurRadius: primary ? 24 : 14,
                offset: Offset(0, primary ? 12 : 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (primary)
                  AnimatedBuilder(
                    animation: _shine,
                    builder: (context, _) => Positioned.fill(
                      child: FractionallySizedBox(
                        alignment: Alignment(-1.6 + 3.2 * _shine.value, 0),
                        widthFactor: 0.25,
                        child: Transform(
                          transform: Matrix4.skewX(-0.4),
                          alignment: Alignment.center,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.white.withValues(alpha: 0),
                                  Colors.white.withValues(alpha: 0.28),
                                  Colors.white.withValues(alpha: 0),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      widget.icon,
                      color: primary ? Colors.white : _brand,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      widget.label,
                      style: TextStyle(
                        fontSize: primary ? 17 : 15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.2,
                        color: primary ? Colors.white : _brand,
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
  }
}

// ─── Cards & rows ────────────────────────────────────────────────────────────

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.maxLines = 2,
  });

  final String label;
  final String value;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 4,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              color: Color(0xFF999999),
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(
          flex: 5,
          child: Text(
            value,
            textAlign: TextAlign.right,
            softWrap: true,
            maxLines: maxLines,
            style: const TextStyle(
              fontSize: 14,
              color: _ink,
              fontWeight: FontWeight.w700,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white,
            _brand.withValues(alpha: 0.28),
            Colors.white,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: _brand.withValues(alpha: 0.10),
            blurRadius: 30,
            offset: const Offset(0, 16),
          ),
          const BoxShadow(
            color: Color(0x12000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(1.4),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(25),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: 0.96),
                  const Color(0xFFFFFAF7).withValues(alpha: 0.92),
                ],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFFFFF0EB), Color(0xFFFFD9C8)],
                        ),
                        borderRadius: BorderRadius.circular(13),
                        boxShadow: [
                          BoxShadow(
                            color: _brand.withValues(alpha: 0.22),
                            blurRadius: 10,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: Icon(icon, color: _brand, size: 22),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: _ink,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                child,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OrderDetailsCard extends StatelessWidget {
  const _OrderDetailsCard({required this.order});

  final OrderModel order;

  @override
  Widget build(BuildContext context) {
    final storeName = order.vendorStoreName.trim().isNotEmpty
        ? order.vendorStoreName.trim()
        : (order.vendorId == 'main' ? 'DoorMart Store' : 'Store order');
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBF9),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFFE0D2)),
        boxShadow: [
          BoxShadow(
            color: _brand.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.storefront_outlined, color: _brand, size: 19),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  storeName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                  ),
                ),
              ),
              Text(
                order.displayOrderId,
                style: const TextStyle(
                  color: Color(0xFF8A8A8A),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (var index = 0; index < order.products.length; index++) ...[
            _OrderItemRow(
              product: order.products[index],
              quantity: index < order.quantities.length
                  ? order.quantities[index]
                  : 1,
            ),
            if (index != order.products.length - 1) const Divider(height: 18),
          ],
          const Divider(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Store order total',
                style: TextStyle(
                  color: Color(0xFF777777),
                  fontWeight: FontWeight.w600,
                ),
              ),
              _CountUpText(
                value: order.total,
                style: const TextStyle(
                  color: _brand,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OrderItemRow extends StatelessWidget {
  const _OrderItemRow({required this.product, required this.quantity});

  final ProductModel product;
  final int quantity;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.10),
                blurRadius: 10,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 50,
              height: 50,
              child: _OrderThumb(imageUrl: product.imageUrl),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                product.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Qty $quantity × Rs ${product.price.toStringAsFixed(2)}',
                style: const TextStyle(color: Color(0xFF777777), fontSize: 12),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          'Rs ${(product.price * quantity).toStringAsFixed(2)}',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
        ),
      ],
    );
  }
}

class _CountUpText extends StatelessWidget {
  const _CountUpText({required this.value, required this.style});

  final double value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value),
      duration: const Duration(milliseconds: 1400),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) =>
          Text('Rs ${v.toStringAsFixed(2)}', style: style),
    );
  }
}

class _PriceRow extends StatelessWidget {
  const _PriceRow({
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  final String label;
  final double value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            color: emphasize ? _ink : const Color(0xFF777777),
            fontWeight: emphasize ? FontWeight.w900 : FontWeight.w600,
            fontSize: emphasize ? 16 : 14,
          ),
        ),
        _CountUpText(
          value: value,
          style: TextStyle(
            color: emphasize ? _brand : _ink,
            fontWeight: FontWeight.w900,
            fontSize: emphasize ? 20 : 14,
          ),
        ),
      ],
    );
  }
}

class _OrderImage extends StatelessWidget {
  const _OrderImage({required this.imageUrl});

  final String imageUrl;

  @override
  Widget build(BuildContext context) {
    final normalized = NetworkImageUrl.normalize(imageUrl);
    const fallback = Icon(Icons.delivery_dining, size: 28, color: _brand);
    if (normalized.startsWith('http')) {
      return Image.network(
        normalized,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => fallback,
      );
    }
    if (normalized.startsWith('assets/')) {
      return Image.asset(
        normalized,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => fallback,
      );
    }
    return fallback;
  }
}

class _OrderThumb extends StatelessWidget {
  const _OrderThumb({required this.imageUrl});

  final String imageUrl;

  @override
  Widget build(BuildContext context) {
    final normalized = NetworkImageUrl.normalize(imageUrl);
    if (normalized.startsWith('http')) {
      return Image.network(
        normalized,
        fit: BoxFit.cover,
        width: 50,
        height: 50,
      );
    }
    if (normalized.startsWith('assets/')) {
      return Image.asset(normalized, fit: BoxFit.cover, width: 50, height: 50);
    }
    return const ColoredBox(
      color: Color(0xFFF1F1F1),
      child: Center(
        child: Icon(
          Icons.image_not_supported_outlined,
          color: Color(0xFF999999),
          size: 18,
        ),
      ),
    );
  }
}

// ─── Confirming transition screen ────────────────────────────────────────────

class _OrderConfirmingTransitionScreen extends StatefulWidget {
  const _OrderConfirmingTransitionScreen();

  @override
  State<_OrderConfirmingTransitionScreen> createState() =>
      _OrderConfirmingTransitionScreenState();
}

class _OrderConfirmingTransitionScreenState
    extends State<_OrderConfirmingTransitionScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  bool _confirmedHapticFired = false;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(() {
      if (!_confirmedHapticFired && _ctrl.value >= 0.45) {
        _confirmedHapticFired = true;
        HapticFeedback.heavyImpact();
      }
    });
    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && !_navigated && mounted) {
        _navigated = true;
        Navigator.of(context).pushReplacement(
          PageRouteBuilder<void>(
            transitionDuration: const Duration(milliseconds: 520),
            pageBuilder: (context, animation, secondaryAnimation) =>
                const OrderSuccessScreen(),
            transitionsBuilder:
                (context, animation, secondaryAnimation, child) {
                  final curved = CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  );
                  return FadeTransition(
                    opacity: curved,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.05),
                        end: Offset.zero,
                      ).animate(curved),
                      child: child,
                    ),
                  );
                },
          ),
        );
      }
    });
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) {
            final t = _ctrl.value;
            const flipAt = 0.45;
            final confirmed = t >= flipAt;
            final checkProgress = ((t - flipAt) / 0.22).clamp(0.0, 1.0);
            final burstProgress = ((t - flipAt) / 0.5).clamp(0.0, 1.0);
            final bgT = ((t - 0.40) / 0.25).clamp(0.0, 1.0);
            final step1Done = t >= 0.20;
            final step2Done = t >= 0.50;
            final step3Done = t >= 0.78;

            // Coin flip: spins several turns, lands face-forward.
            final spin = Curves.easeInOutCubic.transform(
              (t / 0.7).clamp(0.0, 1.0),
            );
            final angle = spin * math.pi * 6;
            final backFace = math.cos(angle) < 0;
            final bob = math.sin(t * math.pi * 8) * 5 * (1 - spin * 0.6);
            final landPop = confirmed
                ? 0.88 + 0.12 * Curves.easeOutBack.transform(checkProgress)
                : 1.0;
            final accent = confirmed ? const Color(0xFF22C55E) : _brand;
            final accentDark = confirmed
                ? const Color(0xFF14532D)
                : const Color(0xFF9A3412);

            final coinLayers = <Widget>[];
            for (var i = 10; i >= 1; i--) {
              coinLayers.add(
                Transform.translate(
                  offset: Offset(0, i * 0.0),
                  child: Container(
                    width: 112,
                    height: 112,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color.lerp(accentDark, accent, 1 - i / 10),
                    ),
                  ),
                ),
              );
            }
            coinLayers.add(
              Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: confirmed
                        ? const [Color(0xFF4ADE80), Color(0xFF15803D)]
                        : const [_brandSoft, Color(0xFFC63F0C)],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.85),
                    width: 3.5,
                  ),
                ),
                child: Transform.scale(
                  scaleX: backFace ? -1 : 1,
                  child: Icon(
                    confirmed
                        ? Icons.check_rounded
                        : Icons.shopping_bag_rounded,
                    color: Colors.white,
                    size: confirmed ? 62 : 48,
                  ),
                ),
              ),
            );

            return Stack(
              fit: StackFit.expand,
              children: [
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color.lerp(
                          const Color(0xFFFFF5EE),
                          const Color(0xFFECFDF5),
                          bgT,
                        )!,
                        Color.lerp(
                          const Color(0xFFFFE8D6),
                          const Color(0xFFF8FAFC),
                          bgT,
                        )!,
                      ],
                    ),
                  ),
                ),
                CustomPaint(
                  painter: _AmbientSparklesPainter(
                    progress: t,
                    confirmed: confirmed,
                  ),
                ),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 280,
                          height: 260,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              if (confirmed) ...[
                                _RippleRing(
                                  progress: ((t - flipAt) / 0.45).clamp(0.0, 1.0),
                                ),
                                _RippleRing(
                                  progress: ((t - flipAt - 0.08) / 0.45).clamp(
                                    0.0,
                                    1.0,
                                  ),
                                ),
                                _RippleRing(
                                  progress: ((t - flipAt - 0.16) / 0.45).clamp(
                                    0.0,
                                    1.0,
                                  ),
                                ),
                                CustomPaint(
                                  size: const Size(280, 260),
                                  painter: _ConfirmationBurstPainter(
                                    progress: burstProgress,
                                  ),
                                ),
                              ],
                              Container(
                                width: 170 + (math.sin(t * math.pi * 6) * 6),
                                height: 170 + (math.sin(t * math.pi * 6) * 6),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: RadialGradient(
                                    colors: [
                                      accent.withValues(alpha: 0.22),
                                      accent.withValues(alpha: 0),
                                    ],
                                  ),
                                ),
                              ),
                              if (!confirmed)
                                SizedBox(
                                  width: 148,
                                  height: 148,
                                  child: Transform.rotate(
                                    angle: t * math.pi * 8,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 3,
                                      value: 0.30,
                                      strokeCap: StrokeCap.round,
                                      valueColor: AlwaysStoppedAnimation(
                                        _brand.withValues(alpha: 0.55),
                                      ),
                                    ),
                                  ),
                                ),
                              Transform.translate(
                                offset: Offset(0, bob),
                                child: Transform.scale(
                                  scale: landPop,
                                  child: Transform(
                                    alignment: Alignment.center,
                                    transform: Matrix4.identity()
                                      ..setEntry(3, 2, 0.0016)
                                      ..rotateX(-0.12)
                                      ..rotateY(angle),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        boxShadow: [
                                          BoxShadow(
                                            color: accent.withValues(alpha: 0.40),
                                            blurRadius: 30,
                                            offset: const Offset(0, 16),
                                          ),
                                        ],
                                      ),
                                      child: Stack(
                                        alignment: Alignment.center,
                                        children: coinLayers,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 320),
                          transitionBuilder: (child, anim) => FadeTransition(
                            opacity: anim,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0, 0.18),
                                end: Offset.zero,
                              ).animate(anim),
                              child: child,
                            ),
                          ),
                          child: Column(
                            key: ValueKey<bool>(confirmed),
                            children: [
                              Text(
                                confirmed
                                    ? 'Order Confirmed!'
                                    : 'Confirming Your Order...',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 27,
                                  fontWeight: FontWeight.w900,
                                  color: _ink,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                confirmed
                                    ? 'Preparing your fresh DoorMart delivery'
                                    : 'Securing your items and delivery slot',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFF6B7280),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 26),

                        // 3D-tilted delivery route track
                        Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.identity()
                            ..setEntry(3, 2, 0.0012)
                            ..rotateX(0.10),
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.92),
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(
                                color: confirmed
                                    ? const Color(0xFFBBF7D0)
                                    : const Color(0xFFFFD8C2),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: accent.withValues(alpha: 0.18),
                                  blurRadius: 26,
                                  offset: const Offset(0, 16),
                                ),
                              ],
                            ),
                            child: Column(
                              children: [
                                LayoutBuilder(
                                  builder: (context, constraints) {
                                    final trackWidth = constraints.maxWidth;
                                    final riderLeft =
                                        ((trackWidth - 34) *
                                                Curves.easeInOutCubic
                                                    .transform(t))
                                            .clamp(0.0, trackWidth - 34);
                                    return SizedBox(
                                      height: 38,
                                      child: Stack(
                                        alignment: Alignment.centerLeft,
                                        children: [
                                          Container(
                                            height: 6,
                                            width: trackWidth,
                                            decoration: BoxDecoration(
                                              color: Colors.black.withValues(
                                                alpha: 0.07,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                          ),
                                          Container(
                                            height: 6,
                                            width: riderLeft + 17,
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                colors: confirmed
                                                    ? const [
                                                        Color(0xFF4ADE80),
                                                        Color(0xFF16A34A),
                                                      ]
                                                    : const [
                                                        Color(0xFFFF9A44),
                                                        _brand,
                                                      ],
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                          ),
                                          Positioned(
                                            left: riderLeft,
                                            child: Transform.translate(
                                              offset: Offset(
                                                0,
                                                math.sin(t * math.pi * 10) *
                                                    1.5,
                                              ),
                                              child: Container(
                                                width: 34,
                                                height: 34,
                                                decoration: BoxDecoration(
                                                  color: confirmed
                                                      ? _green
                                                      : _brand,
                                                  shape: BoxShape.circle,
                                                  boxShadow: [
                                                    BoxShadow(
                                                      color: accent.withValues(
                                                        alpha: 0.40,
                                                      ),
                                                      blurRadius: 10,
                                                      offset: const Offset(
                                                        0,
                                                        4,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                child: const Icon(
                                                  Icons.delivery_dining_rounded,
                                                  color: Colors.white,
                                                  size: 20,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    _OrderStepBadge(
                                      label: 'Placed',
                                      active: step1Done,
                                    ),
                                    _OrderStepBadge(
                                      label: 'Accepted',
                                      active: step2Done,
                                    ),
                                    _OrderStepBadge(
                                      label: 'Ready',
                                      active: step3Done,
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
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _RippleRing extends StatelessWidget {
  const _RippleRing({required this.progress});
  final double progress;

  @override
  Widget build(BuildContext context) {
    if (progress <= 0 || progress >= 1) return const SizedBox.shrink();
    final eased = Curves.easeOutCubic.transform(progress);
    final size = 120.0 + (150.0 * eased);
    final alpha = (1.0 - progress).clamp(0.0, 1.0) * 0.45;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: const Color(0xFF22C55E).withValues(alpha: alpha),
          width: 2.5,
        ),
      ),
    );
  }
}

class _OrderStepBadge extends StatelessWidget {
  const _OrderStepBadge({required this.label, required this.active});
  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutBack,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: active ? const Color(0xFFECFDF5) : const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: active ? const Color(0xFF86EFAC) : const Color(0xFFE5E7EB),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: Icon(
              active ? Icons.check_circle_rounded : Icons.circle_outlined,
              key: ValueKey<bool>(active),
              size: 14,
              color: active ? _green : const Color(0xFF9CA3AF),
            ),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: active ? const Color(0xFF15803D) : const Color(0xFF6B7280),
            ),
          ),
        ],
      ),
    );
  }
}

class _AmbientSparklesPainter extends CustomPainter {
  const _AmbientSparklesPainter({
    required this.progress,
    required this.confirmed,
  });

  final double progress;
  final bool confirmed;

  @override
  void paint(Canvas canvas, Size size) {
    final baseColor = confirmed ? const Color(0xFF22C55E) : _brand;
    for (var i = 0; i < 16; i++) {
      final seedX = ((i * 73 + 19) % 100) / 100.0;
      final seedY = ((i * 41 + 13) % 100) / 100.0;
      final driftY = ((seedY - progress * (0.22 + (i % 3) * 0.08)) % 1.0);
      final x = size.width * seedX + math.sin(progress * math.pi * 2 + i) * 8;
      final y = size.height * (driftY < 0 ? driftY + 1.0 : driftY);
      final radius = 3.0 + (i % 4) * 2.2;
      final alpha = 0.08 + 0.08 * math.sin(progress * math.pi * 4 + i).abs();
      final paint = Paint()
        ..color = baseColor.withValues(alpha: alpha)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(x, y), radius, paint);
    }
  }

  @override
  bool shouldRepaint(_AmbientSparklesPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.confirmed != confirmed;
}

class _ConfirmationBurstPainter extends CustomPainter {
  const _ConfirmationBurstPainter({required this.progress});

  final double progress;

  static const _colors = [
    Color(0xFF22C55E),
    Color(0xFFE8541A),
    Color(0xFFF59E0B),
    Color(0xFF3B82F6),
    Color(0xFFEC4899),
    Color(0xFF10B981),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final center = Offset(size.width / 2, size.height / 2);
    final eased = Curves.easeOutCubic.transform(progress);
    final alpha = (1.0 - progress).clamp(0.0, 1.0);
    const count = 36;

    for (var i = 0; i < count; i++) {
      final angle = (i * (2 * math.pi / count)) - (math.pi / 2);
      final maxDist = 54.0 + ((i % 3) * 28.0);
      final distance = 60.0 + (eased * maxDist);
      final gravity = progress * progress * 26.0;
      final dx = center.dx + math.cos(angle) * distance;
      final dy = center.dy + math.sin(angle) * distance + gravity;
      final paint = Paint()
        ..color = _colors[i % _colors.length].withValues(alpha: alpha)
        ..style = PaintingStyle.fill;

      if (i % 3 == 0) {
        canvas.save();
        canvas.translate(dx, dy);
        canvas.rotate(progress * math.pi * 2.5 + i);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-4, -2.5, 8, 5),
            const Radius.circular(1.5),
          ),
          paint,
        );
        canvas.restore();
      } else {
        final radius = (i.isEven ? 4.8 : 3.2) * (1.0 - progress * 0.45);
        canvas.drawCircle(Offset(dx, dy), radius, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_ConfirmationBurstPainter oldDelegate) =>
      oldDelegate.progress != progress;
}