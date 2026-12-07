import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/utils/network_image_url.dart';
import '../../providers/app_state.dart';
import '../../widgets/bottom_nav_bar.dart';

const _kOrange = Color(0xFFE8541A);
const _kOrangeLight = Color(0xFFFFF0EB);
const _kBg = Color(0xFFF7FAF4);
const _kCard = Colors.white;
const _kTextDark = Color(0xFF1A1A1A);
const _kTextMid = Color(0xFF667064);
const _kBorder = Color(0xFFE3E8DF);

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  static const routeName = '/notifications';

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  Future<List<dynamic>>? _notificationsFuture;
  String? _loadedForToken;

  Future<List<dynamic>> _fetchNotifications(AppState state) {
    if (state.isGuest || state.token == null) {
      return Future.value(const <dynamic>[]);
    }
    final role = state.user?.role ?? UserRoles.user;
    return state.notificationsForRole(role);
  }

  Future<void> _reload(AppState state) async {
    final future = _fetchNotifications(state);
    setState(() {
      _notificationsFuture = future;
      _loadedForToken = state.token;
    });
    await future;
  }

  Future<void> _markAsRead(
    AppState state,
    Map<String, dynamic> item,
  ) async {
    final id = (item['_id'] ?? item['id'])?.toString();
    final isUnread = item['read'] != true && item['isRead'] != true;
    if (id == null || id.isEmpty || !isUnread || state.token == null) return;
    try {
      await state.apiService.patch(
        '/notifications/$id/read',
        token: state.token,
        body: const <String, dynamic>{},
      );
      if (!mounted) return;
      await _reload(state);
    } catch (_) {
      // Non-blocking: keep UI responsive even if mark-read fails.
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      backgroundColor: _kBg,
      body: SafeArea(
        child: Consumer<AppState>(
          builder: (context, state, _) {
            if (_notificationsFuture == null || _loadedForToken != state.token) {
              _loadedForToken = state.token;
              _notificationsFuture = _fetchNotifications(state);
            }
            return FutureBuilder<List<dynamic>>(
              future: _notificationsFuture,
              builder: (context, snapshot) {
                final notifications = snapshot.data ?? const [];
                final loading =
                    snapshot.connectionState == ConnectionState.waiting;
                final unreadCount = notifications
                    .whereType<Map<String, dynamic>>()
                    .where((item) {
                      return item['read'] != true && item['isRead'] != true;
                    })
                    .length;

                return RefreshIndicator(
                  color: _kOrange,
                  onRefresh: () => _reload(state),
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                          child: Row(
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
                                        color: Colors.black.withValues(
                                          alpha: 0.07,
                                        ),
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
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Text(
                                  'Notifications',
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                    color: _kTextDark,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: loading ? null : () => _reload(state),
                                child: Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: _kCard,
                                    borderRadius: BorderRadius.circular(14),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.07,
                                        ),
                                        blurRadius: 10,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: const Icon(
                                    Icons.refresh_rounded,
                                    size: 22,
                                    color: _kOrange,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: 16)),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: _SummaryCard(
                            total: notifications.length,
                            unread: unreadCount,
                            loading: loading,
                          ),
                        ),
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: 16)),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: _InfoStrip(),
                        ),
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: 16)),
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          0,
                          16,
                          16 + bottomInset,
                        ),
                        sliver: _NotificationList(
                          notifications: notifications,
                          loading: loading,
                          hasError: snapshot.hasError,
                          isGuest: state.isGuest,
                          onRetry: () => _reload(state),
                          onTapItem: (item) => _markAsRead(state, item),
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
      bottomNavigationBar: BottomNavBar(
        index: 3,
        onTap: (i) => BottomNavBar.navigate(context, i),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.total,
    required this.unread,
    required this.loading,
  });

  final int total;
  final int unread;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFF26522), Color(0xFFE8401A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: _kOrange.withValues(alpha: 0.28),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(
              Icons.campaign_rounded,
              color: Colors.white,
              size: 28,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Your alerts at a glance',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  loading
                      ? 'Loading your notifications...'
                      : 'You have $total notifications${unread > 0 ? ', $unread unread' : ''}.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.88),
                    fontSize: 12.5,
                    height: 1.4,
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

class _InfoStrip extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _kBorder),
      ),
      child: Row(
        children: const [
          Icon(Icons.notifications_none_rounded, color: _kOrange),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Order updates, offers, and delivery alerts will appear here.',
              style: TextStyle(color: _kTextMid, fontSize: 12.5, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationList extends StatelessWidget {
  const _NotificationList({
    required this.notifications,
    required this.loading,
    required this.hasError,
    required this.isGuest,
    required this.onRetry,
    required this.onTapItem,
  });

  final List<dynamic> notifications;
  final bool loading;
  final bool hasError;
  final bool isGuest;
  final VoidCallback onRetry;
  final ValueChanged<Map<String, dynamic>> onTapItem;

  @override
  Widget build(BuildContext context) {
    if (loading && notifications.isEmpty) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.only(top: 40),
          child: Center(child: CircularProgressIndicator(color: _kOrange)),
        ),
      );
    }

    if (hasError && notifications.isEmpty) {
      return SliverToBoxAdapter(
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: _kCard,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: _kBorder),
          ),
          child: Column(
            children: [
              const Icon(Icons.error_outline_rounded, size: 42, color: _kOrange),
              const SizedBox(height: 12),
              const Text(
                'Unable to load notifications',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: _kTextDark,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Pull down or tap retry to check your latest alerts.',
                textAlign: TextAlign.center,
                style: TextStyle(color: _kTextMid, height: 1.4),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: onRetry,
                style: FilledButton.styleFrom(backgroundColor: _kOrange),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (notifications.isEmpty) {
      return SliverToBoxAdapter(
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: _kCard,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: _kBorder),
          ),
          child: Column(
            children: [
              const Icon(Icons.notifications_off_rounded, size: 42, color: _kTextMid),
              const SizedBox(height: 12),
              Text(
                isGuest ? 'Sign in to view notifications' : 'No notifications yet',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: _kTextDark,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                isGuest
                    ? 'Order updates, offers, and delivery alerts will appear here once you sign in.'
                    : 'When you receive order updates or offers, they will show here.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: _kTextMid, height: 1.4),
              ),
            ],
          ),
        ),
      );
    }

    return SliverList.separated(
      itemCount: notifications.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final raw = notifications[index];
        if (raw is! Map) return const SizedBox.shrink();
        final item = Map<String, dynamic>.from(raw);
        final title = item['title'] as String? ?? 'Notification';
        final body =
            item['body'] as String? ?? item['message'] as String? ?? '';
        final imageUrl = NetworkImageUrl.normalize(
          item['imageUrl']?.toString(),
        );
        final createdAt = _formatTimestamp(item['sentAt'] ?? item['createdAt']);
        final isUnread = item['read'] != true && item['isRead'] != true;
        final type =
            (item['type'] as String? ??
                    item['notificationType'] as String? ??
                    'general')
                .replaceAll('_', ' ')
                .toUpperCase();

        return GestureDetector(
          onTap: () => onTapItem(item),
          child: _NotificationCard(
            title: title,
            body: body,
            imageUrl: imageUrl,
            createdAt: createdAt,
            unread: isUnread,
            type: type,
          ),
        );
      },
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.title,
    required this.body,
    required this.imageUrl,
    required this.createdAt,
    required this.unread,
    required this.type,
  });

  final String title;
  final String body;
  final String imageUrl;
  final String createdAt;
  final bool unread;
  final String type;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: unread ? _kOrange.withValues(alpha: 0.22) : _kBorder,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFF26522), Color(0xFFE8401A)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.notifications_active_rounded,
              color: Colors.white,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w900,
                          color: _kTextDark,
                        ),
                      ),
                    ),
                    if (unread)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _kOrangeLight,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'NEW',
                          style: TextStyle(
                            color: _kOrange,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                  ],
                ),
                if (body.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    body,
                    style: const TextStyle(
                      color: _kTextMid,
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                ],
                if (imageUrl.startsWith('http')) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      imageUrl,
                      height: 130,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _kBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: _kBorder),
                      ),
                      child: Text(
                        type,
                        style: const TextStyle(
                          color: _kTextMid,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      createdAt,
                      style: const TextStyle(
                        color: _kTextMid,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _formatTimestamp(dynamic raw) {
  final value = raw?.toString();
  if (value == null || value.isEmpty) return 'Just now';
  final dt = DateTime.tryParse(value)?.toLocal();
  if (dt == null) return 'Just now';
  final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final minute = dt.minute.toString().padLeft(2, '0');
  final period = dt.hour >= 12 ? 'PM' : 'AM';
  final day = dt.day.toString().padLeft(2, '0');
  final month = dt.month.toString().padLeft(2, '0');
  final year = dt.year;
  return '$day/$month/$year, $hour:$minute $period';
}
