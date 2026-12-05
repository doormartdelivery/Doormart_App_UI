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
const _kOrangeLight = Color(0xFFFFF0EB);
const _kBg = Color(0xFFF6F6F6);
const _kCard = Colors.white;
const _kTextDark = Color(0xFF1A1A1A);
const _kTextMid = Color(0xFF9E9E9E);

class CartScreen extends StatelessWidget {
  const CartScreen({super.key});

  static const routeName = '/cart';

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final state = context.read<AppState>();
      state.loadNearbyVendorIds();
      state.loadCheckoutSettings();
      state.refreshCartStoreStatus();
    });
    return Scaffold(
      backgroundColor: _kBg,
      body: SafeArea(
        child: Column(
          children: [
            // ── Top bar ───────────────────────────────────────────────────
            _CartAppBar(),

            // ── Item list ─────────────────────────────────────────────────
            Expanded(
              child: Consumer<AppState>(
                builder: (context, state, _) {
                  if (state.cart.isEmpty) {
                    return _EmptyCart();
                  }
                  final showNotice =
                      state.nearbyLocationUnavailable ||
                      state.hasUnavailableCartItems ||
                      state.hasClosedCartItems;
                  final recPool = _cartRecommendationPool(state);
                  final showRecs = recPool.isNotEmpty;
                  final noticeOffset = showNotice ? 1 : 0;
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                    itemCount:
                        state.cart.length + noticeOffset + (showRecs ? 1 : 0),
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      if (showNotice && index == 0) {
                        return _CartLocationNotice(
                          locationUnavailable: state.nearbyLocationUnavailable,
                          hasUnavailableItems: state.hasUnavailableCartItems,
                          hasClosedItems: state.hasClosedCartItems,
                          message: state.nearbyLocationMessage,
                        );
                      }
                      final cartIndex = index - noticeOffset;
                      if (showRecs && cartIndex == state.cart.length) {
                        return _CartRecommendationsSection(
                          state: state,
                          pool: recPool,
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
                      final isClosed = storeStatusProduct.vendorIsOpen == false;
                      return _CartItemCard(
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
                            final shouldRemove = await _showRemoveConfirmation(
                              context,
                              productName: line.product.name,
                            );
                            if (shouldRemove == true && context.mounted) {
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
                      );
                    },
                  );
                },
              ),
            ),

            // ── Bottom summary + checkout ──────────────────────────────────
            Consumer<AppState>(
              builder: (context, state, _) => _BottomBar(state: state),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── App Bar ──────────────────────────────────────────────────────────────────

class _CartAppBar extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    void goBack() {
      final navigator = Navigator.of(context);
      if (navigator.canPop()) {
        navigator.pop();
        return;
      }
      navigator.pushReplacementNamed(UserHomeScreen.routeName);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Row(
        children: [
          // Back button
          GestureDetector(
            onTap: goBack,
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: _kCard,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.07),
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
          const Expanded(
            child: Text(
              'Cart',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: _kTextDark,
                letterSpacing: -0.4,
              ),
            ),
          ),
          // Search
          _AppBarIcon(
            icon: Icons.search_rounded,
            onTap: () => Navigator.pushNamed(context, SearchScreen.routeName),
          ),
          const SizedBox(width: 10),
          // Cart badge
          Consumer<AppState>(
            builder: (context, state, _) => _AppBarIcon(
              icon: Icons.shopping_bag_outlined,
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

class _AppBarIcon extends StatelessWidget {
  const _AppBarIcon({required this.icon, this.badge, required this.onTap});
  final IconData icon;
  final String? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: _kCard,
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.07),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(icon, size: 22, color: _kTextDark),
          ),
          if (badge != null)
            Positioned(
              top: -4,
              right: -4,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  color: _kOrange,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  badge!,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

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
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _kOrangeLight,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFFC7B0)),
      ),
      child: Row(
        children: [
          Icon(
            showLocation ? Icons.location_on_rounded : Icons.storefront_rounded,
            color: _kOrange,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: _kTextDark,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Cart Item Card ───────────────────────────────────────────────────────────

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
      opacity: isUnavailable ? 0.62 : 1,
      child: Container(
        decoration: BoxDecoration(
          color: _kCard,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            // ── Product image ─────────────────────────────────────────────
            ClipRRect(
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(22),
              ),
              child: SizedBox(
                width: 96,
                height: 124,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _ProductImage(imageUrl: line.product.imageUrl ?? ''),
                    if (isClosed) ClosedStoreOverlay(label: closedLabel),
                  ],
                ),
              ),
            ),

            const SizedBox(width: 10),

            // ── Details ───────────────────────────────────────────────────
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 12, 12, 12),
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
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: _kTextDark,
                                  height: 1.25,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                line.product.category ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                softWrap: false,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: _kTextMid,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        if (isClosed)
                          _UnitChip(label: _unitLabel(line.selectedUnit))
                        else
                          _UnitSwitcher(
                            line: line,
                            onUnitChanged: onUnitChanged,
                          ),
                        const SizedBox(width: 6),
                        _RemoveCartButton(onTap: onRemove),
                      ],
                    ),
                    if (isUnavailable) ...[
                      const SizedBox(height: 6),
                      const Text(
                        'Not available near you',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: _kOrange,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                    if (isClosed) ...[
                      const SizedBox(height: 6),
                      const Text(
                        'Store closed',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: _kOrange,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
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
                        // Price
                        Expanded(
                          child: ProductPriceBreakdown(
                            product: line.product,
                            basePrice: line.unitPrice,
                            compact: true,
                            showBreakdown: false,
                          ),
                        ),
                        const SizedBox(width: 8),
                        // ── Quantity pill ──────────────────────────────
                        _QuantityPill(
                          quantity: line.quantity,
                          onDecrement: onDecrement,
                          onIncrement: onIncrement,
                        ),
                        const SizedBox(width: 2),
                      ],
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
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Ink(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFFFF4F0), Color(0xFFFFE3DC)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFFFC4B2)),
                boxShadow: [
                  BoxShadow(
                    color: _kOrange.withValues(alpha: 0.16),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const Icon(
                Icons.delete_sweep_rounded,
                color: _kOrange,
                size: 20,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<bool?> _showRemoveConfirmation(
  BuildContext context, {
  required String productName,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) {
      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        child: Container(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.16),
                blurRadius: 30,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFFF0EB), Color(0xFFFFDCD2)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFFFC5B4)),
                ),
                child: const Icon(
                  Icons.delete_sweep_rounded,
                  color: _kOrange,
                  size: 30,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Remove from cart?',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _kTextDark,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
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
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _kTextDark,
                        side: const BorderSide(color: Color(0xFFE8E8E8)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      child: const Text(
                        'Keep item',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.of(dialogContext).pop(true),
                      style: FilledButton.styleFrom(
                        backgroundColor: _kOrange,
                        foregroundColor: Colors.white,
                        elevation: 5,
                        shadowColor: _kOrange.withValues(alpha: 0.3),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      child: const Text(
                        'Remove',
                        style: TextStyle(fontWeight: FontWeight.w900),
                      ),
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

class _UnitChip extends StatelessWidget {
  const _UnitChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 58),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: _kOrangeLight,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFFFD1BE)),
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
                Expanded(
                  child: Text(
                    _unitLabel(unit),
                    style: TextStyle(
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

// ─── Quantity Pill ────────────────────────────────────────────────────────────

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
    return Container(
      height: 35,
      decoration: BoxDecoration(
        color: _kOrange,
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: _kOrange.withValues(alpha: 0.35),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Minus
          _PillBtn(icon: Icons.remove_rounded, onTap: onDecrement),
          // Count
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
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
                  fontSize: 16,
                ),
              ),
            ),
          ),
          // Plus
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
    lowerBound: 0,
    upperBound: 1,
  );
  late final Animation<double> _scale = Tween<double>(
    begin: 1.0,
    end: 0.80,
  ).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) {
        _c.forward();
        widget.onTap();
      },
      onTapUp: (_) => _c.reverse(),
      onTapCancel: () => _c.reverse(),
      child: ScaleTransition(
        scale: _scale,
        child: SizedBox(
          width: 38,
          height: 38,
          child: Icon(widget.icon, color: Colors.white, size: 18),
        ),
      ),
    );
  }
}

// ─── Product Image ────────────────────────────────────────────────────────────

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
        child: Icon(Icons.fastfood_rounded, color: _kOrange, size: 40),
      ),
    );
  }
}

// ─── Empty Cart ───────────────────────────────────────────────────────────────

class _EmptyCart extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: _kOrangeLight,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.shopping_bag_outlined,
              size: 64,
              color: _kOrange,
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Your cart is empty',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: _kTextDark,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Add items to get started',
            style: TextStyle(color: _kTextMid),
          ),
        ],
      ),
    );
  }
}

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

// ─── Bottom Bar ───────────────────────────────────────────────────────────────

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

    return Container(
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.07),
            blurRadius: 20,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Summary row
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Item count
              Expanded(
                child: Text(
                  '$totalQty Selected Food Items',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: _kTextDark,
                    height: 1.25,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Total
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Items Total (incl. GST)',
                      maxLines: 2,
                      textAlign: TextAlign.right,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: _kTextMid,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Rs ${itemsTotal.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: _kTextDark,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          if (state.freeDeliveryEnabled && state.cart.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: state.isFreeDelivery
                    ? const Color(0xFFF0FDF4)
                    : const Color(0xFFFFF7ED),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: state.isFreeDelivery
                      ? const Color(0xFFBBF7D0)
                      : const Color(0xFFFED7AA),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    state.isFreeDelivery
                        ? Icons.check_circle_rounded
                        : Icons.local_shipping_outlined,
                    size: 18,
                    color: state.isFreeDelivery
                        ? const Color(0xFF16A34A)
                        : const Color(0xFFEA580C),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      state.isFreeDelivery
                          ? 'FREE delivery unlocked!'
                          : 'Add Rs ${state.amountNeededForFreeDelivery.toStringAsFixed(0)} more to get FREE delivery',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: state.isFreeDelivery
                            ? const Color(0xFF15803D)
                            : const Color(0xFF9A3412),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 16),

          // Checkout button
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

class _CheckoutButtonState extends State<_CheckoutButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 120),
    lowerBound: 0,
    upperBound: 1,
  );
  late final Animation<double> _scale = Tween<double>(
    begin: 1.0,
    end: 0.96,
  ).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut));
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
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final busy = widget.loading || _isLoading;
    final interactive = widget.enabled && !busy;
    return GestureDetector(
      onTapDown: interactive ? (_) => _c.forward() : null,
      onTapUp: interactive
          ? (_) async {
              _c.reverse();
              await _handleTap();
            }
          : null,
      onTapCancel: () => _c.reverse(),
      child: ScaleTransition(
        scale: _scale,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: double.infinity,
          height: 58,
          decoration: BoxDecoration(
            gradient: widget.enabled || widget.loading
                ? const LinearGradient(
                    colors: [Color(0xFFF26522), Color(0xFFE8401A)],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  )
                : null,
            color: widget.enabled || widget.loading
                ? null
                : const Color(0xFFE0E0E0),
            borderRadius: BorderRadius.circular(999),
            boxShadow: widget.enabled
                ? [
                    BoxShadow(
                      color: _kOrange.withValues(alpha: 0.40),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ]
                : [],
          ),
          child: Center(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: busy
                  ? Row(
                      key: ValueKey('checkout-loading'),
                      mainAxisSize: MainAxisSize.min,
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
                  : Text(
                      'Checkout',
                      key: const ValueKey('checkout-idle'),
                      style: TextStyle(
                        color: widget.enabled ? Colors.white : Colors.grey,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.3,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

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
  const _CartRecommendationsSection({
    required this.state,
    required this.pool,
  });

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
    final remaining = pool
        .where((p) => !suggestedIds.contains(p.id))
        .toList();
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
        const SizedBox(height: 14),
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
        Icon(icon, size: 18, color: _kOrange),
        const SizedBox(width: 6),
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: _kTextDark,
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
      height: 212,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: products.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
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
    final imageUrl = NetworkImageUrl.normalize(product.imageUrl);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 146,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: _kCard,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFEAEAEA)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: double.infinity,
                  color: const Color(0xFFF9F9F9),
                  child: imageUrl.isNotEmpty
                      ? Image.network(
                          imageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const Icon(
                            Icons.shopping_bag_outlined,
                            color: _kTextMid,
                            size: 32,
                          ),
                        )
                      : const Icon(
                          Icons.shopping_bag_outlined,
                          color: _kTextMid,
                          size: 32,
                        ),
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
                fontWeight: FontWeight.w700,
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
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      color: _kTextDark,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: onQuickAdd,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: _kOrangeLight,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _kOrange.withValues(alpha: 0.5),
                      ),
                    ),
                    child: const Text(
                      '+ Add',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: _kOrange,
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
    final freeLabel = widget.freeDeliveryEnabled &&
            widget.freeDeliveryThreshold > 0
        ? 'Free delivery ₹${widget.freeDeliveryThreshold.toStringAsFixed(0)}+'
        : 'Fast delivery';

    final items = <({
      String asset,
      String title,
      String subtitle,
      List<Color> colors,
      Color edgeColor,
    })>[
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
                                errorBuilder: (_, _, _) => Icon(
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
