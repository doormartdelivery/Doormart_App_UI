import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/utils/network_image_url.dart';
import '../models/product_model.dart';
import '../providers/app_state.dart';
import '../widgets/toast_widget.dart';
import 'closed_store_overlay.dart';
import 'product_price_breakdown.dart';

// ── Palette ───────────────────────────────────────────────────────────────────
const _kOrange = Color(0xFFE8541A);
const _kOrangeDeep = Color(0xFFC2410C);
const _kOrangeLight = Color(0xFFFFF0EB);
const _kGreen = Color(0xFF0F9D58);
const _kGreenLight = Color(0xFFEAF7EF);
const _kInk = Color(0xFF0F172A);
const _kMuted = Color(0xFF64748B);
const _kLine = Color(0xFFE6E8EF);
const _kSurface = Color(0xFFF5F6FA);
const _kCurrency = 'Rs';

Future<void> showProductBottomSheet(
  BuildContext context,
  ProductModel product, {
  Future<void> Function(int quantity, ProductUnitVariant variant)? onAddToCart,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    builder: (ctx) => SafeArea(
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          child: _ProductSheet(product: product, onAddToCart: onAddToCart),
        ),
      ),
    ),
  );
}

// ─── Main Sheet ───────────────────────────────────────────────────────────────

class _ProductSheet extends StatefulWidget {
  const _ProductSheet({required this.product, required this.onAddToCart});
  final ProductModel product;
  final Future<void> Function(int quantity, ProductUnitVariant variant)?
  onAddToCart;

  @override
  State<_ProductSheet> createState() => _ProductSheetState();
}

class _ProductSheetState extends State<_ProductSheet>
    with TickerProviderStateMixin {
  int _quantity = 1;
  bool _adding = false;
  int _selectedVariantIndex = 0;
  late final Future<List<ProductReviewModel>> _reviewsFuture;

  // One orchestrated entrance: sheet rises, then content cascades in 3D.
  late final AnimationController _entryCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..forward();

  // Gentle idle float for the product in the hero.
  late final AnimationController _floatCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    _reviewsFuture = Future.microtask(
      () => context.read<AppState>().loadProductReviews(widget.product.id),
    );
  }

  @override
  void dispose() {
    _entryCtrl.dispose();
    _floatCtrl.dispose();
    super.dispose();
  }

  ProductUnitVariant get _selectedVariant {
    final variants = widget.product.unitVariants;
    if (variants.isNotEmpty && _selectedVariantIndex < variants.length) {
      return variants[_selectedVariantIndex];
    }
    return ProductUnitVariant(
      unit: widget.product.unit,
      price: widget.product.price,
      discountCost: widget.product.mrp,
      stock: widget.product.stock,
    );
  }

  int get _selectedStock => _selectedVariant.stock > 0
      ? _selectedVariant.stock
      : widget.product.stock;

  void _increment() {
    final stock = _selectedStock;
    if (stock > 0 && _quantity >= stock) return;
    HapticFeedback.selectionClick();
    setState(() => _quantity++);
  }

  void _decrement() {
    if (_quantity <= 1) return;
    HapticFeedback.selectionClick();
    setState(() => _quantity--);
  }

  void _selectVariant(int index) {
    final variants = widget.product.unitVariants;
    if (index < 0 || index >= variants.length) return;
    HapticFeedback.selectionClick();
    setState(() {
      _selectedVariantIndex = index;
      final stock = variants[index].stock;
      if (stock > 0 && _quantity > stock) _quantity = stock;
      if (_quantity <= 0) _quantity = 1;
    });
  }

  Future<void> _addToCart() async {
    if (_adding) return;
    HapticFeedback.mediumImpact();
    setState(() => _adding = true);
    try {
      await widget.onAddToCart?.call(_quantity, _selectedVariant);
      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _adding = false);
      showToast(context, e.toString().replaceFirst('Exception: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final variant = _selectedVariant;
    final catColor = _categoryAccent(product.category);
    final price = variant.price > 0 ? variant.price : product.price;
    final mrp = variant.discountCost > price
        ? variant.discountCost
        : (product.mrp > price ? product.mrp : 0.0);
    final discount = mrp > price ? ((1 - price / mrp) * 100).round() : 0;
    final stock = _selectedStock;
    final stockText = stock > 0 ? '$stock available' : 'Out of stock';
    final stockColor = stock > 10 ? _kGreen : _kOrange;

    final sections = <Widget>[
      Row(
        children: [
          _CategoryPill(category: product.category),
          const Spacer(),
          if (product.rating > 0)
            _RatingChip(
              rating: product.rating.toDouble(),
              count: product.ratingCount,
            ),
        ],
      ),
      Text(
        product.name,
        style: const TextStyle(
          fontSize: 25,
          fontWeight: FontWeight.w900,
          color: _kInk,
          letterSpacing: -0.6,
          height: 1.15,
        ),
      ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _MetaChip(
            icon: Icons.storefront_rounded,
            label: _vendorNameFor(product),
          ),
          _MetaChip(
            icon: Icons.straighten_rounded,
            label: _unitLabel(variant.unit),
          ),
          _MetaChip(
            icon: Icons.inventory_2_rounded,
            label: stockText,
            color: stockColor,
          ),
        ],
      ),
      _PriceCard(
        product: product,
        price: price,
        mrp: mrp,
        discount: discount,
      ),
      if (product.unitVariants.length > 1)
        _VariantPicker(
          variants: product.unitVariants,
          selectedIndex: _selectedVariantIndex,
          onSelected: _selectVariant,
        ),
      _DeliveryStrip(floatCtrl: _floatCtrl),
      _VendorSourceCard(product: product),
      _DescriptionCard(text: _descriptionFor(product)),
      _ProductReviewsSection(product: product, reviewsFuture: _reviewsFuture),
    ];

    return AnimatedBuilder(
      animation: _entryCtrl,
      builder: (context, child) {
        final t = const Interval(
          0,
          0.45,
          curve: Curves.easeOutCubic,
        ).transform(_entryCtrl.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 70 * (1 - t)),
            child: Transform.scale(
              scale: 0.94 + 0.06 * t,
              alignment: Alignment.bottomCenter,
              child: child,
            ),
          ),
        );
      },
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.92,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(34),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 50,
                offset: const Offset(0, -6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(34),
            child: ColoredBox(
              color: _kSurface,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Hero3D(
                    product: product,
                    catColor: catColor,
                    floatCtrl: _floatCtrl,
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var i = 0; i < sections.length; i++) ...[
                            if (i > 0) SizedBox(height: i <= 2 ? 10 : 14),
                            _Stagger(
                              controller: _entryCtrl,
                              index: i,
                              child: sections[i],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  AnimatedBuilder(
                    animation: _entryCtrl,
                    builder: (context, child) {
                      final t = const Interval(
                        0.3,
                        0.75,
                        curve: Curves.easeOutBack,
                      ).transform(_entryCtrl.value);
                      return Transform.translate(
                        offset: Offset(0, 90 * (1 - t)),
                        child: child,
                      );
                    },
                    child: _BottomCartBar(
                      quantity: _quantity,
                      adding: _adding,
                      stock: stock,
                      unitLabel: _unitLabel(variant.unit),
                      price: price,
                      taxPercent: product.tax,
                      onIncrement: _increment,
                      onDecrement: _decrement,
                      onAddToCart: _addToCart,
                    ),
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

// ─── Motion primitives ────────────────────────────────────────────────────────

/// Content cascades in, tipping forward from a slight 3D lean.
class _Stagger extends StatelessWidget {
  const _Stagger({
    required this.controller,
    required this.index,
    required this.child,
  });

  final AnimationController controller;
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final start = (0.18 + index * 0.06).clamp(0.0, 0.7);
    final interval = Interval(
      start,
      (start + 0.32).clamp(0.0, 1.0),
      curve: Curves.easeOutCubic,
    );
    return AnimatedBuilder(
      animation: controller,
      child: child,
      builder: (context, child) {
        final t = interval.transform(controller.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 26 * (1 - t)),
            child: Transform(
              alignment: Alignment.topCenter,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0015)
                ..rotateX(-0.4 * (1 - t)),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// Press feedback with a small 3D tip and sink.
class _Pressable extends StatefulWidget {
  const _Pressable({
    required this.child,
    this.onTap,
    this.enabled = true,
    this.depth = 0.93,
  });

  final Widget child;
  final VoidCallback? onTap;
  final bool enabled;
  final double depth;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 110),
    reverseDuration: const Duration(milliseconds: 280),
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
      onTapCancel: enabled ? () => _c.reverse() : null,
      child: AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (context, child) {
          final t = Curves.easeOut.transform(_c.value);
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.002)
              ..rotateX(0.22 * t),
            child: Transform.scale(
              scale: 1 - (1 - widget.depth) * t,
              child: child,
            ),
          );
        },
      ),
    );
  }
}

class _Glass extends StatelessWidget {
  const _Glass({
    required this.child,
    this.padding = EdgeInsets.zero,
    this.tint = Colors.white,
    this.opacity = 0.55,
  });

  final Widget child;
  final EdgeInsets padding;
  final Color tint;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: padding,
          decoration: BoxDecoration(
            color: tint.withValues(alpha: opacity),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Colors.white.withValues(alpha: 0.65)),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Raised surface: a tight contact shadow plus a soft ambient one.
class _Card3D extends StatelessWidget {
  const _Card3D({
    required this.child,
    this.color = Colors.white,
    this.borderColor = _kLine,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final Color color;
  final Color borderColor;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1E293B).withValues(alpha: 0.05),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
          BoxShadow(
            color: const Color(0xFF1E293B).withValues(alpha: 0.07),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: child,
    );
  }
}

// ─── 3D Hero ──────────────────────────────────────────────────────────────────

class _Hero3D extends StatefulWidget {
  const _Hero3D({
    required this.product,
    required this.catColor,
    required this.floatCtrl,
  });

  final ProductModel product;
  final Color catColor;
  final AnimationController floatCtrl;

  @override
  State<_Hero3D> createState() => _Hero3DState();
}

class _Hero3DState extends State<_Hero3D> {
  Offset _tilt = Offset.zero;
  bool _dragging = false;

  void _onPanUpdate(DragUpdateDetails d) {
    setState(() {
      _dragging = true;
      _tilt = Offset(
        (_tilt.dx + d.delta.dx / 140).clamp(-1.0, 1.0),
        (_tilt.dy + d.delta.dy / 140).clamp(-1.0, 1.0),
      );
    });
  }

  void _release([Object? _]) {
    setState(() {
      _dragging = false;
      _tilt = Offset.zero;
    });
  }

  Widget _blob(Alignment a, double size, double opacity) => Align(
    alignment: a,
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: opacity),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final c = widget.catColor;
    final screenW = MediaQuery.sizeOf(context).width;
    final h = (screenW * 0.84).clamp(270.0, 345.0);
    final image = _ProductImage(product: product);

    return GestureDetector(
      onPanUpdate: _onPanUpdate,
      onPanEnd: _release,
      onPanCancel: _release,
      child: SizedBox(
        height: h,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            TweenAnimationBuilder<Offset>(
              tween: Tween<Offset>(begin: Offset.zero, end: _tilt),
              duration: Duration(milliseconds: _dragging ? 80 : 900),
              curve: _dragging ? Curves.linear : Curves.elasticOut,
              builder: (context, tilt, _) => AnimatedBuilder(
                animation: widget.floatCtrl,
                builder: (context, _) {
                  final bob = Curves.easeInOut.transform(
                    widget.floatCtrl.value,
                  );
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color.lerp(c, Colors.white, 0.18)!,
                              c,
                              Color.lerp(c, Colors.black, 0.28)!,
                            ],
                          ),
                        ),
                      ),
                      // Parallax depth layers move opposite to the tilt.
                      _blob(
                        Alignment(1.1 - tilt.dx * 0.25, -1.1 + bob * 0.15),
                        180,
                        0.12,
                      ),
                      _blob(
                        Alignment(-1.15 - tilt.dx * 0.18, 1.0 - bob * 0.12),
                        130,
                        0.09,
                      ),
                      _blob(
                        Alignment(-0.35 + tilt.dx * 0.1, -1.25 + bob * 0.1),
                        64,
                        0.14,
                      ),
                      // Floor shadow shrinks as the product lifts.
                      Align(
                        alignment: Alignment(tilt.dx * 0.25, 0.84),
                        child: Container(
                          width: 190 - bob * 32,
                          height: 14,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(100),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: 0.32 - bob * 0.12,
                                ),
                                blurRadius: 22,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                        ),
                      ),
                      Align(
                        alignment: const Alignment(0, 0.02),
                        child: Transform.translate(
                          offset: Offset(tilt.dx * 12, -10 * bob + tilt.dy * 6),
                          child: Transform(
                            alignment: Alignment.center,
                            transform: Matrix4.identity()
                              ..setEntry(3, 2, 0.0016)
                              ..rotateX(-tilt.dy * 0.4)
                              ..rotateY(tilt.dx * 0.5 + (bob - 0.5) * 0.1),
                            child: SizedBox(
                              height: h * 0.82,
                              width: (screenW * 0.82).clamp(230.0, 360.0),
                              child: image,
                            ),
                          ),
                        ),
                      ),
                      // Light glare that follows the tilt.
                      IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment(
                                -1 + tilt.dx * 0.8,
                                -1 + tilt.dy * 0.8,
                              ),
                              end: const Alignment(0.6, 0.6),
                              colors: [
                                Colors.white.withValues(alpha: 0.22),
                                Colors.white.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            if (product.vendorIsOpen == false)
              ClosedStoreOverlay(label: closedStoreLabelForProduct(product)),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 56,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.16),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Align(
              alignment: const Alignment(0, -0.95),
              child: Container(
                width: 42,
                height: 5,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const Positioned(top: 16, right: 14, child: _CloseButton()),
            Positioned(
              top: 16,
              left: 14,
              child: _WishlistButton(product: product),
            ),
            const Positioned(
              bottom: 14,
              left: 14,
              child: _Glass(
                opacity: 0.85,
                padding: EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.bolt_rounded, size: 14, color: _kOrange),
                    SizedBox(width: 3),
                    Text(
                      'Delivered in 10 mins',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: _kInk,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              bottom: 16,
              right: 14,
              child: Row(
                children: [
                  Icon(
                    Icons.touch_app_rounded,
                    size: 13,
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Drag to tilt',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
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

class _CloseButton extends StatelessWidget {
  const _CloseButton();

  @override
  Widget build(BuildContext context) {
    return _Pressable(
      onTap: () => Navigator.pop(context),
      child: const _Glass(
        opacity: 0.8,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(Icons.close_rounded, size: 19, color: _kInk),
        ),
      ),
    );
  }
}

class _WishlistButton extends StatelessWidget {
  const _WishlistButton({required this.product});

  final ProductModel product;

  Future<void> _toggleFavorite(BuildContext context, AppState state) async {
    if (state.token == null || state.user == null) {
      Navigator.of(context).pushNamed('/login');
      return;
    }
    HapticFeedback.lightImpact();
    try {
      await state.toggleFavorite(product);
    } catch (e) {
      if (!context.mounted) return;
      showToast(context, e.toString().replaceFirst('Exception: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppState>(
      builder: (context, state, _) {
        final liked = state.isFavorite(product);
        return _Pressable(
          onTap: () => _toggleFavorite(context, state),
          child: _Glass(
            tint: liked ? _kOrangeLight : Colors.white,
            opacity: liked ? 0.95 : 0.8,
            child: SizedBox(
              width: 40,
              height: 40,
              child: TweenAnimationBuilder<double>(
                key: ValueKey(liked),
                tween: Tween(begin: liked ? 0.4 : 0.8, end: 1),
                duration: const Duration(milliseconds: 520),
                curve: Curves.elasticOut,
                builder: (context, s, child) =>
                    Transform.scale(scale: s, child: child),
                child: Icon(
                  liked
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  size: 19,
                  color: liked ? _kOrange : _kMuted,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ProductImage extends StatelessWidget {
  const _ProductImage({required this.product});
  final ProductModel product;

  @override
  Widget build(BuildContext context) {
    final url = NetworkImageUrl.normalize(product.imageUrl);
    Widget fallback(BuildContext _, Object __, StackTrace? ___) =>
        _MissingImage(product: product);

    Widget img;
    if (url.startsWith('assets/')) {
      img = Image.asset(
        url,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        errorBuilder: fallback,
      );
    } else if (url.startsWith('http')) {
      img = Image.network(
        url,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        loadingBuilder: (_, child, progress) => progress == null
            ? child
            : const Center(
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
        errorBuilder: fallback,
      );
    } else {
      img = _MissingImage(product: product);
    }
    return ClipRRect(borderRadius: BorderRadius.circular(24), child: img);
  }
}

class _MissingImage extends StatelessWidget {
  const _MissingImage({required this.product});
  final ProductModel product;

  @override
  Widget build(BuildContext context) {
    final accent = _categoryAccent(product.category);
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Icon(_categoryIcon(product.category), size: 46, color: accent),
            ),
            const SizedBox(height: 10),
            const Text(
              'Photo coming soon',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Info chips ───────────────────────────────────────────────────────────────

class _CategoryPill extends StatelessWidget {
  const _CategoryPill({required this.category});
  final String category;

  @override
  Widget build(BuildContext context) {
    final color = _categoryAccent(category);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_categoryIcon(category), size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            category,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _RatingChip extends StatelessWidget {
  const _RatingChip({required this.rating, required this.count});
  final double rating;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7E6),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.star_rounded, size: 15, color: Color(0xFFF59E0B)),
          const SizedBox(width: 3),
          Text(
            count > 0
                ? '${rating.toStringAsFixed(1)} ($count)'
                : rating.toStringAsFixed(1),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: Color(0xFF92400E),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({
    required this.icon,
    required this.label,
    this.color = _kMuted,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 220),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kLine),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Price ────────────────────────────────────────────────────────────────────

class _PriceCard extends StatelessWidget {
  const _PriceCard({
    required this.product,
    required this.price,
    required this.mrp,
    required this.discount,
  });

  final ProductModel product;
  final double price;
  final double mrp;
  final int discount;

  @override
  Widget build(BuildContext context) {
    return _Card3D(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 320),
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.35),
                        end: Offset.zero,
                      ).animate(anim),
                      child: child,
                    ),
                  ),
                  child: KeyedSubtree(
                    key: ValueKey(price),
                    child: ProductPriceBreakdown(
                      product: product,
                      basePrice: price,
                      showBreakdown: false,
                    ),
                  ),
                ),
                if (mrp > price) ...[
                  const SizedBox(height: 3),
                  Text(
                    'MRP $_kCurrency ${mrp.toStringAsFixed(0)}',
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF9CA3AF),
                      decoration: TextDecoration.lineThrough,
                      decorationColor: Color(0xFF9CA3AF),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (discount > 0)
            Transform.rotate(
              angle: -0.08,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF22C55E), _kGreen],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    const BoxShadow(
                      color: Color(0xFF0B7A44),
                      offset: Offset(0, 3),
                    ),
                    BoxShadow(
                      color: _kGreen.withValues(alpha: 0.35),
                      blurRadius: 14,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Text(
                      '$discount%',
                      style: const TextStyle(
                        fontSize: 18,
                        height: 1,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    const Text(
                      'off',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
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

class _VariantPicker extends StatelessWidget {
  const _VariantPicker({
    required this.variants,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<ProductUnitVariant> variants;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return _Card3D(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Choose pack size',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: _kInk,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 12,
            children: List.generate(variants.length, (i) {
              final v = variants[i];
              final selected = i == selectedIndex;
              final displayPrice = v.price > 0 ? v.price : 0.0;
              return _Pressable(
                onTap: () => onSelected(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  transform: Matrix4.translationValues(0, selected ? -4 : 0, 0),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: selected ? _kOrangeLight : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: selected ? _kOrange : _kLine,
                      width: selected ? 1.6 : 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: selected
                            ? _kOrange.withValues(alpha: 0.28)
                            : Colors.black.withValues(alpha: 0.04),
                        blurRadius: selected ? 16 : 6,
                        offset: Offset(0, selected ? 8 : 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _unitLabel(v.unit),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: selected ? _kOrange : const Color(0xFF374151),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '$_kCurrency ${displayPrice.toStringAsFixed(0)}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: _kInk,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        v.stock > 0 ? '${v.stock} in stock' : 'Out of stock',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: v.stock > 0 ? _kMuted : _kOrange,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

// ─── Delivery / vendor / description ──────────────────────────────────────────

class _DeliveryStrip extends StatelessWidget {
  const _DeliveryStrip({required this.floatCtrl});
  final AnimationController floatCtrl;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: _kGreenLight,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _kGreen.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          AnimatedBuilder(
            animation: floatCtrl,
            builder: (context, child) => Transform.translate(
              offset: Offset(4 * floatCtrl.value - 2, 0),
              child: child,
            ),
            child: const Icon(
              Icons.local_shipping_rounded,
              size: 18,
              color: _kGreen,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Free delivery, arrives in 10 minutes',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                color: _kGreen,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: _kGreen,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text(
              'Free',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VendorSourceCard extends StatelessWidget {
  const _VendorSourceCard({required this.product});
  final ProductModel product;

  @override
  Widget build(BuildContext context) {
    final vendorName = _vendorNameFor(product);
    final vendorCity = product.supplierCity.trim();
    final sourceLine = vendorName == 'Doormart Main Store'
        ? 'Fulfilled from the main store'
        : 'Fulfilled by $vendorName';

    return _Card3D(
      color: const Color(0xFFFFFAF6),
      borderColor: const Color(0xFFF7DDCC),
      child: Row(
        children: [
          _VendorLogoBadge(product: product),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Sourced directly from',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: _kMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  vendorName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: _kInk,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  vendorCity.isEmpty ? sourceLine : '$sourceLine in $vendorCity',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _kMuted,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.verified_rounded, color: _kOrange, size: 22),
        ],
      ),
    );
  }
}

class _VendorLogoBadge extends StatelessWidget {
  const _VendorLogoBadge({required this.product});
  final ProductModel product;

  @override
  Widget build(BuildContext context) {
    final logo = NetworkImageUrl.normalize(product.supplierLogo);
    final hasLogo = logo.isNotEmpty && logo != 'null';
    Widget fallback(BuildContext _, Object __, StackTrace? ___) => _icon();

    return Container(
      width: 48,
      height: 48,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        boxShadow: [
          BoxShadow(
            color: _kOrange.withValues(alpha: 0.18),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: !hasLogo
            ? _icon()
            : logo.startsWith('http')
            ? Image.network(logo, fit: BoxFit.cover, errorBuilder: fallback)
            : Image.asset(logo, fit: BoxFit.cover, errorBuilder: fallback),
      ),
    );
  }

  Widget _icon() => const ColoredBox(
    color: _kOrangeLight,
    child: Icon(Icons.storefront_rounded, color: _kOrange, size: 22),
  );
}

class _DescriptionCard extends StatefulWidget {
  const _DescriptionCard({required this.text});
  final String text;

  @override
  State<_DescriptionCard> createState() => _DescriptionCardState();
}

class _DescriptionCardState extends State<_DescriptionCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final long = widget.text.length > 140;
    return _Card3D(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'About this item',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: _kInk,
            ),
          ),
          const SizedBox(height: 6),
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: Text(
              widget.text,
              maxLines: _expanded ? null : 3,
              overflow: _expanded
                  ? TextOverflow.visible
                  : TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF4B5563),
                height: 1.55,
              ),
            ),
          ),
          if (long)
            GestureDetector(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _expanded ? 'Show less' : 'Read more',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: _kOrange,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ─── Reviews ──────────────────────────────────────────────────────────────────

class _ProductReviewsSection extends StatelessWidget {
  const _ProductReviewsSection({
    required this.product,
    required this.reviewsFuture,
  });

  final ProductModel product;
  final Future<List<ProductReviewModel>> reviewsFuture;

  @override
  Widget build(BuildContext context) {
    return _Card3D(
      child: FutureBuilder<List<ProductReviewModel>>(
        future: reviewsFuture,
        builder: (context, snapshot) {
          final waiting = snapshot.connectionState == ConnectionState.waiting;
          final reviews = snapshot.data ?? const <ProductReviewModel>[];
          final visible = reviews.take(3).toList();
          final count = product.ratingCount > 0
              ? product.ratingCount
              : reviews.length;
          final double average = product.rating > 0
              ? product.rating.toDouble()
              : (reviews.isEmpty
                    ? 0.0
                    : reviews.fold<double>(0, (s, r) => s + r.rating) /
                          reviews.length);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Customer reviews',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: _kInk,
                      ),
                    ),
                  ),
                  if (waiting)
                    const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFBBF24), Color(0xFFF59E0B)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: const [
                        BoxShadow(color: Color(0xFFD97706), offset: Offset(0, 3)),
                      ],
                    ),
                    child: Center(
                      child: Text(
                        average > 0 ? average.toStringAsFixed(1) : 'New',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _CompactStars(rating: average, size: 18),
                        const SizedBox(height: 4),
                        Text(
                          count > 0
                              ? 'from $count customers'
                              : 'Be the first to review',
                          style: const TextStyle(
                            fontSize: 12,
                            color: _kMuted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (snapshot.hasError)
                const Text(
                  'Reviews didn’t load. Close and reopen this item to try again.',
                  style: TextStyle(color: _kMuted, fontSize: 12),
                )
              else if (waiting && reviews.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (visible.isEmpty)
                const Text(
                  'No written reviews yet. Ratings from delivered orders will appear here.',
                  style: TextStyle(fontSize: 12.5, color: _kMuted, height: 1.45),
                )
              else
                Column(
                  children: [
                    for (var i = 0; i < visible.length; i++) ...[
                      if (i > 0) const SizedBox(height: 10),
                      _ReviewTile(review: visible[i]),
                    ],
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}

class _CompactStars extends StatelessWidget {
  const _CompactStars({required this.rating, this.size = 15});
  final double rating;
  final double size;

  @override
  Widget build(BuildContext context) {
    final r = rating.clamp(0.0, 5.0);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final IconData icon;
        if (i + 1 <= r) {
          icon = Icons.star_rounded;
        } else if (i + 0.5 <= r) {
          icon = Icons.star_half_rounded;
        } else {
          icon = Icons.star_border_rounded;
        }
        return Icon(icon, size: size, color: const Color(0xFFF59E0B));
      }),
    );
  }
}

class _ReviewTile extends StatelessWidget {
  const _ReviewTile({required this.review});
  final ProductReviewModel review;

  @override
  Widget build(BuildContext context) {
    final name = review.userName.trim();
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'C';
    final avatar = review.userAvatarUrl.trim();
    Widget initials() => Center(
      child: Text(
        initial,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w900,
          color: _kOrange,
        ),
      ),
    );
    Widget fallback(BuildContext _, Object __, StackTrace? ___) => initials();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _kSurface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              color: Color(0xFFFEEAD8),
              shape: BoxShape.circle,
            ),
            child: ClipOval(
              child: avatar.startsWith('http')
                  ? Image.network(avatar, fit: BoxFit.cover, errorBuilder: fallback)
                  : avatar.startsWith('assets/')
                  ? Image.asset(avatar, fit: BoxFit.cover, errorBuilder: fallback)
                  : initials(),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        review.userName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: _kInk,
                        ),
                      ),
                    ),
                    Text(
                      _reviewTimeLabel(review.createdAt),
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF9CA3AF),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                _CompactStars(rating: review.rating),
                if (review.comment.trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    review.comment.trim(),
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFF374151),
                      height: 1.45,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Sticky cart bar ──────────────────────────────────────────────────────────

class _BottomCartBar extends StatelessWidget {
  const _BottomCartBar({
    required this.quantity,
    required this.adding,
    required this.stock,
    required this.unitLabel,
    required this.price,
    required this.taxPercent,
    required this.onIncrement,
    required this.onDecrement,
    required this.onAddToCart,
  });

  final int quantity;
  final bool adding;
  final int stock;
  final String unitLabel;
  final double price;
  final double taxPercent;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;
  final VoidCallback onAddToCart;

  @override
  Widget build(BuildContext context) {
    final base = price * quantity;
    final total = base + base * taxPercent / 100;
    final canAdd = stock > 0;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(top: BorderSide(color: _kLine)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 20,
            offset: const Offset(0, -8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F3F8),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _QtyBtn(
                  icon: Icons.remove_rounded,
                  enabled: quantity > 1,
                  onTap: onDecrement,
                ),
                SizedBox(
                  width: 36,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    transitionBuilder: (child, anim) => ScaleTransition(
                      scale: anim,
                      child: FadeTransition(opacity: anim, child: child),
                    ),
                    child: Text(
                      '$quantity',
                      key: ValueKey(quantity),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: _kInk,
                      ),
                    ),
                  ),
                ),
                _QtyBtn(
                  icon: Icons.add_rounded,
                  enabled: canAdd && quantity < stock,
                  onTap: onIncrement,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _AddToCartButton(
              adding: adding,
              enabled: canAdd,
              totalPrice: total,
              unitLabel: unitLabel,
              taxPercent: taxPercent,
              onTap: onAddToCart,
            ),
          ),
        ],
      ),
    );
  }
}

class _QtyBtn extends StatelessWidget {
  const _QtyBtn({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _Pressable(
      enabled: enabled,
      onTap: onTap,
      depth: 0.86,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: enabled ? _kOrange : const Color(0xFFD9DCE3),
          borderRadius: BorderRadius.circular(13),
          boxShadow: enabled
              ? const [BoxShadow(color: _kOrangeDeep, offset: Offset(0, 3))]
              : const [],
        ),
        child: Icon(icon, color: Colors.white, size: 19),
      ),
    );
  }
}

class _AddToCartButton extends StatefulWidget {
  const _AddToCartButton({
    required this.adding,
    required this.enabled,
    required this.totalPrice,
    required this.unitLabel,
    required this.taxPercent,
    required this.onTap,
  });

  final bool adding;
  final bool enabled;
  final double totalPrice;
  final String unitLabel;
  final double taxPercent;
  final VoidCallback onTap;

  @override
  State<_AddToCartButton> createState() => _AddToCartButtonState();
}

class _AddToCartButtonState extends State<_AddToCartButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shine = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat();

  @override
  void dispose() {
    _shine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.enabled && !widget.adding;
    final taxLabel = widget.taxPercent > 0 ? 'incl. GST' : 'GST included';
    final fg = widget.enabled ? Colors.white : const Color(0xFF8A93A3);

    return _Pressable(
      enabled: active,
      onTap: widget.onTap,
      depth: 0.96,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        height: 58,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: widget.enabled
                ? const [Color(0xFFFF7A3D), _kOrange, _kOrangeDeep]
                : const [Color(0xFFE5E7EB), Color(0xFFE5E7EB), Color(0xFFD5D9E0)],
          ),
          boxShadow: widget.enabled
              ? [
                  // Solid lip underneath gives the button physical depth.
                  const BoxShadow(color: Color(0xFF9A3412), offset: Offset(0, 5)),
                  BoxShadow(
                    color: _kOrange.withValues(alpha: 0.35),
                    blurRadius: 18,
                    offset: const Offset(0, 12),
                  ),
                ]
              : const [],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(
            children: [
              if (active)
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _shine,
                    builder: (context, _) => Align(
                      alignment: Alignment(-2 + 4 * _shine.value, 0),
                      child: Transform.rotate(
                        angle: 0.4,
                        child: Container(
                          width: 34,
                          height: 120,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.white.withValues(alpha: 0),
                                Colors.white.withValues(alpha: 0.32),
                                Colors.white.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 22,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white.withValues(alpha: 0.22),
                        Colors.white.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
              Center(
                child: widget.adding
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          valueColor: AlwaysStoppedAnimation(Colors.white),
                        ),
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.shopping_bag_rounded, color: fg, size: 17),
                              const SizedBox(width: 6),
                              Text(
                                widget.enabled ? 'Add to cart' : 'Out of stock',
                                style: TextStyle(
                                  color: fg,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                          if (widget.enabled)
                            TweenAnimationBuilder<double>(
                              tween: Tween(end: widget.totalPrice),
                              duration: const Duration(milliseconds: 380),
                              curve: Curves.easeOutCubic,
                              builder: (context, v, _) => Text(
                                '$_kCurrency ${v.toStringAsFixed(2)} • ${widget.unitLabel} • $taxLabel',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.85),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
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
    );
  }
}

// ─── Helpers ──────────────────────────────────────────────────────────────────

String _unitLabel(String value) {
  final unit = value.trim();
  if (unit.isEmpty) return '1 item';
  if (RegExp(r'^\d').hasMatch(unit)) return unit;
  return '1 $unit';
}

String _descriptionFor(ProductModel product) {
  final description = product.description.trim();
  if (description.isNotEmpty) return description;
  return 'Fresh ${product.name.toLowerCase()}, sourced directly and '
      'delivered to your door in under 10 minutes.';
}

String _vendorNameFor(ProductModel product) {
  final supplier = product.supplierName.trim();
  if (supplier.isNotEmpty) return supplier;
  return 'Doormart Main Store';
}

String _reviewTimeLabel(DateTime? createdAt) {
  if (createdAt == null) return '';
  final local = createdAt.toLocal();
  final diff = DateTime.now().difference(local);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inHours < 1) return '${diff.inMinutes}m ago';
  if (diff.inDays < 1) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return '${local.day}/${local.month}/${local.year}';
}

Color _categoryAccent(String category) {
  return switch (category.toLowerCase()) {
    'vegetables' => const Color(0xFF16A34A),
    'fruits' => const Color(0xFFEA580C),
    'dairy' => const Color(0xFF2563EB),
    'staples' => const Color(0xFFB45309),
    'snacks' => const Color(0xFFDB2777),
    'beverages' => const Color(0xFF0891B2),
    _ => _kOrange,
  };
}

IconData _categoryIcon(String category) {
  return switch (category.toLowerCase()) {
    'vegetables' => Icons.eco_rounded,
    'fruits' => Icons.apple_rounded,
    'dairy' => Icons.water_drop_rounded,
    'staples' => Icons.rice_bowl_rounded,
    'snacks' => Icons.cookie_rounded,
    'beverages' => Icons.local_drink_rounded,
    _ => Icons.local_grocery_store_rounded,
  };
}