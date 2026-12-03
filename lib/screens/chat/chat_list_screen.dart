
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_screen.dart';

class ChatListScreen extends StatefulWidget {
  final bool isProvider;

  const ChatListScreen({
    super.key,
    required this.isProvider,
  });

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> {
  final supabase = Supabase.instance.client;

  List<Map<String, dynamic>> chats = [];
  bool isLoading = true;
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    loadChats();
  }

  Future<void> loadChats() async {
    final user = supabase.auth.currentUser;

    if (user == null) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
        errorMessage = 'Please log in to view your messages.';
      });
      return;
    }

    if (mounted) {
      setState(() {
        isLoading = true;
        errorMessage = null;
      });
    }

    try {
      List<Map<String, dynamic>> requestRows = [];
      List<Map<String, dynamic>> acceptedBids = [];

      if (widget.isProvider) {
        // Find requests where this provider's bid was accepted.
        final bidResponse = await supabase
            .from('bids')
            .select('request_id, provider_id')
            .eq('provider_id', user.id)
            .eq('status', 'accepted');

        acceptedBids =
            List<Map<String, dynamic>>.from(bidResponse);

        final requestIds = acceptedBids
            .map((bid) => bid['request_id'].toString())
            .toSet()
            .toList();

        if (requestIds.isNotEmpty) {
          final response = await supabase
              .from('service_requests')
              .select('id, title, customer_id, status')
              .inFilter('id', requestIds);

          requestRows =
              List<Map<String, dynamic>>.from(response);
        }
      } else {
        // Find this customer's service requests.
        final response = await supabase
            .from('service_requests')
            .select('id, title, customer_id, status')
            .eq('customer_id', user.id)
            .order('created_at', ascending: false);

        requestRows =
            List<Map<String, dynamic>>.from(response);

        final requestIds = requestRows
            .map((request) => request['id'].toString())
            .toList();

        if (requestIds.isNotEmpty) {
          // Only show conversations with an accepted provider.
          final bidResponse = await supabase
              .from('bids')
              .select('request_id, provider_id')
              .inFilter('request_id', requestIds)
              .eq('status', 'accepted');

          acceptedBids =
              List<Map<String, dynamic>>.from(bidResponse);
        }
      }

      if (requestRows.isEmpty || acceptedBids.isEmpty) {
        if (!mounted) return;

        setState(() {
          chats = [];
          isLoading = false;
        });
        return;
      }

      // Map each request to the other participant.
      final otherUserIds = <String, String>{};

      if (widget.isProvider) {
        final requestMap = {
          for (final request in requestRows)
            request['id'].toString(): request,
        };

        for (final bid in acceptedBids) {
          final requestId = bid['request_id'].toString();
          final request = requestMap[requestId];

          if (request != null) {
            otherUserIds[requestId] =
                request['customer_id'].toString();
          }
        }
      } else {
        for (final bid in acceptedBids) {
          otherUserIds[bid['request_id'].toString()] =
              bid['provider_id'].toString();
        }
      }

      final userIds = otherUserIds.values.toSet().toList();

      final userNames = <String, String>{};

      if (userIds.isNotEmpty) {
        final profileResponse = await supabase
            .from('profiles')
            .select('id, full_name')
            .inFilter('id', userIds);

        for (final profile in profileResponse) {
          userNames[profile['id'].toString()] =
              (profile['full_name'] ?? 'User').toString();
        }
      }

      final loadedChats = <Map<String, dynamic>>[];

      for (final request in requestRows) {
        final requestId = request['id'].toString();
        final otherUserId = otherUserIds[requestId];

        if (otherUserId == null) continue;

        loadedChats.add({
          'request_id': requestId,
          'request_title': request['title'] ?? 'Service Request',
          'other_user_id': otherUserId,
          'other_user_name': userNames[otherUserId] ?? 'User',
          'status': request['status'] ?? '',
        });
      }

      if (!mounted) return;

      setState(() {
        chats = loadedChats;
        isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
        errorMessage = 'Could not load chats. Please try again.';
      });

      debugPrint('Chat list error: $error');
    }
  }

  Future<void> openChat(Map<String, dynamic> chat) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          requestId: chat['request_id'].toString(),
          otherUserId: chat['other_user_id'].toString(),
          otherUserName: chat['other_user_name'].toString(),
          requestTitle: chat['request_title'].toString(),
        ),
      ),
    );

    if (mounted) {
      loadChats();
    }
  }

  @override
  Widget build(BuildContext context) {
    final title =
        widget.isProvider ? 'Customer Messages' : 'Messages';

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        backgroundColor: const Color(0xFF193752),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            onPressed: loadChats,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (isLoading) {
      return const Center(
        child: CircularProgressIndicator(
          color: Color(0xFF193752),
        ),
      );
    }

    if (errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                size: 50,
                color: Colors.redAccent,
              ),
              const SizedBox(height: 12),
              Text(
                errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: loadChats,
                child: const Text('Try Again'),
              ),
            ],
          ),
        ),
      );
    }

    if (chats.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.chat_bubble_outline,
                size: 65,
                color: Color(0xFF9AA8B5),
              ),
              const SizedBox(height: 16),
              const Text(
                'No conversations yet',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF193752),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                widget.isProvider
                    ? 'When a customer accepts your bid, you can chat with them here.'
                    : 'When you accept a provider\'s bid, you can chat with them here.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  color: Colors.grey,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: loadChats,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: chats.length,
        separatorBuilder: (context, index) =>
            const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final chat = chats[index];

          return Card(
            elevation: 1,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 10,
              ),
              leading: const CircleAvatar(
                radius: 25,
                backgroundColor: Color(0xFFE6EEF5),
                child: Icon(
                  Icons.person,
                  color: Color(0xFF193752),
                  size: 28,
                ),
              ),
              title: Text(
                chat['other_user_name'].toString(),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF193752),
                ),
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Text(
                  chat['request_title'].toString(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.grey,
                    fontSize: 13,
                  ),
                ),
              ),
              trailing: const Icon(
                Icons.arrow_forward_ios,
                size: 16,
                color: Color(0xFF193752),
              ),
              onTap: () => openChat(chat),
            ),
          );
        },
      ),
    );
  }
}
