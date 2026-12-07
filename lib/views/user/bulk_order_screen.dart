import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/utils/network_image_url.dart';
import '../../models/product_model.dart';
import '../../providers/app_state.dart';
import '../../services/session_service.dart';
import '../../widgets/toast_widget.dart';
import 'user_home_screen.dart';

const _kOrange = Color(0xFFE8541A);
const _kOrangeDeep = Color(0xFFB83A0B);
const _kOrangeLight = Color(0xFFFFF1E6);
const _kBg = Color(0xFFFFF8F2);
const _kInk = Color(0xFF431407);
const _kMuted = Color(0xFF9A6A4A);
const _kBorder = Color(0xFFFED7AA);

const _kBulkUnits = <String>[
  'piece',
  'kg',
  'gram',
  'litre',
  'ml',
  'box',
  'pack',
  'case',
  'dozen',
];

class _SelectedCatalogItem {
  _SelectedCatalogItem({
    required this.id,
    required this.name,
    required this.sku,
    required this.quantity,
    required this.unit,
  });

  final String id;
  final String name;
  final String sku;
  String quantity;
  String unit;
}

class _CustomBulkItem {
  _CustomBulkItem({
    required this.id,
    required this.name,
    required this.quantity,
    required this.unit,
    required this.details,
  });

  final String id;
  final String name;
  final String quantity;
  final String unit;
  final String details;
}

class BulkOrderScreen extends StatefulWidget {
  const BulkOrderScreen({super.key});
  static const routeName = '/bulk-order';

  @override
  State<BulkOrderScreen> createState() => _BulkOrderScreenState();
}

class _BulkOrderScreenState extends State<BulkOrderScreen> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();

  final _customNameCtrl = TextEditingController();
  final _customQtyCtrl = TextEditingController();
  final _customDetailsCtrl = TextEditingController();
  String _customUnit = 'piece';

  DateTime? _deliveryDate;
  String _searchQuery = '';
  final List<_SelectedCatalogItem> _selectedItems = [];
  final List<_CustomBulkItem> _customItems = [];
  bool _submitting = false;
  String? _requestNumber;
  bool _hydrated = false;
  Map<String, dynamic>? _lastBulkOrder;
  final _sessionService = SessionService();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hydrated) return;
    _hydrated = true;
    final state = context.read<AppState>();
    if (state.products.isEmpty) {
      state.loadProducts();
    }
    if (state.signedIn && state.user != null) {
      _nameCtrl.text = state.user!.name;
      _phoneCtrl.text = state.normalizeGuestPhone(state.user!.phone);
      _emailCtrl.text = state.user!.email ?? '';
      if (state.selectedAddress != null) {
        _addressCtrl.text = state.selectedAddress!.fullAddress;
      }
    } else if (state.guestDetails != null) {
      _nameCtrl.text = (state.guestDetails!['name'] ?? '').toString();
      _phoneCtrl.text = state.normalizeGuestPhone(
        (state.guestDetails!['phone'] ?? '').toString(),
      );
      _emailCtrl.text = (state.guestDetails!['email'] ?? '').toString();
      final addr = state.guestAddressModel();
      if (addr != null) {
        _addressCtrl.text = addr.fullAddress;
      }
    }
    _loadLastBulkOrder();
  }

  Future<void> _loadLastBulkOrder() async {
    final saved = await _sessionService.getLastBulkOrder();
    if (saved != null && mounted) {
      setState(() => _lastBulkOrder = saved);
    }
  }

  void _applyLastBulkOrder() {
    final saved = _lastBulkOrder;
    if (saved == null) return;
    HapticFeedback.lightImpact();
    final savedCatalog = (saved['selectedItems'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(
          (item) => _SelectedCatalogItem(
            id: (item['id'] ?? '').toString(),
            name: (item['name'] ?? 'Product').toString(),
            sku: (item['sku'] ?? '').toString(),
            quantity: (item['quantity'] ?? '1').toString(),
            unit: (item['unit'] ?? 'piece').toString(),
          ),
        )
        .where((item) => item.id.isNotEmpty)
        .toList();
    final savedCustom = (saved['customItems'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(
          (item) => _CustomBulkItem(
            id: (item['id'] ?? '${DateTime.now().millisecondsSinceEpoch}')
                .toString(),
            name: (item['name'] ?? '').toString(),
            quantity: (item['quantity'] ?? '1').toString(),
            unit: (item['unit'] ?? 'piece').toString(),
            details: (item['details'] ?? '').toString(),
          ),
        )
        .where((item) => item.name.isNotEmpty)
        .toList();

    setState(() {
      _selectedItems
        ..clear()
        ..addAll(savedCatalog);
      _customItems
        ..clear()
        ..addAll(savedCustom);
      if ((saved['name'] ?? '').toString().trim().isNotEmpty) {
        _nameCtrl.text = saved['name'].toString();
      }
      if ((saved['phone'] ?? '').toString().trim().isNotEmpty) {
        _phoneCtrl.text = saved['phone'].toString();
      }
      if ((saved['email'] ?? '').toString().trim().isNotEmpty) {
        _emailCtrl.text = saved['email'].toString();
      }
      if ((saved['address'] ?? '').toString().trim().isNotEmpty) {
        _addressCtrl.text = saved['address'].toString();
      }
      if ((saved['notes'] ?? '').toString().trim().isNotEmpty) {
        _notesCtrl.text = saved['notes'].toString();
      }
      _requestNumber = null;
    });
    showToast(
      context,
      'Last bulk order loaded. Edit items and submit when ready.',
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _addressCtrl.dispose();
    _notesCtrl.dispose();
    _searchCtrl.dispose();
    _customNameCtrl.dispose();
    _customQtyCtrl.dispose();
    _customDetailsCtrl.dispose();
    super.dispose();
  }

  int get _totalLines => _selectedItems.length + _customItems.length;

  void _addCatalogProduct(ProductModel product) {
    if (_selectedItems.any((item) => item.id == product.id)) return;
    HapticFeedback.lightImpact();
    setState(() {
      _selectedItems.add(
        _SelectedCatalogItem(
          id: product.id,
          name: product.name,
          sku: '',
          quantity: '1',
          unit: product.unit.trim().isNotEmpty ? product.unit.trim() : 'piece',
        ),
      );
    });
  }

  void _addCustomItem() {
    final name = _customNameCtrl.text.trim();
    final qty = _customQtyCtrl.text.trim();
    if (name.isEmpty || qty.isEmpty) {
      showToast(context, 'Enter the custom item and quantity');
      return;
    }
    final parsedQty = double.tryParse(qty);
    if (parsedQty == null || parsedQty <= 0) {
      showToast(context, 'Enter a valid quantity');
      return;
    }
    HapticFeedback.lightImpact();
    setState(() {
      _customItems.add(
        _CustomBulkItem(
          id: '${DateTime.now().millisecondsSinceEpoch}-${_customItems.length}',
          name: name,
          quantity: qty,
          unit: _customUnit,
          details: _customDetailsCtrl.text.trim(),
        ),
      );
      _customNameCtrl.clear();
      _customQtyCtrl.clear();
      _customDetailsCtrl.clear();
      _customUnit = 'piece';
    });
  }

  String _compileItems() {
    final catalog = _selectedItems
        .map(
          (item) =>
              '- ${item.name}${item.sku.isNotEmpty ? ' [SKU: ${item.sku}]' : ''}: ${item.quantity} ${item.unit}',
        )
        .toList();
    final custom = _customItems
        .map(
          (item) =>
              '- ${item.name}: ${item.quantity} ${item.unit}${item.details.isNotEmpty ? ' (${item.details})' : ''}',
        )
        .toList();
    return [
      if (catalog.isNotEmpty) ...['CATALOG ITEMS', ...catalog],
      if (custom.isNotEmpty) ...['NON-CATALOG ITEMS', ...custom],
    ].join('\n');
  }

  Future<void> _pickDeliveryDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _deliveryDate ?? now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(() => _deliveryDate = picked);
    }
  }

  Future<void> _submit() async {
    final state = context.read<AppState>();
    final name = _nameCtrl.text.trim();
    final phone = state.normalizeGuestPhone(_phoneCtrl.text);
    final email = _emailCtrl.text.trim();
    final address = _addressCtrl.text.trim();

    if (name.isEmpty) {
      showToast(context, 'Enter your name');
      return;
    }
    if (phone.length != 10) {
      showToast(context, 'Enter a valid 10-digit mobile number');
      return;
    }
    if (_totalLines == 0) {
      showToast(context, 'Add at least one product');
      return;
    }
    for (final item in _selectedItems) {
      final qty = double.tryParse(item.quantity.trim());
      if (qty == null || qty <= 0) {
        showToast(context, 'Enter a valid quantity for ${item.name}');
        return;
      }
    }
    if (address.isEmpty) {
      showToast(context, 'Enter your delivery address');
      return;
    }

    setState(() => _submitting = true);
    try {
      final response =
          await state.apiService.post(
                '/bulk-orders',
                token: state.token,
                body: {
                  'name': name,
                  'phone': phone,
                  if (email.isNotEmpty) 'email': email,
                  if (_deliveryDate != null)
                    'deliveryDate': _deliveryDate!
                        .toIso8601String()
                        .split('T')
                        .first,
                  'address': address,
                  if (_notesCtrl.text.trim().isNotEmpty)
                    'notes': _notesCtrl.text.trim(),
                  'products': _compileItems(),
                  'quantity': '$_totalLines product line(s)',
                },
              )
              as Map<String, dynamic>;
      final savedSnapshot = <String, dynamic>{
        'requestNumber': (response['requestNumber'] ?? '').toString(),
        'name': name,
        'phone': phone,
        'email': email,
        'address': address,
        'notes': _notesCtrl.text.trim(),
        'selectedItems': _selectedItems
            .map(
              (item) => {
                'id': item.id,
                'name': item.name,
                'sku': item.sku,
                'quantity': item.quantity,
                'unit': item.unit,
              },
            )
            .toList(),
        'customItems': _customItems
            .map(
              (item) => {
                'id': item.id,
                'name': item.name,
                'quantity': item.quantity,
                'unit': item.unit,
                'details': item.details,
              },
            )
            .toList(),
        'savedAt': DateTime.now().toIso8601String(),
      };
      await _sessionService.saveLastBulkOrder(savedSnapshot);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() {
        _lastBulkOrder = savedSnapshot;
        _requestNumber = (response['requestNumber'] ?? '').toString();
        _selectedItems.clear();
        _customItems.clear();
        _notesCtrl.clear();
        _deliveryDate = null;
      });
    } catch (e) {
      if (!mounted) return;
      showToast(context, 'Unable to submit bulk order request: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  InputDecoration _inputDecoration(
    String label, {
    String? hint,
    IconData? icon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: icon == null ? null : Icon(icon, color: _kOrange, size: 19),
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _kBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _kBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _kOrange, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_requestNumber != null && _requestNumber!.isNotEmpty) {
      return Scaffold(
        backgroundColor: _kBg,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 440),
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: _kBorder),
                  boxShadow: [
                    BoxShadow(
                      color: _kOrange.withValues(alpha: 0.14),
                      blurRadius: 28,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 78,
                      height: 78,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [Color(0xFFFF9A2E), _kOrange],
                        ),
                      ),
                      child: const Icon(
                        Icons.check_circle_rounded,
                        color: Colors.white,
                        size: 42,
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Bulk request received',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        color: _kInk,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Our team will review stock, bulk pricing and delivery timing, then contact you shortly.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: _kMuted,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        vertical: 16,
                        horizontal: 18,
                      ),
                      decoration: BoxDecoration(
                        color: _kInk,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: const Color(0xFFFCD34D).withValues(alpha: 0.6),
                        ),
                      ),
                      child: Column(
                        children: [
                          const Text(
                            'REQUEST ID',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFFFED7AA),
                              letterSpacing: 1.0,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _requestNumber!,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFFDE68A),
                              letterSpacing: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () => setState(() => _requestNumber = null),
                        style: FilledButton.styleFrom(
                          backgroundColor: _kOrange,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: const Text(
                          'Submit another request',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () => Navigator.pushNamedAndRemoveUntil(
                          context,
                          UserHomeScreen.routeName,
                          (route) => false,
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _kOrangeDeep,
                          side: const BorderSide(color: _kBorder),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: const Text(
                          'Back to Home',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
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

    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Bulk Order Desk',
          style: TextStyle(fontWeight: FontWeight.w900, color: _kInk),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: _kInk),
          onPressed: () => Navigator.maybePop(context),
        ),
      ),
      body: Consumer<AppState>(
        builder: (context, state, _) {
          final needle = _searchQuery.trim().toLowerCase();
          final catalog = state.products
              .where((p) {
                if (needle.isEmpty) return true;
                return p.name.toLowerCase().contains(needle) ||
                    p.category.toLowerCase().contains(needle);
              })
              .take(30)
              .toList(growable: false);

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Hero card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFF8A1F), Color(0xFFF97316), _kOrange],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: _kOrange.withValues(alpha: 0.3),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.assignment_rounded,
                              size: 14,
                              color: Colors.white,
                            ),
                            SizedBox(width: 6),
                            Text(
                              'Bulk order desk',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Build your bulk order',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Pick catalog items or add custom items, then request a custom bulk quotation.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.white,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _StepPill(
                            num: '1',
                            label: 'Pick items ($_totalLines)',
                            done: _totalLines > 0,
                          ),
                          _StepPill(
                            num: '2',
                            label: 'Delivery details',
                            done: _addressCtrl.text.trim().isNotEmpty,
                          ),
                          const _StepPill(
                            num: '3',
                            label: 'Get quote',
                            done: false,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                if (_lastBulkOrder != null) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: _kBorder),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: _kOrangeLight,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.history_rounded,
                            color: _kOrange,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Last request: ${(_lastBulkOrder!['requestNumber'] ?? 'Saved').toString()}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: _kInk,
                                ),
                              ),
                              const Text(
                                'Load your previous items and edit before submitting.',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: _kMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: _applyLastBulkOrder,
                          style: FilledButton.styleFrom(
                            backgroundColor: _kOrange,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'Reorder',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // Step 1: Catalog Selection
                _SectionPanel(
                  stepLabel: 'Step 1',
                  title: 'Pick from Catalog',
                  subtitle:
                      'Search products and tap + to add to your bulk list',
                  trailing: _CountBadge('$_totalLines item(s)'),
                  child: Column(
                    children: [
                      TextField(
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() => _searchQuery = v),
                        decoration: _inputDecoration(
                          'Search catalog products',
                          hint: 'e.g. Rice, Oil, Dal, Sugar...',
                          icon: Icons.search_rounded,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        height: 230,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFAF5),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: _kBorder),
                        ),
                        child: catalog.isEmpty
                            ? const Center(
                                child: Text(
                                  'No matching products found',
                                  style: TextStyle(
                                    color: _kMuted,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(10),
                                itemCount: catalog.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (context, index) {
                                  final product = catalog[index];
                                  final added = _selectedItems.any(
                                    (e) => e.id == product.id,
                                  );
                                  final img = NetworkImageUrl.normalize(
                                    product.imageUrl,
                                  );
                                  return Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: added
                                          ? _kOrangeLight
                                          : Colors.white,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: added
                                            ? _kOrange.withValues(alpha: 0.45)
                                            : const Color(0xFFFFE0C2),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          child: Container(
                                            width: 44,
                                            height: 44,
                                            color: const Color(0xFFFFF3E3),
                                            child: img.isNotEmpty
                                                ? Image.network(
                                                    img,
                                                    fit: BoxFit.cover,
                                                    errorBuilder: (_, _, _) =>
                                                        const Icon(
                                                          Icons
                                                              .inventory_2_outlined,
                                                          color: _kOrange,
                                                        ),
                                                  )
                                                : const Icon(
                                                    Icons.inventory_2_outlined,
                                                    color: _kOrange,
                                                  ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                product.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w800,
                                                  color: _kInk,
                                                ),
                                              ),
                                              Text(
                                                '₹${product.price.toStringAsFixed(0)} · ${product.unit}',
                                                style: const TextStyle(
                                                  fontSize: 11.5,
                                                  color: _kMuted,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          onPressed: added
                                              ? null
                                              : () =>
                                                    _addCatalogProduct(product),
                                          icon: Icon(
                                            added
                                                ? Icons.check_circle_rounded
                                                : Icons.add_circle_rounded,
                                            color: _kOrange,
                                            size: 28,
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
                ),

                const SizedBox(height: 16),

                // Non-catalog / Custom item builder
                _SectionPanel(
                  stepLabel: 'Optional',
                  title: 'Add Custom / Non-Catalog Item',
                  subtitle: 'Need something not listed above? Add it here.',
                  child: Column(
                    children: [
                      TextField(
                        controller: _customNameCtrl,
                        decoration: _inputDecoration(
                          'Item name *',
                          hint: 'e.g. Basmati Rice 25kg',
                          icon: Icons.add_box_outlined,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _customQtyCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: _inputDecoration(
                                'Quantity *',
                                hint: 'e.g. 10',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: _customUnit,
                              decoration: _inputDecoration('Unit'),
                              items: _kBulkUnits
                                  .map(
                                    (u) => DropdownMenuItem(
                                      value: u,
                                      child: Text(u),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) setState(() => _customUnit = v);
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _customDetailsCtrl,
                        decoration: _inputDecoration(
                          'Brand / details (optional)',
                          hint: 'Preferred brand, grade, or packaging',
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _addCustomItem,
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Add Custom Item'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _kOrangeDeep,
                            backgroundColor: _kOrangeLight,
                            side: const BorderSide(color: _kBorder),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Bulk List Summary
                _SectionPanel(
                  stepLabel: 'Your List',
                  title: 'Bulk Order List',
                  subtitle: _totalLines == 0
                      ? 'Your bulk list is empty. Add products above.'
                      : 'Review quantities and units before submitting',
                  trailing: _CountBadge('$_totalLines line(s)'),
                  child: _totalLines == 0
                      ? Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFAF5),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: _kBorder),
                          ),
                          child: const Text(
                            'Your bulk list is empty. Add products from the catalog or custom item form.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: _kMuted,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        )
                      : Column(
                          children: [
                            for (final item in _selectedItems) ...[
                              _SelectedItemCard(
                                name: item.name,
                                badge: item.sku.isNotEmpty
                                    ? 'SKU: ${item.sku}'
                                    : 'Catalog',
                                quantity: item.quantity,
                                unit: item.unit,
                                onQtyChanged: (val) => item.quantity = val,
                                onUnitChanged: (val) =>
                                    setState(() => item.unit = val),
                                onRemove: () => setState(
                                  () => _selectedItems.removeWhere(
                                    (e) => e.id == item.id,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
                            for (final item in _customItems) ...[
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: _kOrangeLight,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: _kBorder),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${item.name}  (Custom)',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              color: _kInk,
                                            ),
                                          ),
                                          Text(
                                            '${item.quantity} ${item.unit}${item.details.isNotEmpty ? ' · ${item.details}' : ''}',
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              color: _kMuted,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      onPressed: () => setState(
                                        () => _customItems.removeWhere(
                                          (e) => e.id == item.id,
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        color: _kOrangeDeep,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
                          ],
                        ),
                ),

                const SizedBox(height: 16),

                // Step 2: Contact & Delivery Details
                _SectionPanel(
                  stepLabel: 'Step 2',
                  title: 'Contact & Delivery Details',
                  subtitle: 'Where should we send your quotation and deliver?',
                  child: Column(
                    children: [
                      TextField(
                        controller: _nameCtrl,
                        textCapitalization: TextCapitalization.words,
                        decoration: _inputDecoration(
                          'Full name *',
                          icon: Icons.person_outline_rounded,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        maxLength: 10,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: _inputDecoration(
                          'Mobile number *',
                          hint: '10-digit mobile number',
                          icon: Icons.phone_outlined,
                        ).copyWith(counterText: ''),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: _inputDecoration(
                          'Email (optional)',
                          icon: Icons.mail_outline_rounded,
                        ),
                      ),
                      const SizedBox(height: 10),
                      InkWell(
                        onTap: _pickDeliveryDate,
                        borderRadius: BorderRadius.circular(14),
                        child: InputDecorator(
                          decoration: _inputDecoration(
                            'Preferred delivery date (optional)',
                            icon: Icons.calendar_today_rounded,
                          ),
                          child: Text(
                            _deliveryDate == null
                                ? 'Flexible / Select date'
                                : '${_deliveryDate!.day.toString().padLeft(2, '0')}/${_deliveryDate!.month.toString().padLeft(2, '0')}/${_deliveryDate!.year}',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: _deliveryDate == null ? _kMuted : _kInk,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _addressCtrl,
                        maxLines: 2,
                        decoration: _inputDecoration(
                          'Delivery address *',
                          icon: Icons.location_on_outlined,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _notesCtrl,
                        maxLines: 2,
                        decoration: _inputDecoration(
                          'Additional notes (optional)',
                          hint:
                              'Event details, recurring schedule, GST info...',
                          icon: Icons.sticky_note_2_outlined,
                        ),
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        height: 54,
                        child: FilledButton.icon(
                          onPressed: _submitting ? null : _submit,
                          icon: _submitting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.arrow_forward_rounded),
                          label: Text(
                            _submitting
                                ? 'Submitting request...'
                                : 'Request my bulk quotation',
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: _kOrange,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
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
    );
  }
}

class _StepPill extends StatelessWidget {
  const _StepPill({required this.num, required this.label, required this.done});

  final String num;
  final String label;
  final bool done;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 5, 12, 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 11,
            backgroundColor: done ? const Color(0xFFFDE68A) : Colors.white,
            child: Text(
              num,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w900,
                color: _kOrangeDeep,
              ),
            ),
          ),
          const SizedBox(width: 7),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionPanel extends StatelessWidget {
  const _SectionPanel({
    required this.stepLabel,
    required this.title,
    required this.subtitle,
    required this.child,
    this.trailing,
  });

  final String stepLabel;
  final String title;
  final String subtitle;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _kBorder),
        boxShadow: [
          BoxShadow(
            color: _kOrange.withValues(alpha: 0.06),
            blurRadius: 16,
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _kOrangeLight,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: _kBorder),
                ),
                child: Text(
                  stepLabel,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: _kOrangeDeep,
                  ),
                ),
              ),
              const Spacer(),
              ?trailing,
            ],
          ),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: _kInk,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 12.5,
              color: _kMuted,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFFFF9A2E), _kOrange]),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _SelectedItemCard extends StatelessWidget {
  const _SelectedItemCard({
    required this.name,
    required this.badge,
    required this.quantity,
    required this.unit,
    required this.onQtyChanged,
    required this.onUnitChanged,
    required this.onRemove,
  });

  final String name;
  final String badge;
  final String quantity;
  final String unit;
  final ValueChanged<String> onQtyChanged;
  final ValueChanged<String> onUnitChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final unitOptions = <String>{..._kBulkUnits, unit}.toList();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: _kInk,
                      ),
                    ),
                    Text(
                      badge,
                      style: const TextStyle(fontSize: 11, color: _kMuted),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onRemove,
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: _kOrangeDeep,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  initialValue: quantity,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: onQtyChanged,
                  decoration: InputDecoration(
                    labelText: 'Qty',
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: unit,
                  decoration: InputDecoration(
                    labelText: 'Unit',
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  items: unitOptions
                      .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) onUnitChanged(v);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
