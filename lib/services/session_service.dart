import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_model.dart';

class SessionService {
  SessionService({
    FlutterSecureStorage? secureStorage,
    SharedPreferences? prefs,
  }) : _secureStorage = secureStorage ?? const FlutterSecureStorage(),
       _prefs = prefs;

  static const _tokenKey = 'auth_token';
  static const _loggedInKey = 'is_logged_in';
  static const _userKey = 'auth_user';
  static const _userIdKey = 'user_id';
  static const _userNameKey = 'user_name';
  static const _emailKey = 'user_email';
  static const _roleKey = 'user_role';
  static const _reviewedProductKeysPrefix = 'reviewed_product_keys';
  static const _guestTokenKey = 'doormart_guest_token';
  static const _guestCartKey = 'doormart_guest_cart';
  static const _guestWishlistKey = 'doormart_guest_wishlist';
  static const _guestDetailsKey = 'doormart_guest_details';
  static const _guestOrdersKey = 'doormart_guest_orders';
  static const _guestCheckoutIdKey = 'doormart_guest_checkout_id';
  static const _lastBulkOrderKey = 'doormart_last_bulk_order';

  final FlutterSecureStorage _secureStorage;
  SharedPreferences? _prefs;

  Future<SharedPreferences> get _sharedPrefs async =>
      _prefs ??= await SharedPreferences.getInstance();

  Future<void> saveSession({
    required String token,
    required UserModel user,
  }) async {
    final prefs = await _sharedPrefs;
    await _secureStorage.write(key: _tokenKey, value: token);
    await prefs.setBool(_loggedInKey, true);
    await prefs.setString(_userKey, user.toStorage());
    await prefs.setString(_userIdKey, user.id);
    await prefs.setString(_userNameKey, user.name);
    await prefs.setString(_emailKey, user.email ?? '');
    await prefs.setString(_roleKey, user.role);
  }

  Future<String?> getToken() => _secureStorage.read(key: _tokenKey);

  Future<String?> getUserRole() async {
    final prefs = await _sharedPrefs;
    return prefs.getString(_roleKey);
  }

  Future<bool> isLoggedIn() async {
    final prefs = await _sharedPrefs;
    final token = await getToken();
    return (prefs.getBool(_loggedInKey) ?? false) && token != null;
  }

  Future<UserModel?> getSavedUser() async {
    final prefs = await _sharedPrefs;
    final raw = prefs.getString(_userKey);
    if (raw == null || raw.isEmpty) return null;
    return UserModel.fromStorage(raw);
  }

  Future<void> clearSession() async {
    final prefs = await _sharedPrefs;
    final userId = prefs.getString(_userIdKey);
    await _secureStorage.delete(key: _tokenKey);
    await prefs.remove(_loggedInKey);
    await prefs.remove(_userKey);
    await prefs.remove(_userIdKey);
    await prefs.remove(_userNameKey);
    await prefs.remove(_emailKey);
    await prefs.remove(_roleKey);
    if (userId != null && userId.isNotEmpty) {
      await prefs.remove(_reviewedProductKeysScopedKey(userId));
    }
  }

  Future<Set<String>> getReviewedProductKeys({String? userId}) async {
    final prefs = await _sharedPrefs;
    final scopedKey = _reviewedProductKeysScopedKey(userId);
    return (prefs.getStringList(scopedKey) ?? const <String>[]).toSet();
  }

  Future<void> addReviewedProductKey({
    required String key,
    String? userId,
  }) async {
    final prefs = await _sharedPrefs;
    final scopedKey = _reviewedProductKeysScopedKey(userId);
    final keys = (prefs.getStringList(scopedKey) ?? const <String>[]).toSet();
    keys.add(key);
    await prefs.setStringList(scopedKey, keys.toList(growable: false));
  }

  Future<void> saveReviewedProductKeys({
    required Set<String> keys,
    String? userId,
  }) async {
    final prefs = await _sharedPrefs;
    final scopedKey = _reviewedProductKeysScopedKey(userId);
    await prefs.setStringList(scopedKey, keys.toList(growable: false));
  }

  String _reviewedProductKeysScopedKey(String? userId) {
    final scope = (userId ?? '').trim().isEmpty ? 'guest' : userId!.trim();
    return '${_reviewedProductKeysPrefix}_$scope';
  }

  Future<String> getOrCreateGuestToken() async {
    final prefs = await _sharedPrefs;
    final existing = prefs.getString(_guestTokenKey)?.trim();
    if (existing != null && existing.length >= 24) {
      return existing;
    }
    final rng = Random.secure();
    final bytes = List<int>.generate(32, (_) => rng.nextInt(256));
    final created = bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    await prefs.setString(_guestTokenKey, created);
    return created;
  }

  Future<String?> getGuestToken() async {
    final prefs = await _sharedPrefs;
    final value = prefs.getString(_guestTokenKey)?.trim();
    if (value == null || value.length < 24) return null;
    return value;
  }

  Future<List<Map<String, dynamic>>> getGuestCartRaw() async {
    final prefs = await _sharedPrefs;
    final raw = prefs.getString(_guestCartKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.whereType<Map<String, dynamic>>().toList();
      }
    } catch (_) {}
    return const [];
  }

  Future<void> saveGuestCartRaw(List<Map<String, dynamic>> items) async {
    final prefs = await _sharedPrefs;
    if (items.isEmpty) {
      await prefs.remove(_guestCartKey);
      return;
    }
    await prefs.setString(_guestCartKey, jsonEncode(items));
  }

  Future<void> clearGuestCart() async {
    final prefs = await _sharedPrefs;
    await prefs.remove(_guestCartKey);
  }

  Future<List<String>> getGuestWishlistIds() async {
    final prefs = await _sharedPrefs;
    return prefs.getStringList(_guestWishlistKey) ?? const <String>[];
  }

  Future<void> saveGuestWishlistIds(List<String> ids) async {
    final prefs = await _sharedPrefs;
    if (ids.isEmpty) {
      await prefs.remove(_guestWishlistKey);
      return;
    }
    await prefs.setStringList(_guestWishlistKey, ids.toSet().toList());
  }

  Future<void> clearGuestWishlist() async {
    final prefs = await _sharedPrefs;
    await prefs.remove(_guestWishlistKey);
  }

  Future<Map<String, dynamic>?> getGuestDetails() async {
    final prefs = await _sharedPrefs;
    final raw = prefs.getString(_guestDetailsKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return null;
  }

  Future<void> saveGuestDetails(Map<String, dynamic> details) async {
    final prefs = await _sharedPrefs;
    await prefs.setString(_guestDetailsKey, jsonEncode(details));
  }

  Future<void> clearGuestDetails() async {
    final prefs = await _sharedPrefs;
    await prefs.remove(_guestDetailsKey);
  }

  Future<List<Map<String, dynamic>>> getGuestOrders() async {
    final prefs = await _sharedPrefs;
    final raw = prefs.getString(_guestOrdersKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.whereType<Map<String, dynamic>>().toList();
      }
    } catch (_) {}
    return const [];
  }

  Future<void> saveGuestOrder({
    required String id,
    required String phone,
    String? orderNumber,
    String? createdAt,
  }) async {
    final trimmedId = id.trim();
    if (trimmedId.isEmpty) return;
    final existing = await getGuestOrders();
    final updated = <Map<String, dynamic>>[
      {
        'id': trimmedId,
        'phone': phone.trim(),
        if (orderNumber != null && orderNumber.isNotEmpty)
          'orderNumber': orderNumber,
        'createdAt': createdAt ?? DateTime.now().toIso8601String(),
      },
      ...existing.where((entry) => entry['id'] != trimmedId),
    ];
    final capped = updated.take(20).toList(growable: false);
    final prefs = await _sharedPrefs;
    await prefs.setString(_guestOrdersKey, jsonEncode(capped));
  }

  Future<String?> getGuestCheckoutId() async {
    final prefs = await _sharedPrefs;
    final value = prefs.getString(_guestCheckoutIdKey)?.trim();
    return (value == null || value.isEmpty) ? null : value;
  }

  Future<void> saveGuestCheckoutId(String id) async {
    final prefs = await _sharedPrefs;
    await prefs.setString(_guestCheckoutIdKey, id);
  }

  Future<void> clearGuestCheckoutId() async {
    final prefs = await _sharedPrefs;
    await prefs.remove(_guestCheckoutIdKey);
  }

  Future<void> saveLastBulkOrder(Map<String, dynamic> data) async {
    final prefs = await _sharedPrefs;
    await prefs.setString(_lastBulkOrderKey, jsonEncode(data));
  }

  Future<Map<String, dynamic>?> getLastBulkOrder() async {
    final prefs = await _sharedPrefs;
    final raw = prefs.getString(_lastBulkOrderKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return null;
  }
}
