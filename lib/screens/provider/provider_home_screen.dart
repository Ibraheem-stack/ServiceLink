
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../chat/chat_list_screen.dart';
import '../profile/profile_screen.dart';
import '../settings/settings_screen.dart';
import '../notifications/notifications_screen.dart';
import 'request_details_screen.dart';
import 'service_status_screen.dart';

class ProviderHomeScreen extends StatefulWidget {
  const ProviderHomeScreen({super.key});

  @override
  State<ProviderHomeScreen> createState() =>
      _ProviderHomeScreenState();
}

class _ProviderHomeScreenState extends State<ProviderHomeScreen> {
  static const navy = Color(0xFF193752);
  static const blue = Color(0xFF2861F0);
  static const bg = Color(0xFFF4F5FB);

  final supabase = Supabase.instance.client;

  List<Map<String, dynamic>> nearbyRequests = [];
  List<Map<String, dynamic>> activeJobList = [];

  bool isLoadingLocation = false;
  bool isLoadingRequests = false;
  bool isLoadingJobs = false;

  String providerName = 'Provider';
  String locationMessage = 'Your location has not been updated yet.';

  double totalEarnings = 0;
  int completedJobCount = 0;

  RealtimeChannel? _realtimeChannel;

  @override
  void initState() {
    super.initState();

    loadProviderName();
    loadActiveJobs();
    refreshProviderLocation();
    subscribeToDashboardChanges();
  }

  void subscribeToDashboardChanges() {
    _realtimeChannel = supabase
        .channel('provider-dashboard-${supabase.auth.currentUser?.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'bids',
          callback: (payload) {
            refreshDashboardData();
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'service_requests',
          callback: (payload) {
            refreshDashboardData();
          },
        )
        .subscribe();
  }

  Future<void> refreshDashboardData() async {
    if (!mounted) return;

    await Future.wait([
      loadNearbyRequests(),
      loadActiveJobs(),
    ]);
  }

  Future<void> loadProviderName() async {
    try {
      final user = supabase.auth.currentUser;

      if (user == null) return;

      final profile = await supabase
          .from('profiles')
          .select('full_name')
          .eq('id', user.id)
          .maybeSingle();

      if (!mounted) return;

      setState(() {
        providerName =
            profile?['full_name']?.toString() ?? 'Provider';
      });
    } catch (error) {
      debugPrint('Provider name error: $error');
    }
  }

  Future<void> openNotifications() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const NotificationsScreen(),
      ),
    );
  }

  Future<void> openMessages() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const ChatListScreen(
          isProvider: true,
        ),
      ),
    );
  }

  Future<void> openProfile() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const ProfileScreen(
          isProvider: true,
        ),
      ),
    );

    if (mounted) {
      loadProviderName();
    }
  }

  Future<void> openSettings() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const SettingsScreen(
          isProvider: true,
        ),
      ),
    );

    if (mounted) {
      loadProviderName();
    }
  }

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> refreshProviderLocation() async {
    if (isLoadingLocation) return;

    setState(() {
      isLoadingLocation = true;
      locationMessage = 'Getting your current location...';
    });

    try {
      final serviceEnabled =
          await Geolocator.isLocationServiceEnabled();

      if (!serviceEnabled) {
        throw Exception(
          'Please turn on your phone location services.',
        );
      }

      LocationPermission permission =
          await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        throw Exception('Location permission was denied.');
      }

      if (permission == LocationPermission.deniedForever) {
        throw Exception(
          'Location permission is permanently denied. Enable it in app settings.',
        );
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      await supabase.rpc(
        'save_provider_location',
        params: {
          'p_latitude': position.latitude,
          'p_longitude': position.longitude,
        },
      );

      if (!mounted) return;

      setState(() {
        locationMessage = 'Your location is updated.';
      });

      await loadNearbyRequests();
    } catch (error) {
      if (!mounted) return;

      setState(() {
        locationMessage = error
            .toString()
            .replaceFirst('Exception: ', '');
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(locationMessage)),
      );
    } finally {
      if (mounted) {
        setState(() => isLoadingLocation = false);
      }
    }
  }

  Future<void> loadNearbyRequests() async {
    if (!mounted) return;

    setState(() => isLoadingRequests = true);

    try {
      final result = await supabase.rpc(
        'get_nearby_service_requests',
      );

      final rows = (result as List)
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();

      if (!mounted) return;

      setState(() {
        nearbyRequests = rows;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        nearbyRequests = [];
      });

      debugPrint('Nearby requests error: $error');
    } finally {
      if (mounted) {
        setState(() => isLoadingRequests = false);
      }
    }
  }

  Future<void> loadActiveJobs() async {
    if (!mounted) return;

    setState(() => isLoadingJobs = true);

    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        throw Exception('Please log in again.');
      }

      final bidData = await supabase
          .from('bids')
          .select('request_id, price')
          .eq('provider_id', user.id)
          .eq('status', 'accepted');

      final acceptedBids =
          List<Map<String, dynamic>>.from(bidData);

      if (acceptedBids.isEmpty) {
        if (!mounted) return;

        setState(() {
          activeJobList = [];
          totalEarnings = 0;
          completedJobCount = 0;
        });
        return;
      }

      final requestIds = acceptedBids
          .map((bid) => bid['request_id'].toString())
          .toList();

      final requestData = await supabase
          .from('service_requests')
          .select()
          .inFilter('id', requestIds)
          .order('created_at', ascending: false);

      final requests =
          List<Map<String, dynamic>>.from(requestData);

      final customerIds = requests
          .map((request) => request['customer_id'].toString())
          .toSet()
          .toList();

      final profileData = customerIds.isEmpty
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(
              await supabase
                  .from('profiles')
                  .select('id, full_name')
                  .inFilter('id', customerIds),
            );

      final customerNames = {
        for (final profile in profileData)
          profile['id'].toString():
              profile['full_name']?.toString() ?? 'Customer',
      };

      final acceptedPrices = {
        for (final bid in acceptedBids)
          bid['request_id'].toString():
              (bid['price'] as num).toDouble(),
      };

      final jobs = requests.map((request) {
        final id = request['id'].toString();

        return {
          ...request,
          'customer_name':
              customerNames[request['customer_id'].toString()] ??
                  'Customer',
          'accepted_price': acceptedPrices[id] ??
              ((request['budget'] as num?)?.toDouble() ?? 0),
        };
      }).toList();

      final completedJobs = jobs.where((job) {
        return job['status']?.toString().toLowerCase() ==
            'completed';
      }).toList();

      double earnings = 0;

      for (final job in completedJobs) {
        earnings +=
            (job['accepted_price'] as num?)?.toDouble() ?? 0;
      }

      if (!mounted) return;

      setState(() {
        activeJobList = jobs;
        totalEarnings = earnings;
        completedJobCount = completedJobs.length;
      });
    } catch (error) {
      if (!mounted) return;

      debugPrint('Active jobs error: $error');

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not load active jobs: ${error.toString()}',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => isLoadingJobs = false);
      }
    }
  }

  int get activeJobsCount {
    return activeJobList.where((job) {
      final status = job['status']?.toString().toLowerCase();

      return status != 'completed' && status != 'cancelled';
    }).length;
  }

  String formatAmount(double amount) {
    return amount.toStringAsFixed(0).replaceAllMapped(
          RegExp(r'\B(?=(\d{3})+(?!\d))'),
          (match) => ',',
        );
  }

  Widget statCard(String value, String label, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        margin: const EdgeInsets.only(right: 7),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: blue, size: 18),
            const SizedBox(height: 7),
            Text(
              value,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: navy,
              ),
            ),
            Text(
              label,
              style: const TextStyle(
                fontSize: 9,
                color: Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget nearbyRequestCards(BuildContext context) {
    if (isLoadingRequests) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(25),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (nearbyRequests.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Column(
          children: [
            Icon(
              Icons.location_searching,
              size: 35,
              color: Colors.grey,
            ),
            SizedBox(height: 8),
            Text(
              'No open requests found within 20 km.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.grey,
                fontSize: 12,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: nearbyRequests.map((request) {
        final title =
            request['title']?.toString() ?? 'Service Request';
        final category =
            request['category']?.toString() ?? 'Other';
        final description =
            request['description']?.toString() ?? '';
        final customerName =
            request['customer_name']?.toString() ?? 'Customer';

        final budget =
            double.tryParse(request['budget'].toString()) ?? 0;

        final distance =
            double.tryParse(request['distance_km'].toString()) ?? 0;

        final requestId = request['request_id'].toString();

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    category == 'Plumbing'
                        ? Icons.plumbing
                        : category == 'Electrical'
                            ? Icons.electrical_services
                            : Icons.cleaning_services,
                    color: blue,
                    size: 19,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      category,
                      style: const TextStyle(
                        fontSize: 10,
                        color: blue,
                      ),
                    ),
                  ),
                  Text(
                    'Rs. ${budget.toStringAsFixed(0)}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.teal,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: navy,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  color: Colors.black54,
                ),
              ),
              const SizedBox(height: 9),
              Row(
                children: [
                  const Icon(
                    Icons.person_outline,
                    size: 14,
                    color: Colors.grey,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      customerName,
                      style: const TextStyle(
                        fontSize: 10,
                        color: Colors.grey,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.location_on_outlined,
                    size: 14,
                    color: Colors.teal,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '${distance.toStringAsFixed(1)} km',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Colors.teal,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () async {
                    final result = await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => RequestDetailsScreen(
                          requestId: requestId,
                          requestTitle: title,
                          category: category,
                          budget: 'Rs. ${budget.toStringAsFixed(0)}',
                          remoteDescription: description,
                          remoteCustomerName: customerName,
                          remoteLocation:
                              'Approximately ${distance.toStringAsFixed(1)} km from your location',
                        ),
                      ),
                    );

                    if (result == true && mounted) {
                      await loadNearbyRequests();
                    }
                  },
                  child: const Text(
                    'View details →',
                    style: TextStyle(fontSize: 11, color: blue),
                  ),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  String displayStatus(String status) {
    switch (status) {
      case 'on_the_way':
        return 'On the Way';
      case 'in_progress':
        return 'In Progress';
      case 'completed':
        return 'Completed';
      default:
        return 'Accepted';
    }
  }

  Widget activeJobs(BuildContext context) {
    if (isLoadingJobs) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (activeJobList.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Text(
          'No accepted jobs yet.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey, fontSize: 12),
        ),
      );
    }

    return Column(
      children: activeJobList.map((job) {
        final status = job['status']?.toString() ?? 'accepted';

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE6EAF2)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.work_outline, color: blue, size: 19),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      job['title']?.toString() ?? 'Service Request',
                      style: const TextStyle(
                        color: navy,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Text(
                'Customer: ${job['customer_name']}',
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
              const SizedBox(height: 5),
              Text(
                'Status: ${displayStatus(status)}',
                style: const TextStyle(
                  fontSize: 11,
                  color: Colors.teal,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                'Accepted Price: Rs. ${formatAmount((job['accepted_price'] as num).toDouble())}',
                style: const TextStyle(fontSize: 11, color: navy),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 40,
                child: ElevatedButton.icon(
                  onPressed: status == 'completed'
                      ? null
                      : () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ServiceStatusScreen(
                                requestId: job['id'].toString(),
                              ),
                            ),
                          );

                          if (mounted) {
                            await loadActiveJobs();
                          }
                        },
                  icon: const Icon(Icons.update, size: 17),
                  label: Text(
                    status == 'completed'
                        ? 'Job Completed'
                        : 'Update Status',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: blue,
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  @override
  void dispose() {
    final channel = _realtimeChannel;

    if (channel != null) {
      supabase.removeChannel(channel);
    }

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(17, 15, 17, 20),
              decoration: const BoxDecoration(
                color: navy,
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(15),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'SERVICELINK PROVIDER',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 9,
                            letterSpacing: 1,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: openNotifications,
                        tooltip: 'Notifications',
                        icon: const Icon(
                          Icons.notifications_none,
                          color: Colors.white,
                          size: 23,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Good Morning, $providerName',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on,
                        color: Colors.white70,
                        size: 15,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          locationMessage,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 10,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: openSettings,
                        tooltip: 'Settings',
                        icon: const Icon(
                          Icons.settings_outlined,
                          color: Colors.white,
                        ),
                      ),
                      IconButton(
                        onPressed: isLoadingLocation
                            ? null
                            : refreshProviderLocation,
                        icon: isLoadingLocation
                            ? const SizedBox(
                                height: 17,
                                width: 17,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(
                                Icons.my_location,
                                color: Colors.white,
                              ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  Row(
                    children: [
                      statCard(
                        nearbyRequests.length.toString(),
                        'Nearby Requests',
                        Icons.assignment_outlined,
                      ),
                      statCard(
                        activeJobsCount.toString(),
                        'Active Jobs',
                        Icons.work_outline,
                      ),
                      statCard(
                        'Rs.${formatAmount(totalEarnings)}',
                        'Earnings ($completedJobCount completed)',
                        Icons.payments_outlined,
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  const Text(
                    'Available Requests',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: navy,
                      fontSize: 15,
                    ),
                  ),

                  const SizedBox(height: 5),

                  const Text(
                    'Open jobs within 20 km of your current location',
                    style: TextStyle(fontSize: 10, color: Colors.grey),
                  ),

                  const SizedBox(height: 13),

                  nearbyRequestCards(context),

                  const SizedBox(height: 22),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Active Jobs',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: navy,
                          fontSize: 15,
                        ),
                      ),
                      IconButton(
                        onPressed: isLoadingJobs
                            ? null
                            : refreshDashboardData,
                        icon: const Icon(Icons.refresh, color: blue),
                        tooltip: 'Refresh dashboard',
                      ),
                    ],
                  ),

                  const SizedBox(height: 5),

                  activeJobs(context),

                  const SizedBox(height: 20),

                  Container(
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF0FF),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.access_time, color: blue),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Your location is used to find nearby jobs. Refresh it when you move to another area.',
                            style: TextStyle(
                              color: navy,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              color: Colors.white,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _NavItem(
                    icon: Icons.home,
                    label: 'Home',
                    active: true,
                    onTap: () {},
                  ),
                  _NavItem(
                    icon: Icons.assignment_outlined,
                    label: 'Jobs',
                    onTap: () {
                      showMessage('Jobs section is displayed on Home.');
                    },
                  ),
                  _NavItem(
                    icon: Icons.chat_bubble_outline,
                    label: 'Messages',
                    onTap: openMessages,
                  ),
                  _NavItem(
                    icon: Icons.person_outline,
                    label: 'Profile',
                    onTap: openProfile,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 3,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              color: active ? const Color(0xFF2861F0) : Colors.grey,
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 9,
                color: active
                    ? const Color(0xFF2861F0)
                    : Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
