


import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  static const navy = Color(0xFF193752);
  static const blue = Color(0xFF2861F0);
  static const background = Color(0xFFF4F5FB);

  final supabase = Supabase.instance.client;

  List<Map<String, dynamic>> notifications = [];

  bool isLoading = true;
  String? errorMessage;

  RealtimeChannel? notificationChannel;

  @override
  void initState() {
    super.initState();
    loadNotifications();
    subscribeToNotifications();
  }

  void subscribeToNotifications() {
    notificationChannel = supabase
        .channel('user-notifications-${supabase.auth.currentUser?.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'notifications',
          callback: (payload) {
            loadNotifications();
          },
        )
        .subscribe();
  }

  Future<void> loadNotifications() async {
    if (!mounted) return;

    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        throw Exception('Please log in again.');
      }

      final result = await supabase
          .from('notifications')
          .select()
          .eq('user_id', user.id)
          .order('created_at', ascending: false);

      if (!mounted) return;

      setState(() {
        notifications =
            List<Map<String, dynamic>>.from(result);
        isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        errorMessage = error.toString();
        isLoading = false;
      });
    }
  }

  int get unreadCount {
    return notifications.where((notification) {
      return notification['is_read'] != true;
    }).length;
  }

  Future<void> markAsRead(
    Map<String, dynamic> notification,
  ) async {
    if (notification['is_read'] == true) return;

    final user = supabase.auth.currentUser;
    if (user == null) return;

    final id = notification['id'].toString();

    try {
      await supabase
          .from('notifications')
          .update({'is_read': true})
          .eq('id', id)
          .eq('user_id', user.id);

      if (!mounted) return;

      setState(() {
        final index = notifications.indexWhere(
          (item) => item['id'].toString() == id,
        );

        if (index != -1) {
          notifications[index]['is_read'] = true;
        }
      });
    } catch (error) {
      showMessage('Could not mark notification as read.');
    }
  }

  Future<void> deleteNotification(String id) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Notification'),
        content: const Text(
          'Are you sure you want to delete this notification?',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext, false);
            },
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(dialogContext, true);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (shouldDelete != true || !mounted) return;

    final user = supabase.auth.currentUser;
    if (user == null) return;

    try {
      await supabase
          .from('notifications')
          .delete()
          .eq('id', id)
          .eq('user_id', user.id);

      if (!mounted) return;

      setState(() {
        notifications.removeWhere(
          (item) => item['id'].toString() == id,
        );
      });

      showMessage('Notification deleted.');
    } catch (error) {
      showMessage('Could not delete notification.');
    }
  }

  String formatDate(dynamic value) {
    if (value == null) return '';

    final date = DateTime.tryParse(value.toString());

    if (date == null) return '';

    final localDate = date.toLocal();

    final day = localDate.day.toString().padLeft(2, '0');
    final month = localDate.month.toString().padLeft(2, '0');
    final year = localDate.year;

    final hour = localDate.hour % 12 == 0
        ? 12
        : localDate.hour % 12;

    final minute =
        localDate.minute.toString().padLeft(2, '0');

    final period = localDate.hour >= 12 ? 'PM' : 'AM';

    return '$day/$month/$year • $hour:$minute $period';
  }

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget buildNotificationCard(
    Map<String, dynamic> notification,
  ) {
    final id = notification['id'].toString();
    final title =
        notification['title']?.toString() ?? 'Notification';
    final body = notification['body']?.toString() ?? '';
    final isRead = notification['is_read'] == true;
    final createdAt = formatDate(notification['created_at']);

    return Container(
      margin: const EdgeInsets.only(bottom: 11),
      decoration: BoxDecoration(
        color: isRead ? Colors.white : const Color(0xFFEDF3FF),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: isRead
              ? const Color(0xFFE4E9F1)
              : const Color(0xFFC9D9FF),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: () => markAsRead(notification),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 42,
                width: 42,
                decoration: BoxDecoration(
                  color: isRead
                      ? const Color(0xFFEAF0F8)
                      : const Color(0xFFDCE7FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.notifications_active_outlined,
                  color: blue,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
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
                              color: navy,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (!isRead)
                          Container(
                            height: 8,
                            width: 8,
                            decoration: const BoxDecoration(
                              color: blue,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      body,
                      style: const TextStyle(
                        color: Colors.black87,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      createdAt,
                      style: const TextStyle(
                        color: Colors.grey,
                        fontSize: 10,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        TextButton(
                          onPressed: isRead
                              ? null
                              : () => markAsRead(notification),
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(0, 30),
                            tapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            isRead ? 'Read' : 'Mark as read',
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          onPressed: () =>
                              deleteNotification(id),
                          tooltip: 'Delete notification',
                          constraints: const BoxConstraints(
                            minWidth: 35,
                            minHeight: 35,
                          ),
                          padding: EdgeInsets.zero,
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.red,
                            size: 20,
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
    );
  }

  @override
  void dispose() {
    final channel = notificationChannel;

    if (channel != null) {
      supabase.removeChannel(channel);
    }

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: navy,
        foregroundColor: Colors.white,
        title: const Text(
          'Notifications',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        actions: [
          IconButton(
            onPressed: isLoading ? null : loadNotifications,
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: loadNotifications,
        child: isLoading
            ? const Center(
                child: CircularProgressIndicator(),
              )
            : errorMessage != null
                ? ListView(
                    children: [
                      const SizedBox(height: 100),
                      const Icon(
                        Icons.error_outline,
                        color: Colors.red,
                        size: 40,
                      ),
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 25,
                        ),
                        child: Text(
                          errorMessage!,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Center(
                        child: ElevatedButton(
                          onPressed: loadNotifications,
                          child: const Text('Try Again'),
                        ),
                      ),
                    ],
                  )
                : notifications.isEmpty
                    ? ListView(
                        children: [
                          const SizedBox(height: 120),
                          const Icon(
                            Icons.notifications_none,
                            color: Colors.grey,
                            size: 65,
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'No notifications yet',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: navy,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 7),
                          const Text(
                            'Your service updates and alerts will appear here.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.grey,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      )
                    : ListView(
                        padding: const EdgeInsets.all(15),
                        children: [
                          Text(
                            '${notifications.length} notifications • $unreadCount unread',
                            style: const TextStyle(
                              color: navy,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 13),
                          ...notifications.map(
                            buildNotificationCard,
                          ),
                        ],
                      ),
      ),
    );
  }
}
