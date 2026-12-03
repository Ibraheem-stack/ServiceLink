
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/app_theme.dart';
import '../../services/notification_service.dart';
import '../splash/splash_screen.dart';
import '../chat/chat_list_screen.dart';
import '../profile/profile_screen.dart';
import '../settings/settings_screen.dart';
import '../notifications/notifications_screen.dart';
import 'create_request_screen.dart';
import 'received_bids_screen.dart';

class CustomerHomeScreen extends StatefulWidget {
  const CustomerHomeScreen({super.key});

  @override
  State<CustomerHomeScreen> createState() =>
      _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<CustomerHomeScreen> {
  final supabase = Supabase.instance.client;

  int selectedIndex = 0;
  bool isLoggingOut = false;
  bool isLoadingRequests = true;

  String? requestsError;
  String? deletingRequestId;

  List<Map<String, dynamic>> customerRequests = [];

  @override
  void initState() {
    super.initState();
    loadCustomerRequests();
  }

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  String getStatusText(String status) {
    switch (status.toLowerCase()) {
      case 'open':
        return 'Open';
      case 'accepted':
        return 'Accepted';
      case 'on_the_way':
        return 'Provider on the way';
      case 'in_progress':
        return 'In progress';
      case 'completed':
        return 'Completed';
      case 'cancelled':
        return 'Cancelled';
      default:
        return status;
    }
  }

  Color getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'accepted':
      case 'completed':
        return const Color(0xFF16865B);
      case 'cancelled':
        return Colors.red;
      default:
        return AppTheme.blue;
    }
  }

  Future<void> loadCustomerRequests() async {
    if (mounted) {
      setState(() {
        isLoadingRequests = true;
        requestsError = null;
      });
    }

    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        throw Exception('Please log in again.');
      }

      final requestData = await supabase
          .from('service_requests')
          .select()
          .eq('customer_id', user.id)
          .isFilter('deleted_at', null)
          .order('created_at', ascending: false);

      final loadedRequests =
          List<Map<String, dynamic>>.from(requestData);

      final Map<String, int> bidCounts = {};

      if (loadedRequests.isNotEmpty) {
        final requestIds = loadedRequests
            .map((request) => request['id'].toString())
            .toList();

        final bidData = await supabase
            .from('bids')
            .select('request_id')
            .inFilter('request_id', requestIds);

        for (final bid in bidData) {
          final requestId = bid['request_id'].toString();

          bidCounts[requestId] =
              (bidCounts[requestId] ?? 0) + 1;
        }
      }

      for (final request in loadedRequests) {
        final requestId = request['id'].toString();
        request['bid_count'] = bidCounts[requestId] ?? 0;
      }

      if (!mounted) return;

      setState(() {
        customerRequests = loadedRequests;
        isLoadingRequests = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        requestsError = error
            .toString()
            .replaceFirst('Exception: ', '');
        isLoadingRequests = false;
      });
    }
  }

  Future<void> deleteRequest(String requestId) async {
    if (deletingRequestId != null) return;

    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Request'),
        content: const Text(
          'Are you sure you want to delete this service request? '
          'It will no longer appear in your active requests.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext, false);
            },
            child: const Text('Keep Request'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.pop(dialogContext, true);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (shouldDelete != true || !mounted) return;

    setState(() {
      deletingRequestId = requestId;
    });

    try {
      final result = await supabase.rpc(
        'customer_delete_service_request',
        params: {
          'p_request_id': requestId,
        },
      );

      if (!mounted) return;

      if (result == true) {
        setState(() {
          customerRequests.removeWhere(
            (request) => request['id'].toString() == requestId,
          );
        });

        showMessage('Service request deleted successfully.');
      } else {
        showMessage(
          'Request could not be deleted. Please refresh and try again.',
        );
      }
    } catch (error) {
      showMessage(
        'Delete failed: ${error.toString().replaceFirst('Exception: ', '')}',
      );
    } finally {
      if (mounted) {
        setState(() {
          deletingRequestId = null;
        });
      }
    }
  }

  Future<void> logout() async {
    if (isLoggingOut) return;

    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Logout'),
        content: const Text(
          'Are you sure you want to logout?',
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
            child: const Text('Logout'),
          ),
        ],
      ),
    );

    if (shouldLogout != true || !mounted) return;

    setState(() {
      isLoggingOut = true;
    });

    try {
      await NotificationService.instance.unregisterCurrentDevice();
      await supabase.auth.signOut();

      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => const SplashScreen(),
        ),
        (route) => false,
      );
    } catch (error) {
      showMessage('Logout failed. Please try again.');

      if (mounted) {
        setState(() {
          isLoggingOut = false;
        });
      }
    }
  }

  Future<void> openReceivedBids(String requestId) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReceivedBidsScreen(
          requestId: requestId,
        ),
      ),
    );

    if (mounted) {
      loadCustomerRequests();
    }
  }

  Future<void> openMessages() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const ChatListScreen(
          isProvider: false,
        ),
      ),
    );

    if (!mounted) return;

    setState(() {
      selectedIndex = 0;
    });
  }

  Future<void> openProfile() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const ProfileScreen(
          isProvider: false,
        ),
      ),
    );

    if (!mounted) return;

    setState(() {
      selectedIndex = 0;
    });
  }

  Future<void> openSettings() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const SettingsScreen(
          isProvider: false,
        ),
      ),
    );
  }

  Widget emptyRequestsWidget() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: const Color(0xFFE1E8F0),
        ),
      ),
      child: const Column(
        children: [
          Icon(
            Icons.assignment_outlined,
            color: AppTheme.blue,
            size: 35,
          ),
          SizedBox(height: 10),
          Text(
            'No service requests yet',
            style: TextStyle(
              color: AppTheme.darkText,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 5),
          Text(
            'Create a request to receive offers from providers.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppTheme.muted,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget activeRequestsSection() {
    if (isLoadingRequests) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(25),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (requestsError != null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: const Color(0xFFE1E8F0),
          ),
        ),
        child: Column(
          children: [
            const Icon(
              Icons.error_outline,
              color: Colors.red,
              size: 32,
            ),
            const SizedBox(height: 10),
            Text(
              requestsError!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppTheme.muted,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              onPressed: loadCustomerRequests,
              icon: const Icon(Icons.refresh),
              label: const Text('Try Again'),
            ),
          ],
        ),
      );
    }

    if (customerRequests.isEmpty) {
      return emptyRequestsWidget();
    }

    return Column(
      children: customerRequests.map((request) {
        final requestId = request['id'].toString();
        final title = request['title']?.toString() ??
            'Service Request';
        final category = request['category']?.toString() ?? '';
        final location = request['location']?.toString() ?? '';
        final status = request['status']?.toString() ?? 'open';

        final budget =
            (request['budget'] as num?)?.toDouble() ?? 0;

        final bidCount = request['bid_count'] as int? ?? 0;
        final statusColor = getStatusColor(status);
        final isDeleting = deletingRequestId == requestId;

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: const Color(0xFFE1E8F0),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.assignment_outlined,
                    color: AppTheme.blue,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: AppTheme.darkText,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      getStatusText(status),
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '$category • $location',
                style: const TextStyle(
                  color: AppTheme.muted,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Budget: Rs. ${budget.toStringAsFixed(0)}',
                style: const TextStyle(
                  color: AppTheme.muted,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '$bidCount ${bidCount == 1 ? 'bid' : 'bids'} received',
                style: const TextStyle(
                  color: AppTheme.blue,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: isDeleting
                        ? null
                        : () => openReceivedBids(requestId),
                    child: const Text('View received bids →'),
                  ),
                  const SizedBox(width: 6),
                  TextButton.icon(
                    onPressed: deletingRequestId != null
                        ? null
                        : () => deleteRequest(requestId),
                    icon: isDeleting
                        ? const SizedBox(
                            height: 16,
                            width: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.red,
                            ),
                          )
                        : const Icon(
                            Icons.delete_outline,
                            color: Colors.red,
                            size: 19,
                          ),
                    label: Text(
                      isDeleting ? 'Deleting' : 'Delete',
                      style: const TextStyle(
                        color: Colors.red,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(
                        20, 20, 12, 25,
                      ),
                      decoration: const BoxDecoration(
                        color: AppTheme.navy,
                        borderRadius: BorderRadius.vertical(
                          bottom: Radius.circular(20),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'YOUR LOCATION',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                SizedBox(height: 7),
                                Text(
                                  'Gulberg III, Lahore',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 19,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      const NotificationsScreen(),
                                ),
                              );
                            },
                            tooltip: 'Notifications',
                            icon: const Icon(
                              Icons.notifications_none,
                              color: Colors.white,
                              size: 25,
                            ),
                          ),
                          IconButton(
                            onPressed: openSettings,
                            tooltip: 'Settings',
                            icon: const Icon(
                              Icons.settings_outlined,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                          IconButton(
                            onPressed: isLoggingOut ? null : logout,
                            tooltip: 'Logout',
                            icon: isLoggingOut
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(
                                    Icons.logout,
                                    color: Colors.white,
                                    size: 24,
                                  ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          TextField(
                            onSubmitted: (value) {
                              showMessage('Searching for $value');
                            },
                            decoration: InputDecoration(
                              hintText: 'What service do you need?',
                              prefixIcon: const Icon(
                                Icons.search,
                                color: AppTheme.muted,
                              ),
                              filled: true,
                              fillColor: Colors.white,
                              contentPadding:
                                  const EdgeInsets.symmetric(
                                vertical: 14,
                              ),
                              border: OutlineInputBorder(
                                borderRadius:
                                    BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),
                          const Text(
                            'Explore services',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.darkText,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              _ServiceCategory(
                                icon: Icons.plumbing,
                                name: 'Plumbing',
                                onTap: () =>
                                    showMessage('Plumbing selected'),
                              ),
                              const SizedBox(width: 10),
                              _ServiceCategory(
                                icon: Icons.electrical_services,
                                name: 'Electrical',
                                onTap: () => showMessage(
                                  'Electrical selected',
                                ),
                              ),
                              const SizedBox(width: 10),
                              _ServiceCategory(
                                icon: Icons.cleaning_services,
                                name: 'Cleaning',
                                onTap: () =>
                                    showMessage('Cleaning selected'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 25),
                          Row(
                            mainAxisAlignment:
                                MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Nearby Providers',
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.darkText,
                                ),
                              ),
                              TextButton(
                                onPressed: () => showMessage(
                                  'All providers coming soon',
                                ),
                                child: const Text('View all'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          const _ProviderCard(
                            name: 'Ahmed Ali',
                            service: 'Plumber',
                            rating: '4.8',
                            distance: '1.2 km away',
                            price: 'Rs. 2500',
                          ),
                          const SizedBox(height: 25),
                          Row(
                            mainAxisAlignment:
                                MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Active Requests',
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.darkText,
                                ),
                              ),
                              IconButton(
                                onPressed: isLoadingRequests
                                    ? null
                                    : loadCustomerRequests,
                                tooltip: 'Refresh requests',
                                icon: const Icon(
                                  Icons.refresh,
                                  color: AppTheme.blue,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          activeRequestsSection(),
                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            height: 54,
                            child: ElevatedButton(
                              style: AppTheme.buttonStyle(),
                              onPressed: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        const CreateRequestScreen(),
                                  ),
                                );

                                if (mounted) {
                                  loadCustomerRequests();
                                }
                              },
                              child: const Text(
                                'CREATE NEW REQUEST',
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
            BottomNavigationBar(
              currentIndex: selectedIndex,
              onTap: (index) {
                if (index == 2) {
                  openMessages();
                  return;
                }

                if (index == 3) {
                  openProfile();
                  return;
                }

                setState(() {
                  selectedIndex = index;
                });

                if (index == 1) {
                  showMessage(
                    'Requests section is displayed on Home.',
                  );
                }
              },
              type: BottomNavigationBarType.fixed,
              selectedItemColor: AppTheme.blue,
              unselectedItemColor: AppTheme.muted,
              backgroundColor: Colors.white,
              selectedFontSize: 11,
              unselectedFontSize: 11,
              items: const [
                BottomNavigationBarItem(
                  icon: Icon(Icons.home_outlined),
                  label: 'Home',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.assignment_outlined),
                  label: 'Requests',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.chat_bubble_outline),
                  label: 'Messages',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.person_outline),
                  label: 'Profile',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ServiceCategory extends StatelessWidget {
  final IconData icon;
  final String name;
  final VoidCallback onTap;

  const _ServiceCategory({
    required this.icon,
    required this.name,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: const Color(0xFFE1E8F0),
            ),
          ),
          child: Column(
            children: [
              Icon(icon, color: AppTheme.navy, size: 27),
              const SizedBox(height: 8),
              Text(
                name,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.darkText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProviderCard extends StatelessWidget {
  final String name;
  final String service;
  final String rating;
  final String distance;
  final String price;

  const _ProviderCard({
    required this.name,
    required this.service,
    required this.rating,
    required this.distance,
    required this.price,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFFE1E8F0),
        ),
      ),
      child: Row(
        children: [
          const CircleAvatar(
            radius: 25,
            backgroundColor: Color(0xFFE7EDF7),
            child: Icon(
              Icons.person,
              color: AppTheme.navy,
              size: 30,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkText,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '$service • ★ $rating',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.muted,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  distance,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.muted,
                  ),
                ),
              ],
            ),
          ),
          Text(
            price,
            style: const TextStyle(
              color: AppTheme.darkText,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
