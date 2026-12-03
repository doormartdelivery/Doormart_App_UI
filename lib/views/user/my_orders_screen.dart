import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/utils/network_image_url.dart';
import '../../models/product_model.dart';
import '../../models/order_model.dart';
import '../../providers/app_state.dart';
import '../../services/api_service.dart';
import '../../services/invoice_pdf_service.dart';
import '../../widgets/toast_widget.dart';
import '../app_page.dart';
import 'cart_screen.dart';
import 'live_order_tracking_screen.dart';

const _kOrange = Color(0xFFE8541A);
const _kOrangeLight = Color(0xFFFFF0EB);
const _kInk = Color(0xFF111827);
const _kGrey = Color(0xFF6B7280);
const _kGreen = Color(0xFF15803D);
const _kGreenLight = Color(0xFFEAF7EF);
const _kRed = Color(0xFFDC2626);
const _kRedLight = Color(0xFFFEECEC);

// ═════════════════════════════════════════════════════════════════════════════
//  PAGE 1 — My Orders (compact list)
// ═════════════════════════════════════════════════════════════════════════════

class MyOrdersScreen extends StatefulWidget {
  const MyOrdersScreen({super.key});
  static const routeName = '/my-orders';

  @override
  State<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends State<MyOrdersScreen> {
  Timer? _refreshTimer;
  List<Map<String, dynamic>> _guestOrders = const [];
  bool _loadingGuestOrders = false;
  String? _guestLookupError;
  Map<String, dynamic>? _trackedGuestOrder;
  final _guestPhoneCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = context.read<AppState>();
      if (state.isGuest) {
        _prefillGuestLookup(state);
        _refreshGuestOrders();
      }
      _refreshTimer?.cancel();
      _refreshTimer = Timer.periodic(const Duration(seconds: 6), (_) {
        if (!mounted) return;
        final current = context.read<AppState>();
        if (current.isGuest) {
          _refreshGuestOrders(silent: true);
        } else {
          current.loadOrders();
        }
      });
    });
  }

  void _prefillGuestLookup(AppState state) {
    if (_guestPhoneCtrl.text.isEmpty) {
      final phone =
          (state.guestDetails?['phone'] ??
                  (state.guestOrderRefs.isNotEmpty
                      ? state.guestOrderRefs.first['phone']
                      : '') ??
                  '')
              .toString();
      _guestPhoneCtrl.text = state.normalizeGuestPhone(phone);
    }
  }

  Future<void> _refreshGuestOrders({bool silent = false}) async {
    final state = context.read<AppState>();
    if (!silent && mounted) {
      setState(() => _loadingGuestOrders = true);
    }
    try {
      final phone = state.normalizeGuestPhone(_guestPhoneCtrl.text);
      final list = phone.length == 10
          ? await state.fetchGuestOrdersByPhone(phone)
          : await state.loadGuestOrdersList();
      if (mounted) {
        setState(() {
          _guestOrders = list;
          if (_trackedGuestOrder == null && list.isNotEmpty) {
            _trackedGuestOrder = list.first;
          }
          _loadingGuestOrders = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingGuestOrders = false);
    }
  }

  Future<void> _trackGuestOrder() async {
    final state = context.read<AppState>();
    final phone = state.normalizeGuestPhone(_guestPhoneCtrl.text);
    if (phone.length != 10) {
      setState(() {
        _guestLookupError = 'Enter a valid 10-digit mobile number.';
      });
      return;
    }
    setState(() {
      _loadingGuestOrders = true;
      _guestLookupError = null;
    });
    try {
      final list = await state.fetchGuestOrdersByPhone(phone);
      if (mounted) {
        setState(() {
          _guestOrders = list;
          _trackedGuestOrder = list.isNotEmpty ? list.first : null;
          _guestLookupError = list.isEmpty
              ? 'No guest orders found for this mobile number.'
              : null;
          _loadingGuestOrders = false;
        });
      }
    } catch (e) {
      if (mounted) {
        final msg = e is ApiException
            ? (e.statusCode == 404
                  ? 'No guest orders found for this mobile number.'
                  : e.message)
            : 'Unable to track order. Please try again.';
        setState(() {
          _guestLookupError = msg;
          _loadingGuestOrders = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _guestPhoneCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppPage(
      title: 'My Orders',
      bottomNavIndex: 1,
      leading: Padding(
        padding: const EdgeInsets.only(left: 16),
        child: _BackButton(
          onTap: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            }
          },
        ),
      ),
      children: [
        Consumer<AppState>(
          builder: (context, state, _) {
            if (state.isGuest) {
              return _GuestOrdersSection(
                phoneCtrl: _guestPhoneCtrl,
                loading: _loadingGuestOrders,
                errorText: _guestLookupError,
                trackedOrder: _trackedGuestOrder,
                orders: _guestOrders,
                onTrack: _trackGuestOrder,
                onSelectOrder: (order) {
                  setState(() => _trackedGuestOrder = order);
                },
              );
            }
            final orders = state.orders;
            if (state.loading && orders.isEmpty) {
              return const LinearProgressIndicator();
            }
            if (orders.isEmpty) {
              return const _EmptyBox(
                icon: Icons.receipt_long_rounded,
                text: 'No orders yet',
              );
            }

            final currentOrders = _currentOrdersFrom(orders);
            final previousOrders = orders
                .where(
                  (order) =>
                      order.status == OrderStatus.delivered ||
                      order.status == OrderStatus.cancelled,
                )
                .toList();
            final totalOrders = orders.length;
            final activeOrders = orders
                .where((order) => _isActive(order.status))
                .length;
            final deliveredOrders = orders
                .where((order) => order.status == OrderStatus.delivered)
                .length;
            final totalSpent = orders
                .where((order) => order.status == OrderStatus.delivered)
                .fold<double>(0, (sum, order) => sum + order.total);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SummaryPanel(
                  totalOrders: totalOrders,
                  activeOrders: activeOrders,
                  deliveredOrders: deliveredOrders,
                  totalSpent: totalSpent,
                ),
                const SizedBox(height: 18),
                _SectionHeader(
                  title: 'Current Orders',
                  count: currentOrders.length,
                ),
                const SizedBox(height: 12),
                if (currentOrders.isEmpty)
                  const _EmptyBox(
                    icon: Icons.local_shipping_outlined,
                    text: 'No active orders right now',
                  )
                else
                  _OrderGrid(orders: currentOrders, prefix: 'current'),
                const SizedBox(height: 22),
                _SectionHeader(
                  title: 'Previous Orders',
                  count: previousOrders.length,
                ),
                const SizedBox(height: 12),
                if (previousOrders.isEmpty)
                  const _EmptyBox(
                    icon: Icons.history_rounded,
                    text: 'No previous orders yet',
                  )
                else
                  _OrderGrid(orders: previousOrders, prefix: 'previous'),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _OrderGrid extends StatelessWidget {
  const _OrderGrid({required this.orders, required this.prefix});

  final List<OrderModel> orders;
  final String prefix;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 700 ? 2 : 1;
        final cardWidth = columns == 1 ? width : (width - 12) / 2;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: orders
              .map(
                (order) => SizedBox(
                  width: cardWidth,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: _OrderTile(
                      key: ValueKey('$prefix-${order.id}-${order.status.name}'),
                      order: order,
                    ),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }
}

/// Small rectangular box with only the key details. Tap → full details page.
class _OrderTile extends StatelessWidget {
  const _OrderTile({super.key, required this.order});

  final OrderModel order;

  @override
  Widget build(BuildContext context) {
    final tone = _toneFor(order.status);
    final itemCount = order.products.length;
    final firstName = order.products.isEmpty ? null : order.products.first.name;
    final preview = firstName == null
        ? 'No item details'
        : itemCount > 1
        ? '$firstName +${itemCount - 1} more'
        : firstName;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFF1F1F1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => OrderDetailsScreen(order: order)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: tone.bg,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(tone.icon, color: tone.fg, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ORDER #${order.displayOrderId}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _kInk,
                          fontWeight: FontWeight.w900,
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        preview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _kGrey,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _formatDate(order.createdAt),
                        style: const TextStyle(
                          color: Color(0xFF9CA3AF),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _StatusPill(status: order.status),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '₹${order.total.toStringAsFixed(2)}',
                          style: const TextStyle(
                            color: _kOrange,
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                          color: Color(0xFF9CA3AF),
                        ),
                      ],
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

// ═════════════════════════════════════════════════════════════════════════════
//  PAGE 2 — Order details (full details of one order)
// ═════════════════════════════════════════════════════════════════════════════

class OrderDetailsScreen extends StatelessWidget {
  const OrderDetailsScreen({super.key, required this.order});

  final OrderModel order;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F6F6),
      body: SafeArea(
        child: Consumer<AppState>(
          builder: (context, state, _) {
            // Pick the freshest copy so status/OTP update live while open.
            final live =
                state.orders.where((o) => o.id == order.id).firstOrNull ??
                order;
            final isCurrent =
                live.status != OrderStatus.delivered &&
                live.status != OrderStatus.cancelled;
            final isCancelled = live.status == OrderStatus.cancelled;
            final tone = _toneFor(live.status);
            final otp = isCurrent
                ? live.deliveryOtpDisplay
                : (live.deliveryOtp ?? '');

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Row(
                    children: [
                      _BackButton(onTap: () => Navigator.pop(context)),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Text(
                          'Order details',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF1A1A1A),
                            letterSpacing: -0.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ── Hero ───────────────────────────────────────────
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: tone.gradient,
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: [
                              BoxShadow(
                                color: tone.gradient.last.withValues(
                                  alpha: 0.28,
                                ),
                                blurRadius: 18,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.2,
                                      ),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      'ORDER #${live.displayOrderId}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  Icon(tone.icon, color: Colors.white),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Text(
                                _statusLabel(live.status),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _formatDate(live.createdAt),
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.86),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  Expanded(
                                    child: _HeroStat(
                                      label: 'Items',
                                      value: '${live.products.length}',
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: _HeroStat(
                                      label: 'Total',
                                      value:
                                          '₹${live.total.toStringAsFixed(2)}',
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // ── Delivery info ──────────────────────────────────
                        _Card(
                          title: 'Delivery details',
                          icon: Icons.place_rounded,
                          child: Column(
                            children: [
                              _InfoRow(
                                label: 'Address',
                                value: live.address.isEmpty
                                    ? '—'
                                    : live.address,
                              ),
                              if (isCancelled &&
                                  live.cancellationReason.isNotEmpty)
                                _InfoRow(
                                  label: 'Cancellation reason',
                                  value: live.cancellationReason,
                                ),
                              if (live.deliveryPersonName != null)
                                _InfoRow(
                                  label: 'Delivery partner',
                                  value: live.deliveryPersonName!,
                                ),
                              _InfoRow(
                                label: 'Total',
                                value: '₹${live.total.toStringAsFixed(2)}',
                                last: true,
                              ),
                            ],
                          ),
                        ),

                        if (otp.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            decoration: BoxDecoration(
                              color: _kOrangeLight,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: const Color(0xFFFFD5C4),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.password_rounded,
                                  color: _kOrange,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                const Text(
                                  'Delivery OTP',
                                  style: TextStyle(
                                    color: _kOrange,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12.5,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  otp,
                                  style: const TextStyle(
                                    color: _kOrange,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 22,
                                    letterSpacing: 4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        // ── Timeline ───────────────────────────────────────
                        if (!isCancelled) ...[
                          const SizedBox(height: 14),
                          _Card(
                            title: 'Status timeline',
                            icon: Icons.timeline_rounded,
                            child: _StatusTimeline(
                              steps: _timelineFor(live.status),
                            ),
                          ),
                        ],

                        // ── Items ──────────────────────────────────────────
                        const SizedBox(height: 14),
                        _Card(
                          title: 'Ordered items',
                          icon: Icons.shopping_bag_rounded,
                          child: live.products.isEmpty
                              ? const Text(
                                  'No item details available',
                                  style: TextStyle(color: _kGrey),
                                )
                              : Column(
                                  children: live.products.map((item) {
                                    final reviewed = state.hasReviewedProduct(
                                      orderId: live.id,
                                      productId: item.id,
                                    );
                                    return Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: 10,
                                      ),
                                      child: _ItemRow(
                                        item: item,
                                        showRate: !isCurrent,
                                        reviewed: reviewed,
                                        onRateTap: reviewed
                                            ? null
                                            : () => _openProductReviewDialog(
                                                context: context,
                                                order: live,
                                                product: item,
                                              ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                        ),

                        // ── Actions ────────────────────────────────────────
                        if (_canTrackDelivery(live)) ...[
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            height: 50,
                            child: ElevatedButton.icon(
                              onPressed: () => Navigator.pushNamed(
                                context,
                                LiveOrderTrackingScreen.routeName,
                                arguments: live,
                              ),
                              icon: const Icon(
                                Icons.location_searching_rounded,
                              ),
                              label: const Text('Track delivery'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _kOrange,
                                foregroundColor: Colors.white,
                                textStyle: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                            ),
                          ),
                        ],
                        if ((live.status == OrderStatus.delivered ||
                                live.deliveredAt != null) &&
                            live.products.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          _ReorderOrderButton(order: live),
                          const SizedBox(height: 10),
                          _DownloadInvoiceButton(order: live),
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
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.icon, required this.child});
  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFF1F1F1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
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
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: _kOrangeLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 16, color: _kOrange),
              ),
              const SizedBox(width: 10),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: _kInk,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, this.last = false});
  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: _kGrey,
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: _kInk,
                fontWeight: FontWeight.w800,
                fontSize: 12.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  Shared helpers / widgets
// ═════════════════════════════════════════════════════════════════════════════

class _BackButton extends StatelessWidget {
  const _BackButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: Colors.white,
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
          color: Color(0xFF1A1A1A),
        ),
      ),
    );
  }
}

class _EmptyBox extends StatelessWidget {
  const _EmptyBox({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFF1F1F1)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: const Color(0xFF9CA3AF)),
          const SizedBox(width: 10),
          Text(
            text,
            style: const TextStyle(
              color: _kGrey,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusTone {
  const _StatusTone({
    required this.fg,
    required this.bg,
    required this.icon,
    required this.gradient,
  });
  final Color fg;
  final Color bg;
  final IconData icon;
  final List<Color> gradient;
}

_StatusTone _toneFor(OrderStatus status) {
  if (status == OrderStatus.delivered) {
    return const _StatusTone(
      fg: _kGreen,
      bg: _kGreenLight,
      icon: Icons.check_circle_rounded,
      gradient: [Color(0xFF16A34A), Color(0xFF22C55E)],
    );
  }
  if (status == OrderStatus.cancelled) {
    return const _StatusTone(
      fg: _kRed,
      bg: _kRedLight,
      icon: Icons.cancel_rounded,
      gradient: [Color(0xFFDC2626), Color(0xFFEF4444)],
    );
  }
  return const _StatusTone(
    fg: _kOrange,
    bg: _kOrangeLight,
    icon: Icons.local_shipping_rounded,
    gradient: [Color(0xFFE8541A), Color(0xFFFF7A2F)],
  );
}

bool _isActive(OrderStatus status) {
  return status == OrderStatus.accepted ||
      status == OrderStatus.packed ||
      status == OrderStatus.assigned ||
      status == OrderStatus.deliveryAccepted ||
      status == OrderStatus.pickedUp ||
      status == OrderStatus.outForDelivery;
}

bool _canTrackDelivery(OrderModel order) {
  return order.status != OrderStatus.delivered &&
      order.status != OrderStatus.cancelled;
}

String _statusLabel(OrderStatus status) {
  return switch (status) {
    OrderStatus.placed => 'PLACED',
    OrderStatus.accepted => 'ACCEPTED',
    OrderStatus.packed => 'PACKED',
    OrderStatus.assigned => 'ASSIGNED',
    OrderStatus.deliveryAccepted => 'DELIVERY ACCEPTED',
    OrderStatus.pickedUp => 'PICKED UP',
    OrderStatus.outForDelivery => 'OUT FOR DELIVERY',
    OrderStatus.delivered => 'DELIVERED',
    OrderStatus.cancelled => 'CANCELLED',
  };
}

List<OrderModel> _currentOrdersFrom(List<OrderModel> orders) {
  return orders
      .where(
        (order) =>
            order.status != OrderStatus.delivered &&
            order.status != OrderStatus.cancelled,
      )
      .toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
}

String _formatDate(DateTime dateTime) {
  final local = dateTime.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  final year = local.year;
  final hour24 = local.hour;
  final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  final period = hour24 >= 12 ? 'PM' : 'AM';
  return '$day/$month/$year, ${hour12.toString().padLeft(2, '0')}:$minute $period';
}

class _DownloadInvoiceButton extends StatefulWidget {
  const _DownloadInvoiceButton({required this.order});

  final OrderModel order;

  @override
  State<_DownloadInvoiceButton> createState() => _DownloadInvoiceButtonState();
}

class _DownloadInvoiceButtonState extends State<_DownloadInvoiceButton> {
  bool _loading = false;

  Future<void> _download() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final savedPath = await downloadCustomerInvoice(widget.order);
      if (mounted && savedPath != null) {
        showToast(context, 'Invoice downloaded successfully');
      }
    } catch (_) {
      if (mounted) showToast(context, 'Bill number is not available yet');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton.icon(
        onPressed: _loading ? null : _download,
        icon: Icon(
          _loading ? Icons.hourglass_top_rounded : Icons.download_rounded,
        ),
        label: Text(_loading ? 'Preparing invoice...' : 'Download invoice'),
        style: OutlinedButton.styleFrom(
          foregroundColor: _kOrange,
          side: const BorderSide(color: Color(0xFFFFB38A)),
          backgroundColor: Colors.white,
          textStyle: const TextStyle(fontWeight: FontWeight.w800),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }
}

class _ReorderOrderButton extends StatefulWidget {
  const _ReorderOrderButton({required this.order});

  final OrderModel order;

  @override
  State<_ReorderOrderButton> createState() => _ReorderOrderButtonState();
}

class _ReorderOrderButtonState extends State<_ReorderOrderButton> {
  bool _loading = false;

  Future<void> _reorder() async {
    if (_loading) return;
    setState(() => _loading = true);
    final state = context.read<AppState>();
    final result = await state.addOrderToCart(widget.order);
    if (!mounted) return;
    setState(() => _loading = false);

    if (!result.hasAddedItems) {
      showToast(
        context,
        state.error ?? 'These items are currently unavailable',
      );
      return;
    }

    final message = result.skippedCount > 0
        ? '${result.addedCount} items added, ${result.skippedCount} unavailable'
        : '${result.addedCount} items added to cart';
    showToast(context, message);
    Navigator.pushNamed(context, CartScreen.routeName);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFFF6A2A), Color(0xFFE8541A)],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: _kOrange.withValues(alpha: 0.22),
              blurRadius: 16,
              offset: const Offset(0, 7),
            ),
          ],
        ),
        child: ElevatedButton.icon(
          onPressed: _loading ? null : _reorder,
          icon: _loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.replay_rounded),
          label: Text(_loading ? 'Adding items...' : 'Reorder this order'),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            foregroundColor: Colors.white,
            disabledForegroundColor: Colors.white.withValues(alpha: 0.78),
            shadowColor: Colors.transparent,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            textStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryPanel extends StatelessWidget {
  const _SummaryPanel({
    required this.totalOrders,
    required this.activeOrders,
    required this.deliveredOrders,
    required this.totalSpent,
  });

  final int totalOrders;
  final int activeOrders;
  final int deliveredOrders;
  final double totalSpent;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFE8541A), Color(0xFFFF7A2F)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: _kOrange.withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Order Summary',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'All your recent order activity at a glance',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.84),
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _SummaryTile(label: 'Total', value: '$totalOrders'),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SummaryTile(label: 'Active', value: '$activeOrders'),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SummaryTile(
                  label: 'Delivered',
                  value: '$deliveredOrders',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _SummaryTile(
            label: 'Total Spent',
            value: '₹${totalSpent.toStringAsFixed(2)}',
            wide: true,
          ),
        ],
      ),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.label,
    required this.value,
    this.wide = false,
  });

  final String label;
  final String value;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: wide ? double.infinity : null,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusTimeline extends StatelessWidget {
  const _StatusTimeline({required this.steps});

  final List<_TimelineStep> steps;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: steps.asMap().entries.map((entry) {
        final index = entry.key;
        final step = entry.value;
        final isLast = index == steps.length - 1;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: step.done ? _kOrange : const Color(0xFFE5E7EB),
                    shape: BoxShape.circle,
                  ),
                ),
                if (!isLast)
                  Container(
                    width: 2,
                    height: 34,
                    color: step.done ? _kOrange : const Color(0xFFE5E7EB),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            step.title,
                            style: TextStyle(
                              color: step.done ? _kOrange : _kInk,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (step.isLive) const _LiveBadge(),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      step.subtitle,
                      style: const TextStyle(color: _kGrey, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      }).toList(),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            color: _kInk,
          ),
        ),
        const SizedBox(width: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: _kOrangeLight,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '$count',
            style: const TextStyle(
              color: _kOrange,
              fontWeight: FontWeight.w900,
              fontSize: 11,
            ),
          ),
        ),
      ],
    );
  }
}

class _TimelineStep {
  const _TimelineStep({
    required this.title,
    required this.subtitle,
    required this.done,
    this.isLive = false,
  });
  final String title;
  final String subtitle;
  final bool done;
  final bool isLive;
}

List<_TimelineStep> _timelineFor(OrderStatus status) {
  final placed = _TimelineStep(
    title: 'Order Placed',
    subtitle: 'Received by system',
    done: true,
  );
  final processing = _TimelineStep(
    title: 'Processing',
    subtitle: 'Order is being prepared',
    done:
        status == OrderStatus.accepted ||
        status == OrderStatus.packed ||
        status == OrderStatus.assigned ||
        status == OrderStatus.deliveryAccepted ||
        status == OrderStatus.pickedUp ||
        status == OrderStatus.outForDelivery ||
        status == OrderStatus.delivered,
    isLive: status != OrderStatus.delivered && status != OrderStatus.cancelled,
  );
  final inTransit = _TimelineStep(
    title: 'In Transit',
    subtitle: 'Delivery is on the way',
    done:
        status == OrderStatus.pickedUp ||
        status == OrderStatus.outForDelivery ||
        status == OrderStatus.deliveryAccepted ||
        status == OrderStatus.delivered,
  );
  final delivered = _TimelineStep(
    title: 'Delivered',
    subtitle: 'Order completed',
    done: status == OrderStatus.delivered,
  );
  return [placed, processing, inTransit, delivered];
}

class _LiveBadge extends StatefulWidget {
  const _LiveBadge();

  @override
  State<_LiveBadge> createState() => _LiveBadgeState();
}

class _LiveBadgeState extends State<_LiveBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final scale = 0.95 + (_controller.value * 0.08);
        final opacity = 0.62 + (_controller.value * 0.38);
        return Transform.scale(
          scale: scale,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: _kOrange.withValues(alpha: opacity),
              borderRadius: BorderRadius.circular(999),
              boxShadow: [
                BoxShadow(
                  color: _kOrange.withValues(alpha: 0.25),
                  blurRadius: 10,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: const Text(
              'LIVE',
              style: TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.7,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.item,
    this.showRate = false,
    this.reviewed = false,
    this.onRateTap,
  });

  final ProductModel item;
  final bool showRate;
  final bool reviewed;
  final VoidCallback? onRateTap;

  @override
  Widget build(BuildContext context) {
    final imageUrl = NetworkImageUrl.normalize(item.imageUrl);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE9EEF5)),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 54,
              height: 54,
              color: _kOrangeLight,
              child: imageUrl.isNotEmpty
                  ? Image.network(
                      imageUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => const Icon(
                        Icons.shopping_bag_outlined,
                        color: _kOrange,
                      ),
                    )
                  : const Icon(Icons.shopping_bag_outlined, color: _kOrange),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: _kInk,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${item.category} • ${item.unit}',
                  style: const TextStyle(color: _kGrey, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '₹${item.price.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  color: _kOrange,
                ),
              ),
              if (showRate) ...[
                const SizedBox(height: 6),
                reviewed
                    ? const _RatedChip()
                    : TextButton.icon(
                        onPressed: onRateTap,
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          foregroundColor: _kOrange,
                          backgroundColor: _kOrangeLight,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        icon: const Icon(Icons.star_rounded, size: 15),
                        label: const Text(
                          'Rate',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _RatedChip extends StatelessWidget {
  const _RatedChip();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: _kGreenLight,
        borderRadius: BorderRadius.circular(999),
      ),
      child: const Text(
        'Rated',
        style: TextStyle(
          color: _kGreen,
          fontWeight: FontWeight.w900,
          fontSize: 11,
        ),
      ),
    );
  }
}

Future<void> _openProductReviewDialog({
  required BuildContext context,
  required OrderModel order,
  required ProductModel product,
}) async {
  final appState = context.read<AppState>();
  final messenger = ScaffoldMessenger.of(context);
  double rating = 0;
  bool submitting = false;
  final commentCtrl = TextEditingController();
  ModalRoute<void>? dialogRoute;

  final submitted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      dialogRoute = ModalRoute.of(dialogContext);
      return StatefulBuilder(
        builder: (dialogContext, setModalState) {
          Future<void> submit() async {
            if (rating <= 0 || submitting) return;
            setModalState(() => submitting = true);
            try {
              await appState.submitProductReview(
                orderId: order.id,
                productId: product.id,
                rating: rating,
                comment: commentCtrl.text.trim(),
                // Rebuild the order screen only after the dialog is disposed.
                notify: false,
              );
              if (!dialogContext.mounted) return;
              Navigator.pop(dialogContext, true);
            } catch (e) {
              if (!dialogContext.mounted) return;
              setModalState(() => submitting = false);
              messenger.showSnackBar(
                SnackBar(
                  content: Text(e.toString().replaceFirst('Exception: ', '')),
                ),
              );
            }
          }

          final feedbackLabel = _ratingFeedbackLabel(rating);

          return Dialog(
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 24,
            ),
            backgroundColor: Colors.transparent,
            elevation: 0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(30),
                child: Material(
                  color: Colors.white,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(20, 18, 12, 18),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Color(0xFFE8541A), Color(0xFFFF8A3D)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.18),
                                  ),
                                ),
                                child: const Icon(
                                  Icons.star_rounded,
                                  color: Colors.white,
                                  size: 26,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Rate your order',
                                      style: TextStyle(
                                        color: Colors.white.withValues(
                                          alpha: 0.92,
                                        ),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.2,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      product.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 18,
                                        fontWeight: FontWeight.w900,
                                        height: 1.15,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                onPressed: submitting
                                    ? null
                                    : () => Navigator.pop(dialogContext),
                                icon: const Icon(
                                  Icons.close_rounded,
                                  color: Colors.white,
                                ),
                                tooltip: 'Close',
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  _ReviewInfoChip(
                                    icon: Icons.receipt_long_rounded,
                                    label: order.displayOrderId,
                                  ),
                                  _ReviewInfoChip(
                                    icon: Icons.shopping_bag_rounded,
                                    label: product.category,
                                  ),
                                  const _ReviewInfoChip(
                                    icon: Icons.verified_rounded,
                                    label: 'Delivered order',
                                  ),
                                ],
                              ),
                              const SizedBox(height: 18),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(22),
                                  border: Border.all(
                                    color: const Color(0xFFE8EEF5),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const Text(
                                          'How was the product?',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w900,
                                            color: _kInk,
                                          ),
                                        ),
                                        const Spacer(),
                                        AnimatedSwitcher(
                                          duration: const Duration(
                                            milliseconds: 180,
                                          ),
                                          child: Text(
                                            feedbackLabel,
                                            key: ValueKey(feedbackLabel),
                                            style: TextStyle(
                                              color: rating > 0
                                                  ? _kOrange
                                                  : _kGrey,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: List.generate(5, (index) {
                                        final starValue = index + 1;
                                        final filled = rating >= starValue;
                                        return Expanded(
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 3,
                                            ),
                                            child: InkWell(
                                              borderRadius:
                                                  BorderRadius.circular(18),
                                              onTap: submitting
                                                  ? null
                                                  : () => setModalState(
                                                      () => rating = starValue
                                                          .toDouble(),
                                                    ),
                                              child: AnimatedContainer(
                                                duration: const Duration(
                                                  milliseconds: 150,
                                                ),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      vertical: 10,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: filled
                                                      ? _kOrangeLight
                                                      : Colors.white,
                                                  borderRadius:
                                                      BorderRadius.circular(18),
                                                  border: Border.all(
                                                    color: filled
                                                        ? const Color(
                                                            0xFFFFC7AF,
                                                          )
                                                        : const Color(
                                                            0xFFE5E7EB,
                                                          ),
                                                  ),
                                                ),
                                                child: Column(
                                                  children: [
                                                    Icon(
                                                      filled
                                                          ? Icons.star_rounded
                                                          : Icons
                                                                .star_border_rounded,
                                                      color: filled
                                                          ? _kOrange
                                                          : const Color(
                                                              0xFF9CA3AF,
                                                            ),
                                                      size: 28,
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Text(
                                                      starValue.toString(),
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        color: filled
                                                            ? _kOrange
                                                            : _kGrey,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      }),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      rating > 0
                                          ? _ratingPromptLabel(rating)
                                          : 'Tap a star to rate your experience',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: _kGrey,
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              TextField(
                                controller: commentCtrl,
                                maxLines: 4,
                                enabled: !submitting,
                                textInputAction: TextInputAction.newline,
                                decoration: InputDecoration(
                                  labelText: 'Write a comment',
                                  hintText:
                                      'Share what you liked or what could improve',
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFC),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 16,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(18),
                                    borderSide: const BorderSide(
                                      color: Color(0xFFE5E7EB),
                                    ),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(18),
                                    borderSide: const BorderSide(
                                      color: Color(0xFFE5E7EB),
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(18),
                                    borderSide: const BorderSide(
                                      color: _kOrange,
                                      width: 1.4,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 18),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: submitting
                                          ? null
                                          : () => Navigator.pop(dialogContext),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(
                                          0xFF374151,
                                        ),
                                        side: const BorderSide(
                                          color: Color(0xFFD1D5DB),
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 14,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                        ),
                                      ),
                                      child: const Text(
                                        'Cancel',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: FilledButton(
                                      onPressed: submitting || rating <= 0
                                          ? null
                                          : submit,
                                      style: FilledButton.styleFrom(
                                        backgroundColor: _kOrange,
                                        disabledBackgroundColor: const Color(
                                          0xFFF0B69E,
                                        ),
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 14,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                        ),
                                      ),
                                      child: AnimatedSwitcher(
                                        duration: const Duration(
                                          milliseconds: 180,
                                        ),
                                        child: submitting
                                            ? const SizedBox(
                                                key: ValueKey('loading'),
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2.2,
                                                      color: Colors.white,
                                                    ),
                                              )
                                            : const Text(
                                                'Submit review',
                                                key: ValueKey('label'),
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w900,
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
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );

  // Wait until the dialog route is fully removed from the navigator before
  // rebuilding the app. Rebuilding the root MaterialApp while the dialog is
  // mid-teardown leaves stale inherited-widget dependents behind and trips
  // Flutter's '_dependents.isEmpty' assertion on the next frame.
  await dialogRoute?.completed;
  commentCtrl.dispose();

  if (submitted == true) {
    appState.notifyReviewSubmitted();
    messenger.showSnackBar(
      const SnackBar(content: Text('Thanks for your rating')),
    );
  }
}

String _ratingFeedbackLabel(double rating) {
  if (rating >= 5) return 'Excellent';
  if (rating >= 4) return 'Very good';
  if (rating >= 3) return 'Good';
  if (rating >= 2) return 'Needs improvement';
  if (rating > 0) return 'Poor';
  return 'Select a rating';
}

String _ratingPromptLabel(double rating) {
  if (rating >= 5) return 'Excellent choice. Tell us what stood out.';
  if (rating >= 4) return 'Great. A short note helps other customers too.';
  if (rating >= 3) return 'Thanks. Share what could be better.';
  if (rating >= 2) return 'We appreciate the feedback. Tell us what failed.';
  return 'Please choose a rating to continue.';
}

class _ReviewInfoChip extends StatelessWidget {
  const _ReviewInfoChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7F2),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFFFD5C0)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: _kOrange),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: Color(0xFF7C2D12),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    final tone = _toneFor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: tone.bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        _statusLabel(status),
        style: TextStyle(
          color: tone.fg,
          fontWeight: FontWeight.w800,
          fontSize: 10,
        ),
      ),
    );
  }
}

class _GuestOrdersSection extends StatelessWidget {
  const _GuestOrdersSection({
    required this.phoneCtrl,
    required this.loading,
    required this.errorText,
    required this.trackedOrder,
    required this.orders,
    required this.onTrack,
    required this.onSelectOrder,
  });

  final TextEditingController phoneCtrl;
  final bool loading;
  final String? errorText;
  final Map<String, dynamic>? trackedOrder;
  final List<Map<String, dynamic>> orders;
  final VoidCallback onTrack;
  final ValueChanged<Map<String, dynamic>> onSelectOrder;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE5E7EB)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Track Guest Order',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: _kInk,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Enter the 10-digit mobile number used at checkout.',
                style: TextStyle(fontSize: 12, color: _kGrey),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                maxLength: 10,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: 'Mobile number',
                  counterText: '',
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              if (errorText != null) ...[
                const SizedBox(height: 8),
                Text(
                  errorText!,
                  style: const TextStyle(color: _kRed, fontSize: 12),
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: loading ? null : onTrack,
                  icon: loading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.search_rounded, size: 18),
                  label: const Text('Track Order'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _kOrange,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (trackedOrder != null) ...[
          const SizedBox(height: 18),
          const _SectionHeader(title: 'Tracked Order', count: 1),
          const SizedBox(height: 10),
          _GuestOrderCard(data: trackedOrder!, expanded: true),
        ],
        const SizedBox(height: 20),
        _SectionHeader(title: 'Recent Guest Orders', count: orders.length),
        const SizedBox(height: 10),
        if (loading && orders.isEmpty)
          const LinearProgressIndicator()
        else if (orders.isEmpty)
          const _EmptyBox(
            icon: Icons.receipt_long_rounded,
            text: 'No guest orders found on this device yet',
          )
        else
          for (final order in orders) ...[
            _GuestOrderCard(
              data: order,
              expanded: false,
              onTap: () => onSelectOrder(order),
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class _GuestOrderCard extends StatelessWidget {
  const _GuestOrderCard({
    required this.data,
    required this.expanded,
    this.onTap,
  });

  final Map<String, dynamic> data;
  final bool expanded;
  final VoidCallback? onTap;

  static const _steps = [
    'placed',
    'confirmed',
    'packed',
    'shipped',
    'delivered',
  ];

  static int _trackingStepIndex(String value) {
    final status = value.toLowerCase().replaceAll(RegExp(r'[_-]+'), ' ').trim();
    if (status.isEmpty) return 0;
    if (status.contains('deliver') || status.contains('complete')) return 4;
    if (status.contains('ship') ||
        status.contains('dispatch') ||
        status.contains('out for') ||
        status.contains('transit') ||
        status.contains('picked')) {
      return 3;
    }
    if (status.contains('pack') || status.contains('ready')) return 2;
    if (status.contains('confirm') ||
        status.contains('accept') ||
        status.contains('process') ||
        status.contains('prepar') ||
        status.contains('waiting')) {
      return 1;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final orderNumber =
        (data['orderNumber'] ?? data['invoiceNumber'] ?? data['id'] ?? data['_id'] ?? '')
            .toString();
    final status = (data['status'] ?? 'placed').toString().toLowerCase();
    final total = (data['total'] as num?)?.toDouble() ?? 0;
    final paymentMethod = (data['paymentMethod'] ?? 'Online').toString();
    final paymentStatus = (data['paymentStatus'] ?? '').toString();
    final deliveryOtp = (data['deliveryOtp'] ?? '').toString();
    final rawItems = (data['items'] ?? data['products']) as List<dynamic>? ?? const [];
    final items = rawItems.whereType<Map<String, dynamic>>().toList();
    final currentStep = _trackingStepIndex(status);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE5E7EB)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    orderNumber,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _kInk,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: status == 'delivered' ? _kGreenLight : _kOrangeLight,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    status.toUpperCase(),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: status == 'delivered' ? _kGreen : _kOrange,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Total: ₹${total.toStringAsFixed(0)} · ${paymentMethod.toUpperCase()}${paymentStatus.isNotEmpty ? ' ($paymentStatus)' : ''}',
              style: const TextStyle(fontSize: 13, color: _kGrey),
            ),
            if (deliveryOtp.isNotEmpty && status != 'delivered') ...[
              const SizedBox(height: 6),
              Text(
                'Delivery OTP: $deliveryOtp',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _kInk,
                ),
              ),
            ],
            if (expanded) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  for (var i = 0; i < _steps.length; i++) ...[
                    Expanded(
                      child: Column(
                        children: [
                          Container(
                            height: 6,
                            decoration: BoxDecoration(
                              color: i <= currentStep
                                  ? _kOrange
                                  : const Color(0xFFE5E7EB),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _steps[i],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: i <= currentStep
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: i <= currentStep ? _kInk : _kGrey,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (i != _steps.length - 1) const SizedBox(width: 4),
                  ],
                ],
              ),
              if (items.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Divider(),
                const SizedBox(height: 6),
                for (final item in items)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${item['name'] ?? 'Product'} × ${item['quantity'] ?? 1} (${item['unit'] ?? 'pcs'})',
                            style: const TextStyle(fontSize: 13, color: _kInk),
                          ),
                        ),
                        Text(
                          '₹${(((item['price'] as num?)?.toDouble() ?? 0) * ((item['quantity'] as num?)?.toInt() ?? 1)).toStringAsFixed(0)}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _kInk,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
            if (status == 'delivered') ...[
              const SizedBox(height: 12),
              _DownloadInvoiceButton(
                order: OrderModel.fromJson({
                  ...data,
                  if (data['products'] == null && data['items'] is List)
                    'products': data['items'],
                  if (data['invoiceNumber'] == null &&
                      data['orderNumber'] != null)
                    'invoiceNumber': data['orderNumber'],
                }),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
