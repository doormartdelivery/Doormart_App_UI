import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geocoding/geocoding.dart';
import 'package:provider/provider.dart';

import '../../features/operations/services/location_service.dart';
import '../../models/address_model.dart';
import '../../providers/app_state.dart';
import '../../widgets/toast_widget.dart';
import 'add_edit_address_screen.dart';
import 'login_screen.dart';
import 'payment_screen.dart';
import 'order_success_screen.dart';

// ── Palette ───────────────────────────────────────────────────────────────────
const _kOrange = Color(0xFFE8541A);
const _kOrangeDeep = Color(0xFFB83A0B);
const _kOrangeLight = Color(0xFFFFF0EB);
const _kBg = Color(0xFFF6F6F6);
const _kInk = Color(0xFF14141B);
const _kInk2 = Color(0xFF2B2B3D);
const _kTextDark = Color(0xFF1A1A1A);
const _kTextMid = Color(0xFF9E9E9E);
const _kBorder = Color(0xFFE8E8E8);
const _kGreen = Color(0xFF16A34A);
const _kViolet = Color(0xFF6C63F0);
const _kVioletDeep = Color(0xFF3E37B5);

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});
  static const routeName = '/checkout';

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  String? _selectedAddressId;
  bool _initialLoadDone = false;
  bool _processingCod = false;
  Future<Map<String, dynamic>>? _summaryFuture;

  final _guestNameCtrl = TextEditingController();
  final _guestPhoneCtrl = TextEditingController();
  final _guestEmailCtrl = TextEditingController();
  final _guestLine1Ctrl = TextEditingController();
  final _guestAreaCtrl = TextEditingController();
  final _guestLandmarkCtrl = TextEditingController();
  final _guestCityCtrl = TextEditingController();
  final _guestStateCtrl = TextEditingController();
  final _guestPincodeCtrl = TextEditingController();
  final _guestInstructionsCtrl = TextEditingController();
  final _guestFormKey = GlobalKey<FormState>();
  bool _guestFormSubmitted = false;
  bool _updatingSummary = false;
  final _scrollCtrl = ScrollController();
  double? _guestLat;
  double? _guestLng;
  bool _locatingGuest = false;
  String? _locationNotice;

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _guestNameCtrl.dispose();
    _guestPhoneCtrl.dispose();
    _guestEmailCtrl.dispose();
    _guestLine1Ctrl.dispose();
    _guestAreaCtrl.dispose();
    _guestLandmarkCtrl.dispose();
    _guestCityCtrl.dispose();
    _guestStateCtrl.dispose();
    _guestPincodeCtrl.dispose();
    _guestInstructionsCtrl.dispose();
    super.dispose();
  }

  void _hydrateGuestForm(AppState state) {
    final details = state.guestDetails;
    if (details == null) return;
    _guestNameCtrl.text = (details['name'] ?? '').toString();
    _guestPhoneCtrl.text = (details['phone'] ?? '').toString();
    _guestEmailCtrl.text = (details['email'] ?? '').toString();
    _guestInstructionsCtrl.text =
        (details['deliveryInstructions'] ?? '').toString();
    final addr = details['address'];
    if (addr is Map<String, dynamic>) {
      _guestLine1Ctrl.text = (addr['line1'] ?? '').toString();
      _guestAreaCtrl.text = (addr['area'] ?? '').toString();
      _guestLandmarkCtrl.text = (addr['landmark'] ?? '').toString();
      _guestCityCtrl.text = (addr['city'] ?? '').toString();
      _guestStateCtrl.text = (addr['state'] ?? '').toString();
      _guestPincodeCtrl.text = (addr['pincode'] ?? '').toString();
      _guestLat = (addr['latitude'] as num?)?.toDouble();
      _guestLng = (addr['longitude'] as num?)?.toDouble();
      final loc = addr['location'];
      if (loc is Map<String, dynamic>) {
        _guestLat ??= (loc['latitude'] as num?)?.toDouble();
        _guestLng ??= (loc['longitude'] as num?)?.toDouble();
      }
    }
  }

  String _digits10(String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    return digits.length > 10 ? digits.substring(digits.length - 10) : digits;
  }

  bool _isGuestDetailsValid() {
    if (_guestNameCtrl.text.trim().length < 2) return false;
    if (_digits10(_guestPhoneCtrl.text).length != 10) return false;
    final email = _guestEmailCtrl.text.trim();
    if (email.isNotEmpty &&
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      return false;
    }
    if (_guestLine1Ctrl.text.trim().isEmpty) return false;
    if (_guestCityCtrl.text.trim().isEmpty) return false;
    if (!RegExp(r'^\d{6}$').hasMatch(_guestPincodeCtrl.text.trim())) {
      return false;
    }
    return true;
  }

  Map<String, dynamic> _buildGuestDetailsPayload() {
    final addressMap = <String, dynamic>{
      'label': 'Home',
      'line1': _guestLine1Ctrl.text.trim(),
      'area': _guestAreaCtrl.text.trim(),
      'landmark': _guestLandmarkCtrl.text.trim(),
      'city': _guestCityCtrl.text.trim(),
      'state': _guestStateCtrl.text.trim(),
      'pincode': _guestPincodeCtrl.text.trim(),
      if (_guestLat != null && _guestLng != null) ...{
        'latitude': _guestLat,
        'longitude': _guestLng,
        'location': {'latitude': _guestLat, 'longitude': _guestLng},
      },
    };
    return {
      'name': _guestNameCtrl.text.trim(),
      'phone': _digits10(_guestPhoneCtrl.text),
      'email': _guestEmailCtrl.text.trim(),
      'deliveryInstructions': _guestInstructionsCtrl.text.trim(),
      'address': addressMap,
    };
  }

  Future<void> _useCurrentLocationForGuest() async {
    if (_locatingGuest) return;
    setState(() {
      _locatingGuest = true;
      _locationNotice = null;
    });
    try {
      final locationService = LocationService();
      ({double latitude, double longitude})? location;
      try {
        location = await locationService.currentLocation();
      } catch (e) {
        location = await locationService.cachedNearbyLocation();
        if (location == null) rethrow;
      }
      final details = await locationService.reverseGeocodeParts(
        latitude: location.latitude,
        longitude: location.longitude,
      );
      if (!mounted) return;
      setState(() {
        _locationNotice = null;
        _guestLat = location!.latitude;
        _guestLng = location.longitude;
        if (details != null) {
          // Leave House / Flat / Street for manual entry and fill Area / Locality cleanly.
          final area = details.area.trim();
          final street = details.line1.trim();
          final areaText = area.isNotEmpty ? area : street;
          if (areaText.isNotEmpty) {
            _guestAreaCtrl.text = areaText;
          }
          if (details.city.trim().isNotEmpty) {
            _guestCityCtrl.text = details.city.trim();
          }
          if (details.state.trim().isNotEmpty) {
            _guestStateCtrl.text = details.state.trim();
          }
          if (details.pincode.trim().isNotEmpty) {
            _guestPincodeCtrl.text = details.pincode.trim();
          }
        }
      });
      showToast(
        context,
        details == null
            ? 'Location captured. Please complete the address fields.'
            : 'Address filled from your current location.',
      );
    } catch (e) {
      if (!mounted) return;
      final error = e.toString().toLowerCase();
      final String message;
      if (error.contains('disabled')) {
        message =
            'Please turn on Location Services (GPS) on your device and try again, or enter your address manually below.';
      } else if (error.contains('permission') || error.contains('denied')) {
        message =
            'Location permission is off. Please allow location access in your browser or device settings, or enter your address manually below.';
      } else if (error.contains('position update is unavailable') ||
          error.contains('location unknown') ||
          error.contains('kclerrorlocationunknown') ||
          error.contains('timeout')) {
        message =
            'Please turn on Location Services (and Wi-Fi/GPS) for your device or browser and try again, or enter your address manually below.';
      } else {
        message =
            'Please turn on Location Services to auto-fill your address, or enter your address manually below.';
      }
      setState(() => _locationNotice = message);
      showToast(context, message);
    } finally {
      if (mounted) setState(() => _locatingGuest = false);
    }
  }

  Future<AddressModel?> _saveAndRefreshGuestSummary(
    AppState state, {
    bool silent = false,
  }) async {
    if (mounted) {
      setState(() => _guestFormSubmitted = true);
    }
    final formValid =
        _guestFormKey.currentState?.validate() ?? _isGuestDetailsValid();
    if (!formValid || !_isGuestDetailsValid()) {
      showToast(context, 'Please check the highlighted delivery details.');
      return null;
    }
    if (!silent && mounted) {
      setState(() => _updatingSummary = true);
    }
    try {
      if (_guestLat == null || _guestLng == null) {
        try {
          final query = [
            _guestLine1Ctrl.text.trim(),
            _guestAreaCtrl.text.trim(),
            _guestCityCtrl.text.trim(),
            _guestStateCtrl.text.trim(),
            _guestPincodeCtrl.text.trim(),
          ].where((e) => e.isNotEmpty).join(', ');
          final locations = await Geocoding().locationFromAddress(query);
          if (locations.isNotEmpty) {
            _guestLat = locations.first.latitude;
            _guestLng = locations.first.longitude;
          }
        } catch (_) {}
      }
      final payload = _buildGuestDetailsPayload();
      await state.saveGuestDetails(payload);
      final addr = state.guestAddressModel();
      state.selectedAddress = addr;
      if (silent && state.checkoutSummary != null) {
        return addr;
      }
      state.checkoutSummary = null;
      final future = state.loadCheckoutSummary(
        address: addr,
        guestDetailsOverride: payload,
      );
      if (mounted) {
        setState(() {
          _summaryFuture = future;
        });
      }
      try {
        await future;
      } catch (e) {
        if (!silent && mounted) {
          showToast(context, 'Could not fetch server summary: $e');
        }
        return addr;
      }
      if (silent || !mounted) return addr;
      showToast(context, 'Delivery summary updated');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollCtrl.hasClients) return;
        unawaited(
          _scrollCtrl.animateTo(
            (_scrollCtrl.position.maxScrollExtent * 0.55).clamp(
              0.0,
              _scrollCtrl.position.maxScrollExtent,
            ),
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutCubic,
          ),
        );
      });
      return addr;
    } finally {
      if (!silent && mounted) {
        setState(() => _updatingSummary = false);
      }
    }
  }

  Future<void> _resetGuestDetails(AppState state) async {
    _guestNameCtrl.clear();
    _guestPhoneCtrl.clear();
    _guestEmailCtrl.clear();
    _guestLine1Ctrl.clear();
    _guestAreaCtrl.clear();
    _guestLandmarkCtrl.clear();
    _guestCityCtrl.clear();
    _guestStateCtrl.clear();
    _guestPincodeCtrl.clear();
    _guestInstructionsCtrl.clear();
    _guestLat = null;
    _guestLng = null;
    _locationNotice = null;
    _summaryFuture = null;
    _guestFormSubmitted = false;
    _guestFormKey.currentState?.reset();
    await state.clearGuestDetails();
    if (!mounted) return;
    setState(() {});
    showToast(context, 'Delivery details and location reset');
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialLoadDone) return;
    _initialLoadDone = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final state = context.read<AppState>();
      // Refresh cart products so vendor pickup coordinates are available for
      // distance-based delivery pricing.
      await state.loadCart();
      if (!mounted) return;
      await state.loadCheckoutSettings();
      if (!mounted) return;
      if (state.isGuest) {
        _hydrateGuestForm(state);
        final guestAddr = state.guestAddressModel();
        state.selectedAddress = guestAddr;
        state.checkoutSummary = null;
        if (_isGuestDetailsValid() && guestAddr != null) {
          _summaryFuture = state.loadCheckoutSummary(
            address: guestAddr,
            guestDetailsOverride: _buildGuestDetailsPayload(),
          );
          try {
            final summary = await _summaryFuture;
            if (mounted) state.checkoutSummary = summary;
          } catch (_) {}
        }
        if (mounted) setState(() {});
        return;
      }
      await state.loadAddresses();
      if (!mounted) return;
      _selectedAddressId = state.selectedAddress?.id;
      // Never render a summary calculated for a previous address or cart.
      state.checkoutSummary = null;
      _summaryFuture = state.loadCheckoutSummary(
        address: state.selectedAddress,
      );
      final summary = await _summaryFuture;
      if (!mounted) return;
      state.checkoutSummary = summary;
      if (mounted) setState(() {});
    });
  }

  AddressModel? _resolveAddress(AppState state) {
    if (state.savedAddresses.isEmpty) return null;
    final id = _selectedAddressId ?? state.selectedAddress?.id;
    return state.savedAddresses.firstWhere(
      (a) => a.id == id,
      orElse: () => state.savedAddresses.first,
    );
  }

  void _selectAddress(AppState state, AddressModel address) {
    HapticFeedback.selectionClick();
    state.selectedAddress = address;
    state.checkoutSummary = null;
    final summaryFuture = state.loadCheckoutSummary(address: address);
    setState(() {
      _selectedAddressId = address.id;
      _summaryFuture = summaryFuture;
    });
  }

  // ── COD order ─────────────────────────────────────────────────────────────
  Future<void> _placeCodOrder(
    AppState state,
    AddressModel? selectedAddress,
  ) async {
    setState(() => _processingCod = true);
    try {
      if (state.isGuest) {
        final guestAddress = await _saveAndRefreshGuestSummary(
          state,
          silent: true,
        );
        if (guestAddress == null) return;
        await state.checkoutGuestCod(
          guestDetailsData: _buildGuestDetailsPayload(),
          address: guestAddress,
          instructions: _guestInstructionsCtrl.text.trim(),
        );
      } else {
        if (selectedAddress == null) {
          throw StateError('Please select a delivery address');
        }
        await state.checkout(address: selectedAddress, paymentMethod: 'cod');
      }
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      showToast(context, '✅ COD order placed!');
      OrderSuccessScreen.navigateWithAnimation(context);
    } catch (e) {
      if (!mounted) return;
      showToast(context, e.toString());
    } finally {
      if (mounted) setState(() => _processingCod = false);
    }
  }

  // ── Cashfree — set address then navigate ───────────────────────────────────
  Future<void> _goToCashfree(
    AppState state,
    AddressModel? selectedAddress,
  ) async {
    if (state.isGuest) {
      final guestAddress = await _saveAndRefreshGuestSummary(
        state,
        silent: true,
      );
      if (guestAddress == null) return;
      state.selectedAddress = guestAddress;
    } else {
      state.selectedAddress = selectedAddress;
    }
    if (!mounted) return;
    await Navigator.pushNamed(context, PaymentScreen.routeName);
  }

  Future<void> _openAddAddress({bool reselect = false}) async {
    final appState = context.read<AppState>();
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const AddEditAddressScreen()),
    );
    if (result == true && mounted) {
      await appState.loadAddresses();
      if (!mounted) return;
      if (reselect) {
        final address = appState.selectedAddress;
        if (address != null) _selectAddress(appState, address);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: Stack(
        children: [
          const _AmbientBackground(),
          SafeArea(
            child: Consumer<AppState>(
              builder: (context, state, _) {
                final isGuest = state.isGuest;
                final addresses = state.savedAddresses;
                final selectedAddress = isGuest
                    ? (state.selectedAddress ?? state.guestAddressModel())
                    : _resolveAddress(state);
                final canOrder = isGuest
                    ? (state.cart.isNotEmpty && _isGuestDetailsValid())
                    : (addresses.isNotEmpty &&
                        state.cart.isNotEmpty &&
                        selectedAddress != null);
                final vendorEntries = <String, String>{};
                for (final line in state.cart) {
                  final vendorId = line.product.vendorId.trim().isEmpty
                      ? 'main'
                      : line.product.vendorId.trim();
                  final storeName = line.product.supplierName.trim().isNotEmpty
                      ? line.product.supplierName.trim()
                      : (vendorId == 'main' ? 'Main Store' : vendorId);
                  final city = line.product.supplierCity.trim();
                  vendorEntries.putIfAbsent(
                    vendorId,
                    () => city.isNotEmpty ? '$storeName, $city' : storeName,
                  );
                }
                final vendorLabels = vendorEntries.values.toList(
                  growable: false,
                );
                final hasMultiVendorCart = vendorEntries.length > 1;

                return Column(
                  children: [
                    _TopBar(onBack: () => Navigator.pop(context)),
                    Expanded(
                      child: SingleChildScrollView(
                        controller: _scrollCtrl,
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(20, 18, 20, 40),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // ── Hero ──────────────────────────────────────
                            const _Entrance(index: 0, child: _HeroHeader()),
                            const SizedBox(height: 28),

                            // ── Addresses / Guest Details ─────────────────
                            _Entrance(
                              index: 1,
                              child: isGuest
                                  ? _GuestCheckoutDetailsSection(
                                      formKey: _guestFormKey,
                                      autovalidateMode: _guestFormSubmitted
                                          ? AutovalidateMode.onUserInteraction
                                          : AutovalidateMode.disabled,
                                      updatingSummary: _updatingSummary,
                                      nameCtrl: _guestNameCtrl,
                                      phoneCtrl: _guestPhoneCtrl,
                                      emailCtrl: _guestEmailCtrl,
                                      line1Ctrl: _guestLine1Ctrl,
                                      areaCtrl: _guestAreaCtrl,
                                      landmarkCtrl: _guestLandmarkCtrl,
                                      cityCtrl: _guestCityCtrl,
                                      stateCtrl: _guestStateCtrl,
                                      pincodeCtrl: _guestPincodeCtrl,
                                      instructionsCtrl: _guestInstructionsCtrl,
                                      locating: _locatingGuest,
                                      hasLocation:
                                          _guestLat != null && _guestLng != null,
                                      latitude: _guestLat,
                                      longitude: _guestLng,
                                      locationNotice: _locationNotice,
                                      onSignIn: () => Navigator.pushNamed(
                                        context,
                                        LoginScreen.routeName,
                                      ),
                                      onUseLocation:
                                          _useCurrentLocationForGuest,
                                      onConfirmDetails: () =>
                                          _saveAndRefreshGuestSummary(state),
                                      onResetDetails: () =>
                                          _resetGuestDetails(state),
                                      onChanged: () => setState(() {}),
                                    )
                                  : Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const _SectionLabel(
                                          icon: Icons.place_rounded,
                                          text: 'Delivery address',
                                        ),
                                        const SizedBox(height: 14),
                                        const _LocationTipCard(),
                                        const SizedBox(height: 14),
                                        Align(
                                          alignment: Alignment.centerLeft,
                                          child: _GlassOutlineButton(
                                            icon: Icons.add_rounded,
                                            label: 'Add New Address',
                                            onTap: () => _openAddAddress(
                                              reselect: true,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 14),
                                        if (addresses.isEmpty)
                                          _InfoCard(
                                            icon: Icons.location_off_rounded,
                                            title: 'No saved addresses',
                                            subtitle:
                                                'Add an address now to continue checkout.',
                                            actionLabel: 'Add address',
                                            onAction: () => _openAddAddress(),
                                          )
                                        else
                                          SizedBox(
                                            height: 246,
                                            child: ListView.separated(
                                              clipBehavior: Clip.none,
                                              physics:
                                                  const BouncingScrollPhysics(),
                                              scrollDirection: Axis.horizontal,
                                              padding: const EdgeInsets.only(
                                                top: 16,
                                                bottom: 14,
                                                right: 12,
                                              ),
                                              itemCount: addresses.length,
                                              separatorBuilder: (_, _) =>
                                                  const SizedBox(width: 14),
                                              itemBuilder: (_, i) {
                                                final addr = addresses[i];
                                                final sel =
                                                    _selectedAddressId ==
                                                        addr.id ||
                                                    (_selectedAddressId ==
                                                            null &&
                                                        state
                                                                .selectedAddress
                                                                ?.id ==
                                                            addr.id);
                                                return _AddressCard(
                                                  data: addr,
                                                  selected: sel,
                                                  onTap: () => _selectAddress(
                                                    state,
                                                    addr,
                                                  ),
                                                );
                                              },
                                            ),
                                          ),
                                      ],
                                    ),
                            ),

                            const SizedBox(height: 22),

                            // ── Order summary card ─────────────────────────
                            _Entrance(
                              index: 2,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (isGuest &&
                                      state.guestDetails != null &&
                                      selectedAddress != null) ...[
                                    _GuestDeliverySummaryCard(
                                      guestDetails: state.guestDetails!,
                                      address: selectedAddress,
                                    ),
                                    const SizedBox(height: 14),
                                  ],
                                  FutureBuilder<Map<String, dynamic>>(
                                    future: isGuest
                                        ? _summaryFuture
                                        : (_summaryFuture ??
                                            state.loadCheckoutSummary(
                                              address: selectedAddress,
                                            )),
                                    builder: (context, snapshot) {
                                      // Do not fall back to AppState's last
                                      // response: it may belong to the previous
                                      // address while the newly selected
                                      // address is still loading.
                                      final summary = snapshot.data;
                                      final subtotal =
                                          (summary?['subtotal'] as num?)
                                              ?.toDouble() ??
                                          state.subtotal;
                                      final localDistanceFee = state
                                          .distanceBasedDeliveryFee(
                                            selectedAddress,
                                          );
                                      final localDeliveryBreakdown = state
                                          .deliveryChargeBreakdown(
                                            selectedAddress,
                                          );
                                      final serverVendorFees =
                                          summary?['deliveryFeesByVendor']
                                              as Map<String, dynamic>?;
                                      final serverVendorDistances =
                                          summary?['deliveryDistancesByVendor']
                                              as Map<String, dynamic>?;
                                      final serverRatePerKm =
                                          (summary?['deliveryRatePerKm']
                                                  as num?)
                                              ?.toDouble();
                                      final effectiveDeliveryBreakdown =
                                          serverVendorFees == null
                                          ? localDeliveryBreakdown
                                          : serverVendorFees.entries.map((
                                              serverEntry,
                                            ) {
                                              final localEntry =
                                                  localDeliveryBreakdown
                                                      .where(
                                                        (entry) =>
                                                            entry.vendorId ==
                                                            serverEntry.key,
                                                      )
                                                      .firstOrNull;
                                              final feeValue =
                                                  serverEntry.value is Map
                                                  ? (serverEntry.value['fee']
                                                            as num?)
                                                        ?.toDouble()
                                                  : (serverEntry.value as num?)
                                                        ?.toDouble();
                                              final distanceValue =
                                                  (serverVendorDistances?[serverEntry
                                                              .key]
                                                          as num?)
                                                      ?.toDouble() ??
                                                  localEntry?.distanceKm;
                                              return DeliveryChargeBreakdown(
                                                vendorId: serverEntry.key,
                                                storeName:
                                                    localEntry?.storeName ??
                                                    _storeNameForVendor(
                                                      state.cart,
                                                      serverEntry.key,
                                                    ),
                                                distanceKm: distanceValue ?? 0,
                                                fee:
                                                    feeValue ??
                                                    localEntry?.fee ??
                                                    0,
                                              );
                                            }).toList();
                                      final deliveryDistance = state
                                          .cartDistanceKm(selectedAddress);
                                      final serverDeliveryFee =
                                          summary != null &&
                                              summary.containsKey('deliveryFee')
                                          ? (summary['deliveryFee'] as num?)
                                                ?.toDouble()
                                          : null;
                                      final calculatedDeliveryFee =
                                          serverDeliveryFee ??
                                          localDistanceFee ??
                                          (summary?['calculatedDeliveryFee']
                                                  as num?)
                                              ?.toDouble() ??
                                          (summary?['deliveryFee'] as num?)
                                              ?.toDouble() ??
                                          state.calculatedDeliveryFee;
                                      final gstAmount =
                                          (summary?['gstAmount'] as num?)
                                              ?.toDouble() ??
                                          state.gstAmount;
                                      final freeDeliveryUnlocked =
                                          (summary?['isFreeDelivery']
                                                  as bool?) ==
                                              true ||
                                          state.isFreeDelivery ||
                                          calculatedDeliveryFee <= 0 ||
                                          (state.freeDeliveryEnabled &&
                                              (state.freeDeliveryThreshold <=
                                                      0 ||
                                                  subtotal >=
                                                      state
                                                          .freeDeliveryThreshold));

                                      final effectiveDeliveryFee =
                                          freeDeliveryUnlocked
                                          ? 0.0
                                          : calculatedDeliveryFee;
                                      final total =
                                          subtotal +
                                          effectiveDeliveryFee +
                                          gstAmount;
                                      return _SummaryCard(
                                        items: state.cart,
                                        subtotal: subtotal,
                                        deliveryFee: effectiveDeliveryFee,
                                        gstAmount: gstAmount,
                                        total: total,
                                        distanceKm: deliveryDistance,
                                        chargePerKm:
                                            serverRatePerKm != null &&
                                                serverRatePerKm > 0
                                            ? serverRatePerKm
                                            : state.deliveryBaseCharge,
                                        deliveryBreakdown:
                                            effectiveDeliveryBreakdown,
                                        freeDeliveryUnlocked:
                                            freeDeliveryUnlocked,
                                        loading:
                                            snapshot.connectionState ==
                                                ConnectionState.waiting &&
                                            summary == null,
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),

                            if (hasMultiVendorCart) ...[
                              const SizedBox(height: 20),
                              _Entrance(
                                index: 3,
                                child: _MultiVendorCard(labels: vendorLabels),
                              ),
                            ],

                            const SizedBox(height: 26),

                            // ── Payment methods ───────────────────────────
                            _Entrance(
                              index: 4,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const _SectionLabel(
                                    icon: Icons.credit_card_rounded,
                                    text: 'Payment method',
                                  ),
                                  const SizedBox(height: 16),
                                  _Press3DButton(
                                    label: 'Place Cash On Delivery Order',
                                    icon: Icons.money_rounded,
                                    colors: const [
                                      Color(0xFFFF8A4C),
                                      Color(0xFFE8401A),
                                    ],
                                    edge: _kOrangeDeep,
                                    loading: _processingCod,
                                    loadingLabel: 'Placing order...',
                                    enabled: canOrder,
                                    onTap: () =>
                                        _placeCodOrder(state, selectedAddress),
                                  ),
                                  const SizedBox(height: 14),
                                  _Press3DButton(
                                    label: 'Pay Online',
                                    icon: Icons.lock_rounded,
                                    colors: const [
                                      Color(0xFF8D86FF),
                                      Color(0xFF5851DB),
                                    ],
                                    edge: _kVioletDeep,
                                    loadingLabel: 'Opening payment...',
                                    enabled: canOrder,
                                    onTap: () =>
                                        _goToCashfree(state, selectedAddress),
                                  ),
                                  const SizedBox(height: 18),
                                  if (selectedAddress != null)
                                    _DeliveryAddressChip(
                                      address: selectedAddress.fullAddress,
                                    )
                                  else
                                    const _InfoCard(
                                      icon: Icons.info_outline_rounded,
                                      title: 'Select an address',
                                      subtitle:
                                          'Tap a saved address above to continue.',
                                    ),
                                ],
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
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  3D helpers
// ═════════════════════════════════════════════════════════════════════════════

/// Soft glowing orbs + gradient behind the whole page.
class _AmbientBackground extends StatelessWidget {
  const _AmbientBackground();

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFFFF1E9), Color(0xFFF6F6FA), Color(0xFFF1F0FF)],
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                top: -70,
                right: -60,
                child: _Orb(size: 220, color: _kOrange.withValues(alpha: 0.22)),
              ),
              Positioned(
                top: 320,
                left: -90,
                child: _Orb(size: 240, color: _kViolet.withValues(alpha: 0.14)),
              ),
              Positioned(
                bottom: -80,
                right: -40,
                child: _Orb(size: 230, color: _kOrange.withValues(alpha: 0.14)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Orb extends StatelessWidget {
  const _Orb({required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
      ),
    );
  }
}

/// A glossy 3D sphere.
class _Sphere extends StatelessWidget {
  const _Sphere({required this.size, required this.colors});
  final double size;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.45, -0.5),
          radius: 0.95,
          colors: colors,
        ),
        boxShadow: [
          BoxShadow(
            color: colors.last.withValues(alpha: 0.45),
            blurRadius: size * 0.45,
            offset: Offset(0, size * 0.22),
          ),
        ],
      ),
    );
  }
}

/// Staggered entrance: slides up while tilting forward in 3D.
class _Entrance extends StatelessWidget {
  const _Entrance({required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 520 + index * 110),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, v, child) {
        return Opacity(
          opacity: v.clamp(0.0, 1.0).toDouble(),
          child: Transform.translate(
            offset: Offset(0, (1 - v) * 30),
            child: Transform(
              alignment: Alignment.topCenter,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.001)
                ..rotateX((1 - v) * 0.28),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// Chunky 3D push-button: coloured edge underneath, face sinks when pressed.
class _Press3DButton extends StatefulWidget {
  const _Press3DButton({
    required this.label,
    required this.icon,
    required this.colors,
    required this.edge,
    required this.enabled,
    required this.onTap,
    required this.loadingLabel,
    this.loading = false,
  });

  final String label;
  final String loadingLabel;
  final IconData icon;
  final List<Color> colors;
  final Color edge;
  final bool enabled;
  final bool loading;
  final Future<void> Function() onTap;

  @override
  State<_Press3DButton> createState() => _Press3DButtonState();
}

class _Press3DButtonState extends State<_Press3DButton> {
  bool _down = false;
  bool _busy = false;

  Future<void> _handle() async {
    setState(() => _busy = true);
    try {
      await widget.onTap();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const face = 62.0;
    const depth = 8.0;
    final showLoading = widget.loading || _busy;
    final active = widget.enabled && !showLoading;
    final fg = active || showLoading ? Colors.white : Colors.grey.shade500;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: active ? (_) => setState(() => _down = true) : null,
      onTapUp: active
          ? (_) {
              setState(() => _down = false);
              HapticFeedback.lightImpact();
              _handle();
            }
          : null,
      onTapCancel: () => setState(() => _down = false),
      child: SizedBox(
        height: face + depth,
        width: double.infinity,
        child: Stack(
          children: [
            // Bottom edge (the "thickness" of the button)
            Positioned(
              left: 0,
              right: 0,
              top: depth,
              height: face,
              child: Container(
                decoration: BoxDecoration(
                  color: widget.enabled ? widget.edge : const Color(0xFFBDBDBD),
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: widget.enabled
                      ? [
                          BoxShadow(
                            color: widget.colors.last.withValues(
                              alpha: _down ? 0.18 : 0.42,
                            ),
                            blurRadius: _down ? 8 : 20,
                            offset: Offset(0, _down ? 4 : 12),
                          ),
                        ]
                      : const [],
                ),
              ),
            ),
            // Face
            AnimatedPositioned(
              duration: const Duration(milliseconds: 90),
              curve: Curves.easeOut,
              left: 0,
              right: 0,
              top: _down ? depth - 1 : 0,
              height: face,
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  gradient: widget.enabled
                      ? LinearGradient(
                          colors: widget.colors,
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        )
                      : null,
                  color: widget.enabled ? null : const Color(0xFFE0E0E0),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.35),
                    width: 1.2,
                  ),
                ),
                child: Stack(
                  children: [
                    // glossy highlight
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: face / 2,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.white.withValues(
                                alpha: widget.enabled ? 0.3 : 0.5,
                              ),
                              Colors.white.withValues(alpha: 0),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Center(
                      child: showLoading
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  widget.loadingLabel,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            )
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(widget.icon, size: 19, color: fg),
                                const SizedBox(width: 9),
                                Text(
                                  widget.label,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: fg,
                                    shadows: active
                                        ? [
                                            Shadow(
                                              color: Colors.black.withValues(
                                                alpha: 0.22,
                                              ),
                                              offset: const Offset(0, 1.5),
                                              blurRadius: 3,
                                            ),
                                          ]
                                        : null,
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
    );
  }
}

// ─── Top Bar ──────────────────────────────────────────────────────────────────

class _TopBar extends StatefulWidget {
  const _TopBar({required this.onBack});
  final VoidCallback onBack;

  @override
  State<_TopBar> createState() => _TopBarState();
}

class _TopBarState extends State<_TopBar> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Row(
        children: [
          GestureDetector(
            onTapDown: (_) => setState(() => _down = true),
            onTapUp: (_) {
              setState(() => _down = false);
              widget.onBack();
            },
            onTapCancel: () => setState(() => _down = false),
            child: SizedBox(
              width: 44,
              height: 50,
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 6,
                    height: 44,
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFD9D9E2),
                        borderRadius: BorderRadius.circular(15),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.10),
                            blurRadius: 10,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                    ),
                  ),
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 80),
                    left: 0,
                    right: 0,
                    top: _down ? 5 : 0,
                    height: 44,
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.white, Color(0xFFF3F3F8)],
                        ),
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(color: Colors.white),
                      ),
                      child: const Icon(
                        Icons.chevron_left_rounded,
                        size: 28,
                        color: _kTextDark,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 14),
          const Text(
            'Checkout',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: _kTextDark,
              letterSpacing: -0.4,
            ),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.8),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: _kBorder),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.verified_user_rounded, size: 14, color: _kGreen),
                SizedBox(width: 5),
                Text(
                  'Secure',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: _kTextDark,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Hero header ──────────────────────────────────────────────────────────────

class _HeroHeader extends StatelessWidget {
  const _HeroHeader();

  @override
  Widget build(BuildContext context) {
    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 0.0008)
        ..rotateX(0.04),
      child: Container(
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(32),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFF8A4C), Color(0xFFE8541A), Color(0xFFB83A0B)],
          ),
          border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
          boxShadow: [
            BoxShadow(
              color: _kOrange.withValues(alpha: 0.45),
              blurRadius: 34,
              offset: const Offset(0, 20),
            ),
            BoxShadow(
              color: _kOrangeDeep.withValues(alpha: 0.35),
              blurRadius: 0,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Stack(
          children: [
            const Positioned(
              right: -6,
              top: -4,
              child: _Sphere(
                size: 92,
                colors: [
                  Color(0xFFFFE0D0),
                  Color(0xFFFFA27A),
                  Color(0xFFE8541A),
                ],
              ),
            ),
            const Positioned(
              right: 70,
              bottom: -10,
              child: _Sphere(
                size: 44,
                colors: [
                  Color(0xFFFFFFFF),
                  Color(0xFFFFC9AE),
                  Color(0xFFFF8A4C),
                ],
              ),
            ),
            const Positioned(
              right: 26,
              bottom: 22,
              child: _Sphere(
                size: 22,
                colors: [
                  Color(0xFFFFFFFF),
                  Color(0xFFFFD6C2),
                  Color(0xFFFFA27A),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.35),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.bolt_rounded, size: 14, color: Colors.white),
                      SizedBox(width: 4),
                      Text(
                        'Almost there',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Confirm delivery\nand payment',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    height: 1.1,
                    letterSpacing: -0.5,
                    shadows: [
                      Shadow(
                        color: Color(0x40000000),
                        offset: Offset(0, 3),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Choose a delivery address and your preferred payment method.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: Colors.white.withValues(alpha: 0.88),
                    fontWeight: FontWeight.w600,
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

// ─── Section label ────────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFF8A4C), Color(0xFFE8401A)],
            ),
            boxShadow: [
              BoxShadow(
                color: _kOrange.withValues(alpha: 0.4),
                blurRadius: 10,
                offset: const Offset(0, 5),
              ),
              const BoxShadow(color: _kOrangeDeep, offset: Offset(0, 3)),
            ],
          ),
          child: Icon(icon, size: 18, color: Colors.white),
        ),
        const SizedBox(width: 12),
        Text(
          text,
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w900,
            color: _kTextDark,
            letterSpacing: -0.2,
          ),
        ),
      ],
    );
  }
}

// ─── Location tip ─────────────────────────────────────────────────────────────

class _LocationTipCard extends StatelessWidget {
  const _LocationTipCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFF9F2), Color(0xFFFFEEDC)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFFED7AA)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFEA580C).withValues(alpha: 0.12),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFFFEDD5), Color(0xFFFED7AA)],
              ),
              borderRadius: BorderRadius.circular(13),
              boxShadow: const [
                BoxShadow(color: Color(0xFFFDBA74), offset: Offset(0, 3)),
              ],
            ),
            child: const Icon(
              Icons.my_location_rounded,
              color: Color(0xFFEA580C),
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Set your current location',
                  style: TextStyle(
                    color: Color(0xFF9A3412),
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Use your current location or place the pin accurately to calculate the correct delivery charge.',
                  style: TextStyle(
                    color: Color(0xFF9A3412),
                    fontSize: 11.5,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GlassOutlineButton extends StatefulWidget {
  const _GlassOutlineButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  State<_GlassOutlineButton> createState() => _GlassOutlineButtonState();
}

class _GlassOutlineButtonState extends State<_GlassOutlineButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) {
        setState(() => _down = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _down = false),
      child: AnimatedScale(
        scale: _down ? 0.96 : 1,
        duration: const Duration(milliseconds: 100),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _kOrange, width: 1.5),
            boxShadow: [
              BoxShadow(
                color: _kOrange.withValues(alpha: 0.18),
                blurRadius: 14,
                offset: const Offset(0, 7),
              ),
              BoxShadow(
                color: _kOrange.withValues(alpha: 0.25),
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon, color: _kOrange, size: 20),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: const TextStyle(
                  color: _kOrange,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Address Card (3D tilt when selected) ────────────────────────────────────

class _AddressCard extends StatelessWidget {
  const _AddressCard({
    required this.data,
    required this.selected,
    required this.onTap,
  });

  final AddressModel data;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: selected ? 1.0 : 0.0),
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutBack,
        builder: (context, v, _) {
          return Transform.translate(
            offset: Offset(0, -10 * v),
            child: Transform.scale(
              scale: 1 + 0.035 * v,
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.0013)
                  ..rotateY(-0.13 * v)
                  ..rotateX(0.05 * v),
                child: _buildCard(v),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCard(double v) {
    final t = v.clamp(0.0, 1.0).toDouble();
    return Container(
      width: 235,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: selected
              ? const [Color(0xFFFFFFFF), Color(0xFFFFEDE4)]
              : const [Color(0xFFFFFFFF), Color(0xFFF7F7FA)],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: Color.lerp(_kBorder, _kOrange, t)!,
          width: 1 + t,
        ),
        boxShadow: [
          BoxShadow(
            color: Color.lerp(
              Colors.black.withValues(alpha: 0.06),
              _kOrange.withValues(alpha: 0.32),
              t,
            )!,
            blurRadius: 14 + 16 * t,
            offset: Offset(-6 * t, 10 + 8 * t),
          ),
          BoxShadow(
            color: Color.lerp(
              const Color(0xFFE9E9EF),
              const Color(0xFFFFC7AE),
              t,
            )!,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: selected
                      ? const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFFFF8A4C), Color(0xFFE8401A)],
                        )
                      : null,
                  color: selected ? null : _kOrangeLight,
                  shape: BoxShape.circle,
                  boxShadow: selected
                      ? [
                          BoxShadow(
                            color: _kOrange.withValues(alpha: 0.45),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ]
                      : const [],
                ),
                child: Icon(
                  Icons.location_on_rounded,
                  size: 16,
                  color: selected ? Colors.white : _kOrange,
                ),
              ),
              const Spacer(),
              AnimatedScale(
                scale: selected ? 1 : 0.4,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutBack,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 200),
                  opacity: selected ? 1 : 0,
                  child: const Icon(
                    Icons.check_circle_rounded,
                    color: _kOrange,
                    size: 22,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            data.label,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w900,
              color: _kTextDark,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            data.line1,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              color: Color(0xFF666666),
              height: 1.3,
            ),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: selected
                  ? _kOrange.withValues(alpha: 0.1)
                  : const Color(0xFFF0F0F4),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              data.shortAddress,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? _kOrangeDeep : _kTextMid,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Summary Card ─────────────────────────────────────────────────────────────

String _storeNameForVendor(List<CartLine> cart, String vendorId) {
  for (final line in cart) {
    final lineVendorId = line.product.vendorId.trim().isEmpty
        ? 'main'
        : line.product.vendorId.trim();
    if (lineVendorId == vendorId &&
        line.product.supplierName.trim().isNotEmpty) {
      return line.product.supplierName.trim();
    }
  }
  return vendorId == 'main' ? 'Main Store' : vendorId;
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.items,
    required this.subtotal,
    required this.deliveryFee,
    required this.gstAmount,
    required this.total,
    this.distanceKm,
    this.chargePerKm,
    this.deliveryBreakdown = const [],
    this.freeDeliveryUnlocked,
    this.loading = false,
  });

  final List<CartLine> items;
  final double subtotal;
  final double deliveryFee;
  final double gstAmount;
  final double total;
  final double? distanceKm;
  final double? chargePerKm;
  final List<DeliveryChargeBreakdown> deliveryBreakdown;
  final bool? freeDeliveryUnlocked;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final isFree =
        freeDeliveryUnlocked ??
        (deliveryFee <= 0 ||
            appState.isFreeDelivery ||
            (appState.freeDeliveryEnabled &&
                (appState.freeDeliveryThreshold <= 0 ||
                    subtotal >= appState.freeDeliveryThreshold)));
    final effectiveDeliveryFee = isFree ? 0.0 : deliveryFee;
    final effectiveTotal = subtotal + effectiveDeliveryFee + gstAmount;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // stacked "paper" layers behind the card for depth
          Positioned(
            left: 26,
            right: 26,
            top: 24,
            bottom: -14,
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFFEDEDF3),
                borderRadius: BorderRadius.circular(26),
              ),
            ),
          ),
          Positioned(
            left: 13,
            right: 13,
            top: 12,
            bottom: -7,
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF7F7FB),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: const Color(0xFFE6E6EE)),
              ),
            ),
          ),
          Transform(
            alignment: Alignment.topCenter,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0006)
              ..rotateX(0.012),
            child: Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Colors.white, Color(0xFFFFFAF7)],
                ),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: Colors.white),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 30,
                    offset: const Offset(0, 16),
                  ),
                  BoxShadow(
                    color: _kOrange.withValues(alpha: 0.08),
                    blurRadius: 40,
                    offset: const Offset(0, 24),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (loading) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: const LinearProgressIndicator(
                        minHeight: 3,
                        color: _kOrange,
                        backgroundColor: _kOrangeLight,
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFFFF8A4C), Color(0xFFE8401A)],
                          ),
                          borderRadius: BorderRadius.circular(15),
                          boxShadow: [
                            BoxShadow(
                              color: _kOrange.withValues(alpha: 0.4),
                              blurRadius: 12,
                              offset: const Offset(0, 6),
                            ),
                            const BoxShadow(
                              color: _kOrangeDeep,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.receipt_long_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Order summary',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                color: _kTextDark,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Review your charges before payment',
                              style: TextStyle(fontSize: 12, color: _kTextMid),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  const Text(
                    'ITEMS IN YOUR CART',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                      color: _kTextMid,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (items.isEmpty)
                    const Text(
                      'No items in cart',
                      style: TextStyle(
                        fontSize: 13,
                        color: Color(0xFF666666),
                        fontWeight: FontWeight.w500,
                      ),
                    )
                  else
                    ...items.map(
                      (line) => Container(
                        margin: const EdgeInsets.only(bottom: 9),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: _kBorder),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 8,
                              offset: const Offset(0, 4),
                            ),
                            const BoxShadow(
                              color: Color(0xFFF0F0F4),
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: _kOrangeLight,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'x${line.quantity}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w900,
                                  color: _kOrange,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                line.product.name,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: _kTextDark,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Rs ${line.total.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: _kTextDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Divider(height: 1),
                  ),
                  const Text(
                    'CHARGES',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                      color: _kTextMid,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _SummaryRow(
                    label: 'Subtotal',
                    value: subtotal,
                    bold: true,
                    valueColor: _kOrange,
                  ),
                  const SizedBox(height: 10),
                  if (deliveryBreakdown.isNotEmpty) ...[
                    const Text(
                      'Delivery fee by store',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: _kTextDark,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...deliveryBreakdown.map(
                      (entry) => Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: _StoreDeliveryFeeRow(
                          storeName: entry.storeName,
                          distanceKm: entry.distanceKm,
                          chargePerKm: chargePerKm,
                          value: isFree ? 0 : entry.fee,
                          valueText: isFree ? 'Rs 0.00' : null,
                          valueColor: isFree ? _kGreen : null,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: _SummaryRow(
                        label: 'Total delivery fee',
                        value: effectiveDeliveryFee,
                        valueText: isFree ? 'Rs 0.00' : null,
                        valueColor: isFree ? _kGreen : null,
                        bold: true,
                      ),
                    ),
                  ] else
                    _SummaryRow(
                      label: 'Delivery fee',
                      value: effectiveDeliveryFee,
                      valueText: effectiveDeliveryFee <= 0 ? 'Rs 0.00' : null,
                      valueColor: effectiveDeliveryFee <= 0 ? _kGreen : null,
                    ),
                  const SizedBox(height: 10),
                  _SummaryRow(
                    label: gstAmount > 0 ? 'GST' : 'GST (Included)',
                    value: gstAmount,
                  ),
                  if (appState.freeDeliveryEnabled)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: isFree
                              ? const Color(0xFFF0FDF4)
                              : const Color(0xFFFFF7ED),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isFree
                                ? const Color(0xFFBBF7D0)
                                : const Color(0xFFFED7AA),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isFree
                                  ? Icons.check_circle_rounded
                                  : Icons.local_shipping_outlined,
                              size: 16,
                              color: isFree ? _kGreen : const Color(0xFFEA580C),
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                isFree
                                    ? 'FREE delivery applied!'
                                    : ((appState.freeDeliveryThreshold -
                                                  subtotal) >
                                              0
                                          ? 'Add Rs ${(appState.freeDeliveryThreshold - subtotal).toStringAsFixed(0)} more to get FREE delivery'
                                          : 'FREE delivery applied!'),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: isFree
                                      ? const Color(0xFF15803D)
                                      : const Color(0xFF9A3412),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 14),
                  // Final total — dark raised slab
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 18,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [_kInk2, _kInk],
                      ),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: _kInk.withValues(alpha: 0.35),
                          blurRadius: 20,
                          offset: const Offset(0, 12),
                        ),
                        const BoxShadow(
                          color: Color(0xFF0A0A10),
                          offset: Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.payments_rounded,
                          color: Color(0xFFFFB38F),
                          size: 22,
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'FINAL TOTAL',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.9,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                        Text(
                          'Rs ${effectiveTotal.toStringAsFixed(2)}',
                          style: TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.w900,
                            color: const Color(0xFFFFB38F),
                            shadows: [
                              Shadow(
                                color: _kOrange.withValues(alpha: 0.7),
                                blurRadius: 14,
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
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.bold = false,
    this.valueText,
    this.valueColor,
  });

  final String label;
  final double value;
  final bool bold;
  final String? valueText;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final displayText = valueText ?? 'Rs ${value.toStringAsFixed(2)}';
    final textColor = valueColor ?? (bold ? _kOrange : _kTextDark);

    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 280;
        final labelStyle = TextStyle(
          fontSize: bold ? (narrow ? 15 : 17) : (narrow ? 13.5 : 15),
          height: 1.25,
          color: bold ? _kTextDark : const Color(0xFF666666),
          fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
        );
        final valueStyle = TextStyle(
          fontSize: bold ? (narrow ? 17 : 20) : (narrow ? 13.5 : 15),
          height: 1.2,
          color: textColor,
          fontWeight: bold ? FontWeight.w900 : FontWeight.w600,
        );

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  softWrap: true,
                  style: labelStyle,
                ),
              ),
              const SizedBox(width: 10),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth * 0.48,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    displayText,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    softWrap: false,
                    style: valueStyle,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StoreDeliveryFeeRow extends StatelessWidget {
  const _StoreDeliveryFeeRow({
    required this.storeName,
    required this.distanceKm,
    required this.chargePerKm,
    required this.value,
    this.valueText,
    this.valueColor,
  });

  final String storeName;
  final double distanceKm;
  final double? chargePerKm;
  final double value;
  final String? valueText;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    // Very small distances can round to 0.00 km while the backend still
    // applies the configured minimum/base delivery fee.
    final explanation = distanceKm < 0.005
        ? 'Minimum delivery fee'
        : '${distanceKm.toStringAsFixed(2)} km × ₹${chargePerKm?.toStringAsFixed(2) ?? '0.00'}/km';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F8FB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFEEEEF3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(Icons.storefront_rounded, size: 15, color: _kOrange),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  storeName,
                  maxLines: 2,
                  softWrap: true,
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    color: _kTextDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  explanation,
                  maxLines: 2,
                  softWrap: true,
                  style: const TextStyle(fontSize: 10, color: _kTextMid),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            valueText ?? 'Rs ${value.toStringAsFixed(2)}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: valueColor ?? _kTextDark,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Multi-vendor card ────────────────────────────────────────────────────────

class _MultiVendorCard extends StatelessWidget {
  const _MultiVendorCard({required this.labels});
  final List<String> labels;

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
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
          const BoxShadow(color: Color(0xFFEFEFF4), offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _kOrangeLight,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: const [
                    BoxShadow(color: Color(0xFFFFD2C1), offset: Offset(0, 3)),
                  ],
                ),
                child: const Icon(
                  Icons.storefront_rounded,
                  color: _kOrange,
                  size: 20,
                ),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Text(
                  'Stores in your cart',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: _kTextDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'This cart will be split into separate orders by store.',
            style: TextStyle(fontSize: 12, color: Color(0xFF666666)),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: labels
                .map(
                  (label) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _kOrangeLight,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: _kOrange.withValues(alpha: 0.18),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: _kOrange.withValues(alpha: 0.12),
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _kOrange,
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }
}

// ─── Delivery address chip ────────────────────────────────────────────────────

class _DeliveryAddressChip extends StatelessWidget {
  const _DeliveryAddressChip({required this.address});
  final String address;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFF4EE), Color(0xFFFFE6DB)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _kOrange.withValues(alpha: 0.18)),
        boxShadow: [
          BoxShadow(
            color: _kOrange.withValues(alpha: 0.14),
            blurRadius: 14,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: _kOrange.withValues(alpha: 0.16),
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(Icons.local_shipping_rounded, size: 18, color: _kOrange),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Delivering to: $address',
              style: const TextStyle(
                fontSize: 12.5,
                color: _kOrangeDeep,
                fontWeight: FontWeight.w700,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Info Card ────────────────────────────────────────────────────────────────

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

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
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
          const BoxShadow(color: Color(0xFFEFEFF4), offset: Offset(0, 4)),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _kOrangeLight,
              borderRadius: BorderRadius.circular(12),
              boxShadow: const [
                BoxShadow(color: Color(0xFFFFD2C1), offset: Offset(0, 3)),
              ],
            ),
            child: Icon(icon, color: _kOrange, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: _kTextDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF666666),
                  ),
                ),
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: onAction,
                    style: FilledButton.styleFrom(
                      backgroundColor: _kOrange,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(actionLabel!),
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

class _GuestCheckoutDetailsSection extends StatelessWidget {
  const _GuestCheckoutDetailsSection({
    required this.formKey,
    required this.autovalidateMode,
    required this.updatingSummary,
    required this.nameCtrl,
    required this.phoneCtrl,
    required this.emailCtrl,
    required this.line1Ctrl,
    required this.areaCtrl,
    required this.landmarkCtrl,
    required this.cityCtrl,
    required this.stateCtrl,
    required this.pincodeCtrl,
    required this.instructionsCtrl,
    required this.locating,
    required this.hasLocation,
    this.latitude,
    this.longitude,
    this.locationNotice,
    required this.onSignIn,
    required this.onUseLocation,
    required this.onConfirmDetails,
    required this.onResetDetails,
    required this.onChanged,
  });

  final GlobalKey<FormState> formKey;
  final AutovalidateMode autovalidateMode;
  final bool updatingSummary;
  final TextEditingController nameCtrl;
  final TextEditingController phoneCtrl;
  final TextEditingController emailCtrl;
  final TextEditingController line1Ctrl;
  final TextEditingController areaCtrl;
  final TextEditingController landmarkCtrl;
  final TextEditingController cityCtrl;
  final TextEditingController stateCtrl;
  final TextEditingController pincodeCtrl;
  final TextEditingController instructionsCtrl;
  final bool locating;
  final bool hasLocation;
  final double? latitude;
  final double? longitude;
  final String? locationNotice;
  final VoidCallback onSignIn;
  final VoidCallback onUseLocation;
  final VoidCallback onConfirmDetails;
  final VoidCallback onResetDetails;
  final VoidCallback onChanged;

  InputDecoration _decoration(String label, {String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
        borderSide: const BorderSide(color: _kOrange, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFEF4444), width: 1.2),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFEF4444), width: 1.5),
      ),
      errorMaxLines: 2,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionLabel(
          icon: Icons.person_pin_circle_rounded,
          text: 'Guest delivery details',
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: _kOrangeLight,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _kOrange.withValues(alpha: 0.25)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.login_rounded, size: 18, color: _kOrange),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Already have an account?',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _kInk,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: onSignIn,
                    style: TextButton.styleFrom(
                      foregroundColor: _kOrangeDeep,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    child: const Text(
                      'Sign In',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const _AccountPerkRow(
                text: 'Saved delivery addresses & faster 1-tap checkout',
              ),
              const _AccountPerkRow(
                text: 'Live delivery map tracking, order history & Buy Again',
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _kBorder),
          ),
          child: Form(
            key: formKey,
            autovalidateMode: autovalidateMode,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: nameCtrl,
                  onChanged: (_) => onChanged(),
                  textCapitalization: TextCapitalization.words,
                  decoration: _decoration(
                    'Full name *',
                    hint: 'Enter your name',
                  ),
                  validator: (v) {
                    final text = (v ?? '').trim();
                    if (text.isEmpty) return 'Enter your full name';
                    if (text.length < 2) {
                      return 'Name must be at least 2 characters';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: phoneCtrl,
                  onChanged: (_) => onChanged(),
                  keyboardType: TextInputType.phone,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  maxLength: 10,
                  decoration: _decoration(
                    'Mobile number *',
                    hint: '10-digit mobile number',
                  ).copyWith(counterText: ''),
                  validator: (v) {
                    final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
                    if (digits.isEmpty) return 'Enter your mobile number';
                    if (digits.length != 10) {
                      return 'Enter a valid 10-digit mobile number';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: emailCtrl,
                  onChanged: (_) => onChanged(),
                  keyboardType: TextInputType.emailAddress,
                  decoration: _decoration(
                    'Email (optional)',
                    hint: 'For order confirmation email',
                  ),
                  validator: (v) {
                    final text = (v ?? '').trim();
                    if (text.isEmpty) return null;
                    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text)) {
                      return 'Enter a valid email address';
                    }
                    return null;
                  },
                ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: locating ? null : onUseLocation,
                      icon: locating
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.my_location_rounded, size: 18),
                      label: Text(
                        locating
                            ? 'Detecting...'
                            : (hasLocation
                                  ? 'Location detected'
                                  : 'Use current location'),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: hasLocation ? _kGreen : _kOrange,
                        side: BorderSide(
                          color: hasLocation ? _kGreen : _kOrange,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (locationNotice != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF8EB),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.location_off_rounded,
                        size: 16,
                        color: Color(0xFFB45309),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          locationNotice!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF92400E),
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else if (!hasLocation)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF4EC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _kOrange.withValues(alpha: 0.32),
                    ),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.gps_fixed_rounded,
                        size: 16,
                        color: _kOrangeDeep,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Please turn on GPS and tap "Use current location" to find the exact delivery fee.',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _kOrangeDeep,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _kGreen.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 16,
                        color: _kGreen,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'GPS location detected — delivery fee calculated accurately.',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF15803D),
                                height: 1.35,
                              ),
                            ),
                            if (latitude != null && longitude != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                'Lat: ${latitude!.toStringAsFixed(5)} · Long: ${longitude!.toStringAsFixed(5)}',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF166534),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              TextFormField(
                controller: line1Ctrl,
                onChanged: (_) => onChanged(),
                decoration: _decoration(
                  'House / Flat / Street *',
                  hint: 'Address line 1',
                ),
                validator: (v) {
                  if ((v ?? '').trim().isEmpty) {
                    return 'Enter house, flat, or street address';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: areaCtrl,
                      onChanged: (_) => onChanged(),
                      decoration: _decoration('Area / Locality'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: landmarkCtrl,
                      onChanged: (_) => onChanged(),
                      decoration: _decoration('Landmark'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: cityCtrl,
                      onChanged: (_) => onChanged(),
                      decoration: _decoration('City *'),
                      validator: (v) {
                        if ((v ?? '').trim().isEmpty) return 'Enter city';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: pincodeCtrl,
                      onChanged: (_) => onChanged(),
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      maxLength: 6,
                      decoration: _decoration('Pincode *').copyWith(
                        counterText: '',
                      ),
                      validator: (v) {
                        final digits = (v ?? '').trim();
                        if (digits.isEmpty) return 'Enter 6-digit pincode';
                        if (!RegExp(r'^\d{6}$').hasMatch(digits)) {
                          return 'Enter valid 6-digit pincode';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: stateCtrl,
                onChanged: (_) => onChanged(),
                decoration: _decoration('State'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: instructionsCtrl,
                onChanged: (_) => onChanged(),
                maxLines: 2,
                decoration: _decoration(
                  'Delivery instructions (optional)',
                  hint: 'Gate code, call on arrival, etc.',
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 46,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: updatingSummary
                              ? const [Color(0xFF9CA3AF), Color(0xFF6B7280)]
                              : const [_kOrange, _kOrangeDeep],
                        ),
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: updatingSummary
                            ? const []
                            : [
                                BoxShadow(
                                  color: _kOrange.withValues(alpha: 0.28),
                                  blurRadius: 12,
                                  offset: const Offset(0, 5),
                                ),
                              ],
                      ),
                      child: FilledButton.icon(
                        onPressed: updatingSummary ? null : onConfirmDetails,
                        icon: updatingSummary
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(
                                Icons.check_circle_outline_rounded,
                                size: 18,
                              ),
                        label: Text(
                          updatingSummary ? 'Updating...' : 'Update Summary',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          disabledBackgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: onResetDetails,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Reset'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _kOrangeDeep,
                      side: const BorderSide(color: _kOrange),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          ),
        ),
      ],
    );
  }
}

class _GuestDeliverySummaryCard extends StatelessWidget {
  const _GuestDeliverySummaryCard({
    required this.guestDetails,
    required this.address,
  });

  final Map<String, dynamic> guestDetails;
  final AddressModel address;

  @override
  Widget build(BuildContext context) {
    final name = (guestDetails['name'] ?? '').toString().trim();
    final phone = (guestDetails['phone'] ?? '').toString().trim();
    final email = (guestDetails['email'] ?? '').toString().trim();
    final instructions = (guestDetails['deliveryInstructions'] ?? '')
        .toString()
        .trim();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.local_shipping_outlined, size: 18, color: _kOrange),
              SizedBox(width: 8),
              Text(
                'Delivering to',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: _kTextDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (name.isNotEmpty || phone.isNotEmpty)
            Text(
              [name, phone].where((e) => e.isNotEmpty).join(' · '),
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: _kInk,
              ),
            ),
          if (email.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              email,
              style: const TextStyle(fontSize: 12, color: _kTextMid),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            address.fullAddress,
            style: const TextStyle(
              fontSize: 13,
              color: Color(0xFF4A4A5A),
              height: 1.35,
            ),
          ),
          if (instructions.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Note: $instructions',
              style: const TextStyle(
                fontSize: 12,
                color: _kTextMid,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AccountPerkRow extends StatelessWidget {
  const _AccountPerkRow({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              Icons.check_circle_rounded,
              size: 13,
              color: _kOrangeDeep,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF4A4A5A),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
