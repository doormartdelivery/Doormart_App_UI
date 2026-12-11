import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/utils/network_image_url.dart';
import '../../models/product_model.dart';
import '../../providers/app_state.dart';
import '../../widgets/product_bottom_sheet.dart';
import '../../widgets/toast_widget.dart';
import '../../widgets/product_price_breakdown.dart';
import '../../widgets/closed_store_overlay.dart';
import 'checkout_screen.dart';
import 'search_screen.dart';
import 'user_home_screen.dart';

// ── Palette ───────────────────────────────────────────────────────────────────
const _kOrange = Color(0xFFE8541A);
const _kOrangeHot = Color(0xFFF26522);
const _kOrangeDeep = Color(0xFFB53708);
const _kOrangeLight = Color(0xFFFFF0EB);
const _kBg = Color(0xFFF3F2F7);
const _kCard = Colors.white;
const _kLedge = Color(0xFFE2DFEA);
const _kInk = Color(0xFF1C1626);
const _kInkSoft = Color(0xFF2B2338);
const _kTextDark = Color(0xFF1A1A1A);
const _kTextMid = Color(0xFF9E9E9E);
const _kGreen = Color(0xFF22C55E);

void _leaveCart(BuildContext context) {
  final navigator = Navigator.of(context);
  if (navigator.canPop()) {
    navigator.pop();
    return;
  }
  navigator.pushReplacementNamed(UserHomeScreen.routeName);
}

// ═════════════════════════════════════════════════════════════════════════════
// Screen
// ═════════════════════════════════════════════════════════════════════════════

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  static const routeName = '/cart';

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  bool _introDone = false;
  Timer? _introTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = context.read<AppState>();
      state.loadNearbyVendorIds();
      state.loadCheckoutSettings();
      state.refreshCartStoreStatus();
    });
    _introTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _introDone = true);
    });
  }

  @override
  void dispose() {
    _introTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: Stack(
        children: [
          const Positioned.fill(child: _AmbientBackdrop()),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                // ── Top bar ─────────────────────────────────────────────
                const _CartAppBar(),

                // ── Item list ───────────────────────────────────────────
                Expanded(
                  child: Consumer<AppState>(
                    builder: (context, state, _) {
                      if (state.cart.isEmpty) {
                        return const _EmptyCart();
                      }
                      final showNotice =
                          state.nearbyLocationUnavailable ||
                          state.hasUnavailableCartItems ||
                          state.hasClosedCartItems;
                      final recPool = _cartRecommendationPool(state);
                      final showRecs = recPool.isNotEmpty;
                      final noticeOffset = showNotice ? 1 : 0;
                      return ListView.separated(
                        physics: const BouncingScrollPhysics(
                          parent: AlwaysScrollableScrollPhysics(),
                        ),
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        itemCount:
                            state.cart.length +
                            noticeOffset +
                            (showRecs ? 1 : 0),
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: 14),
                        itemBuilder: (context, index) {
                          if (showNotice && index == 0) {
                            return _Rise(
                              key: const ValueKey('rise-notice'),
                              index: 0,
                              animate: !_introDone,
                              child: _CartLocationNotice(
                                locationUnavailable:
                                    state.nearbyLocationUnavailable,
                                hasUnavailableItems:
                                    state.hasUnavailableCartItems,
                                hasClosedItems: state.hasClosedCartItems,
                                message: state.nearbyLocationMessage,
                              ),
                            );
                          }
                          final cartIndex = index - noticeOffset;
                          if (showRecs && cartIndex == state.cart.length) {
                            return _Rise(
                              key: const ValueKey('rise-recs'),
                              index: index,
                              animate: !_introDone,
                              child: _CartRecommendationsSection(
                                state: state,
                                pool: recPool,
                              ),
                            );
                          }
                          final line = state.cart[cartIndex];
                          final isUnavailable =
                              !state.nearbyVendorsLoading &&
                              !state.nearbyLocationUnavailable &&
                              !state.isProductNearUser(line.product);
                          final storeStatusProduct = state.storeStatusProduct(
                            line.product,
                          );
                          final isClosed =
                              storeStatusProduct.vendorIsOpen == false;
                          return _Rise(
                            key: ValueKey('rise-${line.key}'),
                            index: index,
                            animate: !_introDone,
                            child: _CartItemCard(
                              key: ValueKey(line.key),
                              line: line,
                              isUnavailable: isUnavailable,
                              isClosed: isClosed,
                              closedLabel: closedStoreLabelForProduct(
                                storeStatusProduct,
                              ),
                              onIncrement: () {
                                if (isClosed) {
                                  showToast(
                                    context,
                                    'This store is closed right now',
                                  );
                                  return;
                                }
                                if (isUnavailable) {
                                  showToast(
                                    context,
                                    'This item is not available near your location',
                                  );
                                  return;
                                }
                                HapticFeedback.lightImpact();
                                unawaited(
                                  state.addToCart(
                                    line.product,
                                    quantity: 1,
                                    unit: line.selectedUnit,
                                    price: line.price,
                                    discountCost: line.discountCost,
                                    stock: line.stock,
                                  ),
                                );
                              },
                              onDecrement: () {
                                HapticFeedback.lightImpact();
                                unawaited(
                                  state.decrement(
                                    line.product,
                                    unit: line.selectedUnit,
                                  ),
                                );
                              },
                              onRemove: () {
                                HapticFeedback.mediumImpact();
                                unawaited(() async {
                                  final shouldRemove =
                                      await _showRemoveConfirmation(
                                        context,
                                        productName: line.product.name,
                                      );
                                  if (shouldRemove == true &&
                                      context.mounted) {
                                    await state.removeCartItem(
                                      line.product,
                                      unit: line.selectedUnit,
                                    );
                                  }
                                }());
                              },
                              onUnitChanged: (unit) {
                                if (isClosed) {
                                  showToast(
                                    context,
                                    'This store is closed right now',
                                  );
                                  return;
                                }
                                if (isUnavailable) {
                                  showToast(
                                    context,
                                    'This item is not available near your location',
                                  );
                                  return;
                                }
                                HapticFeedback.lightImpact();
                                unawaited(() async {
                                  final ok = await state.changeCartUnit(
                                    line.product,
                                    fromUnit: line.selectedUnit,
                                    toUnit: unit,
                                  );
                                  if (!ok && context.mounted) {
                                    showToast(
                                      context,
                                      state.error ?? 'Unable to change unit',
                                    );
                                  }
                                }());
                              },
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),

                // ── Bottom dock + checkout ──────────────────────────────
                Consumer<AppState>(
                  builder: (context, state, _) => _BottomBar(state: state),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// 3D building blocks
// ═════════════════════════════════════════════════════════════════════════════

/// A raised slab: a coloured "face" sitting on a darker "ledge".
/// [press] (0..1) pushes the face down onto the ledge.
class _Slab3D extends StatelessWidget {
  const _Slab3D({
    required this.child,
    this.color = _kCard,
    this.gradient,
    this.ledgeColor = _kLedge,
    this.depth = 6,
    this.radius = 22,
    this.press = 0,
    this.borderColor,
    this.shadowColor,
    this.padding,
    this.width,
    this.height,
    this.alignment,
    this.gloss = false,
  });

  final Widget child;
  final Color color;
  final Gradient? gradient;
  final Color ledgeColor;
  final double depth;
  final double radius;
  final double press;
  final Color? borderColor;
  final Color? shadowColor;
  final EdgeInsetsGeometry? padding;
  final double? width;
  final double? height;
  final AlignmentGeometry? alignment;
  final bool gloss;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    final p = press.clamp(0.0, 1.0).toDouble();
    final travel = depth * p;
    final tinted = shadowColor != null;
    return SizedBox(
      width: width,
      height: height == null ? null : height! + depth,
      child: Stack(
        children: [
          // Ledge (the slab's thickness)
          Positioned.fill(
            top: depth,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: ledgeColor,
                borderRadius: r,
                boxShadow: [
                  BoxShadow(
                    color: (shadowColor ?? Colors.black).withValues(
                      alpha: (tinted ? 0.32 : 0.08) * (1 - p * 0.6),
                    ),
                    blurRadius: 18 - 8 * p,
                    offset: Offset(0, 10 - 6 * p),
                  ),
                ],
              ),
            ),
          ),
          // Face
          Padding(
            padding: EdgeInsets.only(top: travel, bottom: depth - travel),
            child: Container(
              width: width,
              height: height,
              padding: padding,
              alignment: alignment,
              decoration: BoxDecoration(
                color: gradient == null ? color : null,
                gradient: gradient,
                borderRadius: r,
                border: Border.all(
                  color: borderColor ?? Colors.white.withValues(alpha: 0.7),
                ),
              ),
              foregroundDecoration: gloss
                  ? BoxDecoration(
                      borderRadius: r,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.center,
                        colors: [
                          Colors.white.withValues(alpha: 0.26),
                          Colors.white.withValues(alpha: 0),
                        ],
                      ),
                    )
                  : null,
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

/// Supplies a 0..1 press value to its builder while the user holds it.
class _Tap3D extends StatefulWidget {
  const _Tap3D({required this.builder, this.onTap, this.enabled = true});

  final Widget Function(BuildContext context, double press) builder;
  final VoidCallback? onTap;
  final bool enabled;

  @override
  State<_Tap3D> createState() => _Tap3DState();
}

class _Tap3DState extends State<_Tap3D> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 110),
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.enabled;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _c.forward() : null,
      onTapUp: enabled
          ? (_) {
              _c.reverse();
              widget.onTap?.call();
            }
          : null,
      onTapCancel: () => _c.reverse(),
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) =>
            widget.builder(context, Curves.easeOut.transform(_c.value)),
      ),
    );
  }
}

/// One-time staggered entrance: cards tip up from a slight 3D tilt.
class _Rise extends StatelessWidget {
  const _Rise({
    super.key,
    required this.index,
    required this.child,
    this.animate = true,
  });

  final int index;
  final Widget child;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations;
    final i = index.clamp(0, 6);
    final delayMs = i * 70;
    final totalMs = 480 + delayMs;
    final run = animate && !reduce;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: run ? Duration(milliseconds: totalMs) : Duration.zero,
      curve: Interval(delayMs / totalMs, 1, curve: Curves.easeOutCubic),
      child: child,
      builder: (context, t, child) {
        return Opacity(
          opacity: t.clamp(0.0, 1.0).toDouble(),
          child: Transform.translate(
            offset: Offset(0, 26 * (1 - t)),
            child: Transform(
              alignment: Alignment.topCenter,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0012)
                ..rotateX(0.32 * (1 - t)),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

class _Coin extends StatelessWidget {
  const _Coin({required this.icon, this.size = 36});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    return _Slab3D(
      width: size,
      height: size,
      radius: size / 2,
      depth: (size * 0.09).clamp(2.0, 6.0).toDouble(),
      gradient: const LinearGradient(
        colors: [_kOrangeHot, _kOrange],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      ledgeColor: _kOrangeDeep,
      borderColor: Colors.white.withValues(alpha: 0.35),
      shadowColor: _kOrange,
      gloss: true,
      alignment: Alignment.center,
      child: Icon(icon, color: Colors.white, size: size * 0.5),
    );
  }
}

class _AmbientBackdrop extends StatelessWidget {
  const _AmbientBackdrop();

  Widget _orb(double size, Color color) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(
        children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFFBF7F6), _kBg],
                ),
              ),
            ),
          ),
          Positioned(
            top: -120,
            right: -90,
            child: _orb(300, _kOrange.withValues(alpha: 0.16)),
          ),
          Positioned(
            top: 280,
            left: -150,
            child: _orb(300, const Color(0xFF7C5CFF).withValues(alpha: 0.07)),
          ),
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// App bar
// ═════════════════════════════════════════════════════════════════════════════

class _CartAppBar extends StatelessWidget {
  const _CartAppBar();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Row(
        children: [
          _IconSlab(
            icon: Icons.chevron_left_rounded,
            iconSize: 26,
            semantic: 'Back',
            onTap: () => _leaveCart(context),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Consumer<AppState>(
              builder: (context, state, _) {
                final qty = state.cart.fold<int>(
                  0,
                  (sum, l) => sum + l.quantity,
                );
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Cart',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        color: _kTextDark,
                        letterSpacing: -0.8,
                        height: 1.05,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      qty == 0
                          ? 'Nothing added yet'
                          : '$qty ${qty == 1 ? 'item' : 'items'} in your bag',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _kTextMid,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          _IconSlab(
            icon: Icons.search_rounded,
            semantic: 'Search',
            onTap: () => Navigator.pushNamed(context, SearchScreen.routeName),
          ),
          const SizedBox(width: 10),
          Consumer<AppState>(
            builder: (context, state, _) => _IconSlab(
              icon: Icons.shopping_bag_outlined,
              semantic: 'Cart',
              badge: state.cart.isEmpty
                  ? null
                  : state.cart
                        .fold<int>(0, (sum, l) => sum + l.quantity)
                        .toString(),
              onTap: () {},
            ),
          ),
        ],
      ),
    );
  }
}

class _IconSlab extends StatelessWidget {
  const _IconSlab({
    required this.icon,
    required this.onTap,
    this.badge,
    this.iconSize = 22,
    this.semantic,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? badge;
  final double iconSize;
  final String? semantic;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semantic,
      child: _Tap3D(
        onTap: onTap,
        builder: (context, p) => Stack(
          clipBehavior: Clip.none,
          children: [
            _Slab3D(
              width: 44,
              height: 44,
              radius: 15,
              depth: 4,
              press: p,
              alignment: Alignment.center,
              child: Icon(icon, size: iconSize, color: _kTextDark),
            ),
            if (badge != null)
              Positioned(
                top: -5 + 4 * p,
                right: -5,
                child: _Badge(text: badge!),
              ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 20),
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [_kOrangeHot, _kOrange]),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: _kOrange.withValues(alpha: 0.45),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Location / closed-store notice
// ═════════════════════════════════════════════════════════════════════════════

class _CartLocationNotice extends StatelessWidget {
  const _CartLocationNotice({
    required this.locationUnavailable,
    required this.hasUnavailableItems,
    required this.hasClosedItems,
    required this.message,
  });

  final bool locationUnavailable;
  final bool hasUnavailableItems;
  final bool hasClosedItems;
  final String message;

  @override
  Widget build(BuildContext context) {
    final showLocation = locationUnavailable || hasUnavailableItems;
    final showClosed = !showLocation && hasClosedItems;
    final String text;
    if (locationUnavailable) {
      text = message.isNotEmpty
          ? message
          : 'Turn on location and allow permission to check item availability near you.';
    } else if (hasUnavailableItems) {
      text = 'Some cart items are not available near your location.';
    } else if (showClosed) {
      text = 'Some items are from a store that is currently closed.';
    } else {
      text = '';
    }
    return _Slab3D(
      color: _kOrangeLight,
      ledgeColor: const Color(0xFFFFD2C2),
      borderColor: const Color(0xFFFFC7B0),
      depth: 4,
      radius: 20,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          _Coin(
            icon: showLocation
                ? Icons.location_on_rounded
                : Icons.storefront_rounded,
            size: 38,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: _kTextDark,
                fontWeight: FontWeight.w800,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Cart item card
// ═════════════════════════════════════════════════════════════════════════════

class _CartItemCard extends StatelessWidget {
  const _CartItemCard({
    super.key,
    required this.line,
    required this.isUnavailable,
    required this.isClosed,
    required this.closedLabel,
    required this.onIncrement,
    required this.onDecrement,
    required this.onRemove,
    required this.onUnitChanged,
  });

  final dynamic line; // your CartLine / CartItem type
  final bool isUnavailable;
  final bool isClosed;
  final String closedLabel;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;
  final VoidCallback onRemove;
  final ValueChanged<String> onUnitChanged;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: isUnavailable ? 0.6 : 1,
      child: _Slab3D(
        depth: 6,
        radius: 24,
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            // ── Product image on a raised pedestal ──────────────────────
            _Slab3D(
              width: 90,
              height: 108,
              radius: 18,
              depth: 4,
              color: _kOrangeLight,
              ledgeColor: const Color(0xFFFFD9CB),
              borderColor: Colors.white,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(17),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _ProductImage(imageUrl: line.product.imageUrl ?? ''),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.center,
                          colors: [
                            Colors.white.withValues(alpha: 0.28),
                            Colors.white.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                    if (isClosed) ClosedStoreOverlay(label: closedLabel),
                  ],
                ),
              ),
            ),

            const SizedBox(width: 12),

            // ── Details ─────────────────────────────────────────────────
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              line.product.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              softWrap: false,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w900,
                                color: _kTextDark,
                                height: 1.25,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              line.product.category ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              softWrap: false,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: _kTextMid,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (isClosed)
                        _UnitChip(label: _unitLabel(line.selectedUnit))
                      else
                        _UnitSwitcher(line: line, onUnitChanged: onUnitChanged),
                      const SizedBox(width: 6),
                      _RemoveCartButton(onTap: onRemove),
                    ],
                  ),
                  if (isUnavailable) ...[
                    const SizedBox(height: 6),
                    const _StatusTag(label: 'Not available near you'),
                  ],
                  if (isClosed) ...[
                    const SizedBox(height: 6),
                    const _StatusTag(label: 'Store closed'),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    _descriptionText(
                      line.product.description,
                      name: line.product.name,
                      category: line.product.category ?? '',
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    softWrap: false,
                    style: const TextStyle(
                      fontSize: 12,
                      color: _kTextMid,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: ProductPriceBreakdown(
                          product: line.product,
                          basePrice: line.unitPrice,
                          compact: true,
                          showBreakdown: false,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _QuantityPill(
                        quantity: line.quantity,
                        onDecrement: onDecrement,
                        onIncrement: onIncrement,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusTag extends StatelessWidget {
  const _StatusTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: _kOrangeLight,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFFFD1BE)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: _kOrange,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                color: _kOrange,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RemoveCartButton extends StatelessWidget {
  const _RemoveCartButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Remove item from cart',
      child: Tooltip(
        message: 'Remove item',
        child: _Tap3D(
          onTap: onTap,
          builder: (context, p) => _Slab3D(
            width: 36,
            height: 36,
            radius: 13,
            depth: 3,
            press: p,
            gradient: const LinearGradient(
              colors: [Color(0xFFFFF4F0), Color(0xFFFFE3DC)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            ledgeColor: const Color(0xFFF7B59F),
            borderColor: const Color(0xFFFFC4B2),
            alignment: Alignment.center,
            child: const Icon(
              Icons.delete_sweep_rounded,
              color: _kOrange,
              size: 19,
            ),
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Remove confirmation dialog
// ═════════════════════════════════════════════════════════════════════════════

Future<bool?> _showRemoveConfirmation(
  BuildContext context, {
  required String productName,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierColor: _kInk.withValues(alpha: 0.45),
    builder: (dialogContext) {
      return Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        child: _Slab3D(
          depth: 8,
          radius: 30,
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _Coin(icon: Icons.delete_sweep_rounded, size: 64),
              const SizedBox(height: 16),
              const Text(
                'Remove from cart?',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _kTextDark,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Remove "$productName" from your cart?',
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _kTextMid,
                  fontSize: 13,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: _DialogButton(
                      label: 'Keep item',
                      primary: false,
                      onTap: () => Navigator.of(dialogContext).pop(false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _DialogButton(
                      label: 'Remove',
                      primary: true,
                      onTap: () => Navigator.of(dialogContext).pop(true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _DialogButton extends StatelessWidget {
  const _DialogButton({
    required this.label,
    required this.primary,
    required this.onTap,
  });

  final String label;
  final bool primary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: _Tap3D(
        onTap: onTap,
        builder: (context, p) => _Slab3D(
          height: 50,
          radius: 16,
          depth: 4,
          press: p,
          gradient: primary
              ? const LinearGradient(colors: [_kOrangeHot, _kOrange])
              : null,
          color: Colors.white,
          ledgeColor: primary ? _kOrangeDeep : _kLedge,
          borderColor: primary
              ? Colors.white.withValues(alpha: 0.3)
              : const Color(0xFFE8E8E8),
          shadowColor: primary ? _kOrange : null,
          gloss: primary,
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: primary ? Colors.white : _kTextDark,
              fontWeight: FontWeight.w900,
              fontSize: 14.5,
            ),
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Unit chip + switcher
// ═════════════════════════════════════════════════════════════════════════════

class _UnitChip extends StatelessWidget {
  const _UnitChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 58),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Colors.white, _kOrangeLight],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFFFD1BE)),
        boxShadow: [
          BoxShadow(
            color: _kOrange.withValues(alpha: 0.10),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        softWrap: false,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: _kOrange,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _UnitSwitcher extends StatelessWidget {
  const _UnitSwitcher({required this.line, required this.onUnitChanged});

  final dynamic line;
  final ValueChanged<String> onUnitChanged;

  @override
  Widget build(BuildContext context) {
    final variants = <String, Map<String, dynamic>>{};
    for (final variant in line.product.unitVariants) {
      variants[variant.unit.toString()] = {
        'price': variant.price,
        'stock': variant.stock,
      };
    }
    if (variants.length <= 1) {
      return _UnitChip(label: _unitLabel(line.selectedUnit));
    }

    return PopupMenuButton<String>(
      tooltip: 'Change unit',
      padding: EdgeInsets.zero,
      position: PopupMenuPosition.under,
      color: Colors.white,
      elevation: 10,
      shadowColor: Colors.black.withValues(alpha: 0.2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      onSelected: onUnitChanged,
      itemBuilder: (context) {
        return variants.entries.map((entry) {
          final unit = entry.key;
          final price = (entry.value['price'] as num?)?.toDouble() ?? 0;
          final stock = (entry.value['stock'] as num?)?.toInt() ?? 0;
          final isSelected =
              unit.trim().toLowerCase() ==
              line.selectedUnit.trim().toLowerCase();
          return PopupMenuItem<String>(
            value: unit,
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isSelected ? _kOrange : const Color(0xFFE0E0E0),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _unitLabel(unit),
                    style: TextStyle(
                      color: _kTextDark,
                      fontWeight: isSelected
                          ? FontWeight.w800
                          : FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'Rs ${price.toStringAsFixed(0)}',
                  style: const TextStyle(
                    color: _kTextMid,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  stock > 0 ? '$stock' : '0',
                  style: const TextStyle(color: _kTextMid, fontSize: 12),
                ),
              ],
            ),
          );
        }).toList();
      },
      child: _UnitChip(label: '${_unitLabel(line.selectedUnit)}  ▾'),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Quantity pill
// ═════════════════════════════════════════════════════════════════════════════

class _QuantityPill extends StatelessWidget {
  const _QuantityPill({
    required this.quantity,
    required this.onDecrement,
    required this.onIncrement,
  });

  final int quantity;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) {
    return _Slab3D(
      height: 34,
      radius: 999,
      depth: 3,
      gradient: const LinearGradient(colors: [_kOrangeHot, _kOrange]),
      ledgeColor: _kOrangeDeep,
      borderColor: Colors.white.withValues(alpha: 0.3),
      shadowColor: _kOrange,
      gloss: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PillBtn(icon: Icons.remove_rounded, onTap: onDecrement),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              transitionBuilder: (child, anim) =>
                  ScaleTransition(scale: anim, child: child),
              child: Text(
                '$quantity',
                key: ValueKey(quantity),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                ),
              ),
            ),
          ),
          _PillBtn(icon: Icons.add_rounded, onTap: onIncrement),
        ],
      ),
    );
  }
}

class _PillBtn extends StatefulWidget {
  const _PillBtn({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  State<_PillBtn> createState() => _PillBtnState();
}

class _PillBtnState extends State<_PillBtn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 100),
  );
  late final Animation<double> _scale = Tween<double>(
    begin: 1.0,
    end: 0.78,
  ).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) {
        _c.forward();
        widget.onTap();
      },
      onTapUp: (_) => _c.reverse(),
      onTapCancel: () => _c.reverse(),
      child: ScaleTransition(
        scale: _scale,
        child: SizedBox(
          width: 34,
          height: 32,
          child: Icon(widget.icon, color: Colors.white, size: 18),
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Product image
// ═════════════════════════════════════════════════════════════════════════════

class _ProductImage extends StatelessWidget {
  const _ProductImage({required this.imageUrl});
  final String imageUrl;

  @override
  Widget build(BuildContext context) {
    final normalized = NetworkImageUrl.normalize(imageUrl);
    if (normalized.startsWith('http')) {
      return Image.network(
        normalized,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const _ImageFallback(),
      );
    }
    if (normalized.startsWith('assets/')) {
      return Image.asset(
        normalized,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const _ImageFallback(),
      );
    }
    return const _ImageFallback();
  }
}

class _ImageFallback extends StatelessWidget {
  const _ImageFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _kOrangeLight,
      child: const Center(
        child: Icon(Icons.fastfood_rounded, color: _kOrange, size: 36),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Empty cart
// ═════════════════════════════════════════════════════════════════════════════

class _EmptyCart extends StatefulWidget {
  const _EmptyCart();

  @override
  State<_EmptyCart> createState() => _EmptyCartState();
}

class _EmptyCartState extends State<_EmptyCart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _c,
              child: _Slab3D(
                width: 132,
                height: 132,
                radius: 66,
                depth: 10,
                gradient: const LinearGradient(
                  colors: [_kOrangeHot, _kOrange],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                ledgeColor: _kOrangeDeep,
                borderColor: Colors.white.withValues(alpha: 0.35),
                shadowColor: _kOrange,
                gloss: true,
                alignment: Alignment.center,
                child: const Icon(
                  Icons.shopping_bag_outlined,
                  size: 60,
                  color: Colors.white,
                ),
              ),
              builder: (context, child) {
                final t = reduce ? 0.5 : Curves.easeInOut.transform(_c.value);
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Transform.translate(
                      offset: Offset(0, -10 * t),
                      child: Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.0015)
                          ..rotateX(0.12)
                          ..rotateY(-0.25 + 0.5 * t),
                        child: child,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      width: 96 - 24 * t,
                      height: 10,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: Colors.black.withValues(alpha: 0.10 - 0.04 * t),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 12,
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 26),
            const Text(
              'Your cart is empty',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: _kTextDark,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Add items to get started',
              textAlign: TextAlign.center,
              style: TextStyle(color: _kTextMid, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 26),
            Semantics(
              button: true,
              label: 'Start shopping',
              child: _Tap3D(
                onTap: () => _leaveCart(context),
                builder: (context, p) => _Slab3D(
                  height: 50,
                  radius: 999,
                  depth: 5,
                  press: p,
                  color: _kInk,
                  ledgeColor: const Color(0xFF0E0A14),
                  borderColor: Colors.white.withValues(alpha: 0.08),
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  alignment: Alignment.center,
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.storefront_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Start shopping',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Helpers
// ═════════════════════════════════════════════════════════════════════════════

String _unitLabel(String value) {
  final unit = value.trim();
  if (unit.isEmpty) return '1 item';
  if (RegExp(r'^\d').hasMatch(unit)) return unit;
  return '1 $unit';
}

String _descriptionText(
  String value, {
  required String name,
  required String category,
}) {
  final description = value.trim();
  if (description.isNotEmpty) return description;

  final seed =
      (name.codeUnits.fold<int>(0, (sum, unit) => sum + unit) +
              category.codeUnits.fold<int>(0, (sum, unit) => sum + unit))
          .abs();
  final fallbackDescriptions = [
    'Fresh pick for your daily needs',
    'Quality choice for every home',
    'Handpicked for quick everyday use',
    'Popular essential with trusted quality',
    'Perfect addition to your grocery basket',
    'Carefully selected for DoorMart customers',
  ];
  return fallbackDescriptions[seed % fallbackDescriptions.length];
}

// ═════════════════════════════════════════════════════════════════════════════
// Bottom dock
// ═════════════════════════════════════════════════════════════════════════════

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final totalQty = state.cart.fold<int>(0, (s, l) => s + l.quantity);
    final itemsTotal = state.subtotal + state.gstAmount;
    final canCheckout =
        state.cart.isNotEmpty &&
        !state.nearbyVendorsLoading &&
        !state.hasUnavailableCartItems &&
        !state.hasClosedCartItems;
    final loadingCheckout =
        state.cart.isNotEmpty &&
        state.nearbyVendorCheckPending &&
        !state.nearbyLocationUnavailable &&
        !state.hasUnavailableCartItems &&
        !state.hasClosedCartItems;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_kInkSoft, _kInk],
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        boxShadow: [
          BoxShadow(
            color: _kInk.withValues(alpha: 0.28),
            blurRadius: 30,
            offset: const Offset(0, -10),
          ),
        ],
      ),
      padding: EdgeInsets.fromLTRB(20, 10, 20, 18 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Grabber highlight
          Container(
            width: 44,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(height: 14),

          // Summary row
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$totalQty ${totalQty == 1 ? 'item' : 'items'} selected',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Review before checkout',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.55),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Items total (incl. GST)',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.55),
                    ),
                  ),
                  const SizedBox(height: 4),
                  TweenAnimationBuilder<double>(
                    tween: Tween<double>(end: itemsTotal),
                    duration: const Duration(milliseconds: 450),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, _) => Text(
                      'Rs ${value.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 22,
                        color: Colors.white,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),

          if (state.freeDeliveryEnabled && state.cart.isNotEmpty) ...[
            const SizedBox(height: 14),
            _FreeDeliveryMeter(state: state),
          ],

          const SizedBox(height: 16),

          _CheckoutButton(
            enabled: canCheckout,
            loading: loadingCheckout,
            onTap: () async {
              if (state.cart.isEmpty) {
                showToast(context, 'Your cart is empty');
                return;
              }
              if (state.hasUnavailableCartItems) {
                showToast(context, 'Remove unavailable items before checkout');
                return;
              }
              if (state.hasClosedCartItems) {
                showToast(
                  context,
                  'Remove items from closed stores before checkout',
                );
                return;
              }
              if (state.nearbyLocationUnavailable) {
                showToast(
                  context,
                  'Location is off — please enter your delivery address at checkout.',
                );
              }
              HapticFeedback.mediumImpact();
              await Navigator.pushNamed(context, CheckoutScreen.routeName);
            },
          ),
        ],
      ),
    );
  }
}

class _FreeDeliveryMeter extends StatelessWidget {
  const _FreeDeliveryMeter({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final unlocked = state.isFreeDelivery;
    final threshold = state.freeDeliveryThreshold;
    final needed = state.amountNeededForFreeDelivery;
    final double progress = unlocked
        ? 1.0
        : threshold > 0
        ? ((threshold - needed) / threshold).clamp(0.0, 1.0).toDouble()
        : 0.0;
    final accent = unlocked ? _kGreen : _kOrangeHot;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              unlocked
                  ? Icons.check_circle_rounded
                  : Icons.local_shipping_outlined,
              size: 16,
              color: unlocked ? _kGreen : const Color(0xFFFFB089),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                unlocked
                    ? 'FREE delivery unlocked!'
                    : 'Add Rs ${needed.toStringAsFixed(0)} more to get FREE delivery',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          height: 8,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(end: progress),
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => FractionallySizedBox(
                widthFactor: v.clamp(0.0, 1.0).toDouble(),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: LinearGradient(
                      colors: unlocked
                          ? const [Color(0xFF4ADE80), Color(0xFF16A34A)]
                          : const [Color(0xFFFFB089), _kOrangeHot],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.55),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CheckoutButton extends StatefulWidget {
  const _CheckoutButton({
    required this.enabled,
    required this.loading,
    required this.onTap,
  });
  final bool enabled;
  final bool loading;
  final Future<void> Function() onTap;

  @override
  State<_CheckoutButton> createState() => _CheckoutButtonState();
}

class _CheckoutButtonState extends State<_CheckoutButton> {
  bool _isLoading = false;

  Future<void> _handleTap() async {
    if (!widget.enabled || _isLoading) return;
    setState(() => _isLoading = true);
    try {
      await widget.onTap();
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = widget.loading || _isLoading;
    final interactive = widget.enabled && !busy;
    final lit = widget.enabled || widget.loading;

    return Semantics(
      button: true,
      enabled: interactive,
      label: 'Checkout',
      child: _Tap3D(
        enabled: interactive,
        onTap: () => unawaited(_handleTap()),
        builder: (context, p) => _Slab3D(
          height: 58,
          radius: 999,
          depth: 6,
          press: p,
          gradient: lit
              ? const LinearGradient(
                  colors: [Color(0xFFF26522), Color(0xFFE8401A)],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                )
              : null,
          color: const Color(0xFF3A3346),
          ledgeColor: lit ? const Color(0xFF9E2F0A) : const Color(0xFF241D2E),
          borderColor: Colors.white.withValues(alpha: lit ? 0.25 : 0.06),
          shadowColor: widget.enabled ? _kOrange : null,
          gloss: lit,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: busy
                ? Row(
                    key: const ValueKey('checkout-loading'),
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        widget.loading
                            ? 'Loading cart...'
                            : 'Preparing checkout...',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  )
                : Row(
                    key: const ValueKey('checkout-idle'),
                    children: [
                      const SizedBox(width: 42),
                      Expanded(
                        child: Center(
                          child: Text(
                            'Checkout',
                            style: TextStyle(
                              color: widget.enabled
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.45),
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                      ),
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(
                            alpha: widget.enabled ? 0.22 : 0.06,
                          ),
                        ),
                        child: Icon(
                          widget.enabled
                              ? Icons.arrow_forward_rounded
                              : Icons.lock_outline_rounded,
                          color: widget.enabled
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.45),
                          size: 20,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Recommendations
// ═════════════════════════════════════════════════════════════════════════════

List<ProductModel> _cartRecommendationPool(AppState state) {
  final inCartIds = state.cart.map((line) => line.product.id).toSet();
  final source = state.nearbyProducts.isNotEmpty
      ? state.nearbyProducts
      : state.products;
  return source
      .where(
        (p) =>
            p.id.isNotEmpty &&
            !inCartIds.contains(p.id) &&
            p.stock > 0 &&
            p.vendorIsOpen != false,
      )
      .toList(growable: false);
}

class _CartRecommendationsSection extends StatelessWidget {
  const _CartRecommendationsSection({required this.state, required this.pool});

  final AppState state;
  final List<ProductModel> pool;

  @override
  Widget build(BuildContext context) {
    final cartCategories = state.cart
        .map((line) => line.product.category.trim().toLowerCase())
        .where((c) => c.isNotEmpty)
        .toSet();

    final suggested = <ProductModel>[
      ...pool.where(
        (p) => cartCategories.contains(p.category.trim().toLowerCase()),
      ),
      ...pool.where(
        (p) => !cartCategories.contains(p.category.trim().toLowerCase()),
      ),
    ].take(10).toList(growable: false);

    final suggestedIds = suggested.map((p) => p.id).toSet();
    final remaining = pool.where((p) => !suggestedIds.contains(p.id)).toList();
    final quickAddsSource = remaining.isNotEmpty ? remaining : pool.toList();
    quickAddsSource.sort((a, b) => a.price.compareTo(b.price));
    final quickAdds = quickAddsSource.take(10).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        _CartPromoMarquee(
          freeDeliveryEnabled: state.freeDeliveryEnabled,
          freeDeliveryThreshold: state.freeDeliveryThreshold,
        ),
        const SizedBox(height: 16),
        if (suggested.isNotEmpty) ...[
          const _RecommendationHeader(
            icon: Icons.auto_awesome_rounded,
            title: 'Suggestions for you',
          ),
          const SizedBox(height: 10),
          _HorizontalProductRow(products: suggested, state: state),
        ],
        if (quickAdds.isNotEmpty) ...[
          const SizedBox(height: 18),
          const _RecommendationHeader(
            icon: Icons.flash_on_rounded,
            title: 'Quick Adds',
          ),
          const SizedBox(height: 10),
          _HorizontalProductRow(products: quickAdds, state: state),
        ],
      ],
    );
  }
}

class _RecommendationHeader extends StatelessWidget {
  const _RecommendationHeader({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _Coin(icon: icon, size: 28),
        const SizedBox(width: 10),
        Text(
          title,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w900,
            color: _kTextDark,
            letterSpacing: -0.3,
          ),
        ),
      ],
    );
  }
}

class _HorizontalProductRow extends StatelessWidget {
  const _HorizontalProductRow({required this.products, required this.state});

  final List<ProductModel> products;
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 224,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        physics: const BouncingScrollPhysics(),
        itemCount: products.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final product = products[index];
          return _RecommendationCard(
            product: product,
            onTap: () => showProductBottomSheet(
              context,
              product,
              onAddToCart: (qty, variant) async {
                final ok = await state.addToCart(
                  product,
                  quantity: qty,
                  unit: variant.unit,
                  price: variant.price,
                  discountCost: variant.discountCost,
                  stock: variant.stock,
                );
                if (!context.mounted) return;
                if (!ok) {
                  showToast(
                    context,
                    state.error ?? 'Unable to add item to cart',
                  );
                }
              },
            ),
            onQuickAdd: () async {
              HapticFeedback.lightImpact();
              final ok = await state.addToCart(product, quantity: 1);
              if (!context.mounted) return;
              showToast(
                context,
                ok
                    ? 'Added ${product.name} to cart'
                    : (state.error ?? 'Unable to add item'),
              );
            },
          );
        },
      ),
    );
  }
}

class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({
    required this.product,
    required this.onTap,
    required this.onQuickAdd,
  });

  final ProductModel product;
  final VoidCallback onTap;
  final VoidCallback onQuickAdd;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: _Slab3D(
        width: 148,
        depth: 5,
        radius: 20,
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Container(color: const Color(0xFFF7F6FA)),
                    _ProductImage(imageUrl: product.imageUrl),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.center,
                          colors: [
                            Colors.white.withValues(alpha: 0.25),
                            Colors.white.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              product.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: _kTextDark,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 2),
            if (product.unit.trim().isNotEmpty)
              Text(
                product.unit,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: _kTextMid),
              ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '₹${product.price.toStringAsFixed(0)}',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w900,
                      color: _kTextDark,
                    ),
                  ),
                ),
                Semantics(
                  button: true,
                  label: 'Add ${product.name}',
                  child: _Tap3D(
                    onTap: onQuickAdd,
                    builder: (context, p) => _Slab3D(
                      radius: 11,
                      depth: 3,
                      press: p,
                      color: _kOrangeLight,
                      ledgeColor: const Color(0xFFFFCDB9),
                      borderColor: _kOrange.withValues(alpha: 0.45),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      child: const Text(
                        '+ Add',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w900,
                          color: _kOrange,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Promo marquee (3D extruded tiles)
// ═════════════════════════════════════════════════════════════════════════════

class _CartPromoMarquee extends StatefulWidget {
  const _CartPromoMarquee({
    required this.freeDeliveryEnabled,
    required this.freeDeliveryThreshold,
  });

  final bool freeDeliveryEnabled;
  final double freeDeliveryThreshold;

  @override
  State<_CartPromoMarquee> createState() => _CartPromoMarqueeState();
}

class _CartPromoMarqueeState extends State<_CartPromoMarquee>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 18),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final freeLabel =
        widget.freeDeliveryEnabled && widget.freeDeliveryThreshold > 0
        ? 'Free delivery ₹${widget.freeDeliveryThreshold.toStringAsFixed(0)}+'
        : 'Fast delivery';

    final items =
        <
          ({
            String asset,
            String title,
            String subtitle,
            List<Color> colors,
            Color edgeColor,
          })
        >[
          (
            asset: 'assets/images/banners/coupon_basket.png',
            title: freeLabel,
            subtitle: 'SAVE ON ORDER',
            colors: const [Color(0xFFFF964F), Color(0xFFE8541A)],
            edgeColor: const Color(0xFFB53708),
          ),
          (
            asset: 'assets/images/banners/grocery_bag.png',
            title: 'Fresh groceries',
            subtitle: 'IN MINUTES',
            colors: const [Color(0xFF22C55E), Color(0xFF0E8A45)],
            edgeColor: const Color(0xFF08602E),
          ),
          (
            asset: 'assets/images/categories/vegetables.png',
            title: 'Farm veggies',
            subtitle: 'PICKED DAILY',
            colors: const [Color(0xFF14B8A6), Color(0xFF0F766E)],
            edgeColor: const Color(0xFF0A4F4A),
          ),
          (
            asset: 'assets/images/categories/fruits.png',
            title: 'Seasonal fruits',
            subtitle: 'TOP QUALITY',
            colors: const [Color(0xFFFB7185), Color(0xFFE11D48)],
            edgeColor: const Color(0xFFA31232),
          ),
          (
            asset: 'assets/images/categories/dairy.png',
            title: 'Dairy & bread',
            subtitle: 'COD & UPI',
            colors: const [Color(0xFF8B5CF6), Color(0xFF5B46D9)],
            edgeColor: const Color(0xFF3E2DA8),
          ),
          (
            asset: 'assets/images/categories/snacks.png',
            title: 'Snacks & drinks',
            subtitle: 'QUICK ADDS',
            colors: const [Color(0xFFF59E0B), Color(0xFFD97706)],
            edgeColor: const Color(0xFF9F5303),
          ),
        ];

    const cardWidth = 228.0;
    const cardHeight = 70.0;
    const cardGap = 12.0;
    final loopWidth = items.length * (cardWidth + cardGap);

    Widget buildStrip() => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final item in items)
          Container(
            width: cardWidth,
            height: cardHeight + 6,
            margin: const EdgeInsets.only(right: cardGap),
            child: Stack(
              children: [
                // 3D bottom extrusion ledge
                Positioned(
                  left: 0,
                  right: 0,
                  top: 5,
                  height: cardHeight,
                  child: Container(
                    decoration: BoxDecoration(
                      color: item.edgeColor,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: item.colors.last.withValues(alpha: 0.28),
                          blurRadius: 10,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                  ),
                ),
                // Top 3D face
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: cardHeight,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: item.colors,
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.35),
                        width: 1.2,
                      ),
                    ),
                    foregroundDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.center,
                        colors: [
                          Colors.white.withValues(alpha: 0.18),
                          Colors.white.withValues(alpha: 0),
                        ],
                      ),
                    ),
                    child: Row(
                      children: [
                        // 3D tilted image pedestal
                        Transform.rotate(
                          angle: -0.06,
                          child: Container(
                            width: 50,
                            height: 50,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.18),
                                  blurRadius: 6,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Image.asset(
                                item.asset,
                                width: 50,
                                height: 50,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Icon(
                                  Icons.local_offer_rounded,
                                  color: item.colors.last,
                                  size: 24,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                  shadows: [
                                    Shadow(
                                      color: Color(0x33000000),
                                      blurRadius: 4,
                                      offset: Offset(0, 2),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.22),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  item.subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.5,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );

    return SizedBox(
      height: cardHeight + 14,
      child: ClipRect(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final dx = -(_controller.value * loopWidth);
            return Stack(
              children: [
                Positioned(
                  left: dx,
                  top: 0,
                  bottom: 0,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [buildStrip(), buildStrip()],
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