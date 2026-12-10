import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../app/data/api_service.dart';
import '../../app/data/notification_service.dart';
import '../../app/theme/charmpion_theme.dart';
import '../shop/shop_ui.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});
  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  final api = Get.find<ApiService>();
  final items = <Map<String, dynamic>>[];
  int page = 1;
  bool hasMore = false, loading = true;
  Object? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool more = false}) async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final next = more ? page + 1 : 1;
      final data = await api.notifications(page: next);
      setState(() {
        if (!more) items.clear();
        items.addAll(List<Map<String, dynamic>>.from(data['data']));
        hasMore = data['has_more'] == true;
        page = next;
      });
      Get.find<NotificationService>().unread.value =
          (data['unread_count'] as num?)?.toInt() ?? 0;
    } catch (e) {
      setState(() => error = e);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> open(Map<String, dynamic> item) async {
    if (item['is_read'] != true) {
      setState(() => item['is_read'] = true);
      final service = Get.find<NotificationService>();
      if (service.unread.value > 0) service.unread.value--;
      try {
        await api.markNotificationsRead(id: item['id'] as int);
      } catch (_) {}
    }
    if (item['order_id'] != null) Get.toNamed('/orders/${item['order_id']}');
  }

  Future<void> readAll() async {
    try {
      await api.markNotificationsRead();
      setState(() {
        for (final item in items) {
          item['is_read'] = true;
        }
      });
      Get.find<NotificationService>().unread.value = 0;
    } catch (e) {
      showError(e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Thông báo'), actions: [
        if (items.any((item) => item['is_read'] != true))
          TextButton(onPressed: readAll, child: const Text('Đọc tất cả'))
      ]),
      body: RefreshIndicator(
          onRefresh: load,
          child: error != null && items.isEmpty
              ? ListView(children: [Notice(message(error), retry: load)])
              : items.isEmpty && loading
                  ? const Center(child: CircularProgressIndicator())
                  : items.isEmpty
                      ? ListView(children: const [
                          Notice(
                              'Chưa có thông báo nào. Cập nhật đơn hàng sẽ xuất hiện ở đây.',
                              icon: Icons.notifications_none)
                        ])
                      : ListView.separated(
                          padding: pagePadding(context, size: 12),
                          itemCount: items.length + (hasMore ? 1 : 0),
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            if (index == items.length) {
                              return TextButton(
                                  onPressed:
                                      loading ? null : () => load(more: true),
                                  child: const Text('Xem thêm'));
                            }
                            final item = items[index];
                            final unread = item['is_read'] != true;
                            return Material(
                                color: unread
                                    ? CharmpionPalette.heaven
                                        .withValues(alpha: .35)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                child: ListTile(
                                    onTap: () => open(item),
                                    leading: Icon(
                                        unread
                                            ? Icons.notifications_active
                                            : Icons.notifications_none,
                                        color: CharmpionPalette.deepSea),
                                    title: Text('${item['title']}',
                                        style: TextStyle(
                                            fontWeight: unread
                                                ? FontWeight.w800
                                                : FontWeight.w600)),
                                    subtitle: Text(
                                        '${item['body'] ?? ''}\n${date(item['created_at'])}'),
                                    isThreeLine: true));
                          })));
}
