
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ServiceTrackingScreen extends StatefulWidget {
  final String requestId;

  const ServiceTrackingScreen({
    super.key,
    required this.requestId,
  });

  @override
  State<ServiceTrackingScreen> createState() =>
      _ServiceTrackingScreenState();
}

class _ServiceTrackingScreenState extends State<ServiceTrackingScreen> {
  static const navy = Color(0xFF193752);
  static const blue = Color(0xFF2861F0);
  static const background = Color(0xFFF4F5FB);

  final supabase = Supabase.instance.client;
  final TextEditingController reviewController = TextEditingController();

  final List<String> statuses = const [
    'Accepted',
    'On the Way',
    'In Progress',
    'Completed',
  ];

  final List<String> descriptions = const [
    'Your request has been accepted',
    'Your service provider is coming to your location',
    'Service work has started',
    'Your service has been completed',
  ];

  Map<String, dynamic>? request;
  List<Map<String, dynamic>> updates = [];

  List<Map<String, dynamic>> problemImages = [];
  List<Map<String, dynamic>> completionImages = [];

  String providerName = 'Provider';
  String price = 'Not set';
  String serviceAddress = 'Location shared after bid acceptance';
  String? providerId;

  bool isLoading = true;
  String? errorMessage;
  String? imageError;

  int selectedRating = 5;
  bool isSubmittingReview = false;
  Map<String, dynamic>? myReview;
  String? reviewError;

  @override
  void initState() {
    super.initState();
    loadTrackingData();
  }

  @override
  void dispose() {
    reviewController.dispose();
    super.dispose();
  }

  int statusIndex(String status) {
    switch (status.toLowerCase()) {
      case 'on_the_way':
        return 1;
      case 'in_progress':
        return 2;
      case 'completed':
        return 3;
      default:
        return 0;
    }
  }

  Future<List<Map<String, dynamic>>> loadImages(
    String imageType,
  ) async {
    final result = await supabase
        .from('service_request_images')
        .select('image_path, image_type, created_at')
        .eq('request_id', widget.requestId)
        .eq('image_type', imageType)
        .order('created_at', ascending: true);

    final records = List<Map<String, dynamic>>.from(result);
    final List<Map<String, dynamic>> images = [];

    for (final record in records) {
      final path = record['image_path']?.toString();

      if (path == null || path.isEmpty) continue;

      try {
        final signedUrl = await supabase.storage
            .from('service-images')
            .createSignedUrl(path, 3600);

        images.add({
          ...record,
          'signed_url': signedUrl,
        });
      } catch (error) {
        debugPrint('Could not load image $path: $error');
      }
    }

    return images;
  }

  Future<void> loadTrackingData() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
      imageError = null;
      reviewError = null;
    });

    try {
      final requestResult = await supabase
          .from('service_requests')
          .select()
          .eq('id', widget.requestId)
          .single();

      final bidResult = await supabase
          .from('bids')
          .select('provider_id, price')
          .eq('request_id', widget.requestId)
          .eq('status', 'accepted')
          .maybeSingle();

      String loadedProviderName = 'Provider';
      String loadedPrice = 'Not set';
      String? loadedProviderId;

      if (bidResult != null) {
        loadedProviderId = bidResult['provider_id']?.toString();

        final bidPrice = bidResult['price'];

        if (bidPrice is num) {
          loadedPrice = 'Rs. ${bidPrice.toStringAsFixed(0)}';
        } else if (bidPrice != null) {
          loadedPrice = 'Rs. $bidPrice';
        }

        if (loadedProviderId != null) {
          final providerProfile = await supabase
              .from('profiles')
              .select('full_name')
              .eq('id', loadedProviderId)
              .maybeSingle();

          loadedProviderName =
              providerProfile?['full_name']?.toString() ?? 'Provider';
        }
      }

      final updateResult = await supabase
          .from('service_updates')
          .select()
          .eq('request_id', widget.requestId)
          .order('created_at', ascending: true);

      String loadedAddress = 'Location shared after bid acceptance';

      final locationResult = await supabase
          .from('service_request_locations')
          .select('exact_address')
          .eq('request_id', widget.requestId)
          .maybeSingle();

      if (locationResult != null &&
          locationResult['exact_address'] != null) {
        loadedAddress = locationResult['exact_address'].toString();
      }

      List<Map<String, dynamic>> loadedProblemImages = [];
      List<Map<String, dynamic>> loadedCompletionImages = [];
      String? loadedImageError;

      try {
        loadedProblemImages = await loadImages('problem');
        loadedCompletionImages = await loadImages('completion');
      } catch (error) {
        loadedImageError = error.toString();
        debugPrint('Could not load service images: $error');
      }

      Map<String, dynamic>? loadedReview;

      final currentUserId = supabase.auth.currentUser?.id;
      final customerId = requestResult['customer_id']?.toString();

      if (currentUserId != null &&
          customerId == currentUserId &&
          loadedProviderId != null) {
        try {
          loadedReview = await supabase
              .from('reviews')
              .select('rating, comment, created_at')
              .eq('request_id', widget.requestId)
              .eq('reviewer_id', currentUserId)
              .maybeSingle();
        } catch (error) {
          debugPrint('Could not load existing review: $error');
        }
      }

      if (!mounted) return;

      setState(() {
        request = Map<String, dynamic>.from(requestResult);
        updates = List<Map<String, dynamic>>.from(updateResult);
        providerName = loadedProviderName;
        providerId = loadedProviderId;
        price = loadedPrice;
        serviceAddress = loadedAddress;
        problemImages = loadedProblemImages;
        completionImages = loadedCompletionImages;
        imageError = loadedImageError;
        myReview = loadedReview;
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

  Future<void> submitReview() async {
    final currentUserId = supabase.auth.currentUser?.id;

    if (currentUserId == null || providerId == null) {
      setState(() {
        reviewError = 'Please sign in again before submitting your review.';
      });
      return;
    }

    if (myReview != null) return;

    setState(() {
      isSubmittingReview = true;
      reviewError = null;
    });

    try {
      final comment = reviewController.text.trim();

      await supabase.from('reviews').insert({
        'request_id': widget.requestId,
        'reviewer_id': currentUserId,
        'reviewee_id': providerId,
        'rating': selectedRating,
        'comment': comment.isEmpty ? null : comment,
      });

      final savedReview = await supabase
          .from('reviews')
          .select('rating, comment, created_at')
          .eq('request_id', widget.requestId)
          .eq('reviewer_id', currentUserId)
          .single();

      if (!mounted) return;

      setState(() {
        myReview = savedReview;
        isSubmittingReview = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Your review has been published successfully.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (error) {
      if (!mounted) return;

      setState(() {
        isSubmittingReview = false;
        reviewError = error.toString();
      });
    }
  }

  // TEMPORARY DIAGNOSTIC SECTION
  // This helps us identify why the customer review form is hidden.
  Widget reviewSection() {
    final status = request?['status']?.toString();
    final currentUserId = supabase.auth.currentUser?.id;
    final customerId = request?['customer_id']?.toString();

    final isCompleted = status?.toLowerCase() == 'completed';
    final isCustomer = currentUserId != null &&
        currentUserId == customerId;
    final hasProvider = providerId != null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Review Diagnostic',
            style: TextStyle(
              color: navy,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 12),
          Text('Request status: ${status ?? "NULL"}'),
          Text('Current user ID: ${currentUserId ?? "NULL"}'),
          Text('Customer ID: ${customerId ?? "NULL"}'),
          Text('Provider ID: ${providerId ?? "NULL"}'),
          Text('Existing review: ${myReview != null}'),
          const SizedBox(height: 12),
          _diagnosticRow('Service completed', isCompleted),
          _diagnosticRow('Logged-in user is customer', isCustomer),
          _diagnosticRow('Accepted provider loaded', hasProvider),
          const Divider(),
          Text(
            isCompleted && isCustomer && hasProvider
                ? 'All conditions passed. The review form should appear.'
                : 'One or more conditions failed. We need to correct them.',
            style: TextStyle(
              color: isCompleted && isCustomer && hasProvider
                  ? Colors.green
                  : Colors.red,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _diagnosticRow(String label, bool passed) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(
            passed ? Icons.check_circle : Icons.cancel,
            color: passed ? Colors.green : Colors.red,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(label)),
        ],
      ),
    );
  }

  Widget imageSection({
    required String title,
    required String subtitle,
    required List<Map<String, dynamic>> images,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: blue, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: navy,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
              Text(
                '${images.length}',
                style: const TextStyle(
                  color: blue,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            subtitle,
            style: const TextStyle(
              color: Colors.grey,
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 12),
          if (images.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No photos uploaded yet.',
                style: TextStyle(
                  color: Colors.grey,
                  fontSize: 11,
                ),
              ),
            )
          else
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: images.map((image) {
                final imageUrl = image['signed_url']?.toString() ?? '';

                return GestureDetector(
                  onTap: imageUrl.isEmpty
                      ? null
                      : () {
                          showDialog(
                            context: context,
                            builder: (context) {
                              return Dialog(
                                backgroundColor: Colors.black,
                                insetPadding: const EdgeInsets.all(15),
                                child: Stack(
                                  children: [
                                    InteractiveViewer(
                                      child: Image.network(
                                        imageUrl,
                                        fit: BoxFit.contain,
                                        width: double.infinity,
                                        errorBuilder:
                                            (context, error, stackTrace) {
                                          return const Padding(
                                            padding: EdgeInsets.all(25),
                                            child: Text(
                                              'Could not display image.',
                                              style: TextStyle(
                                                color: Colors.white,
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                    Positioned(
                                      top: 5,
                                      right: 5,
                                      child: IconButton(
                                        onPressed: () =>
                                            Navigator.pop(context),
                                        icon: const Icon(
                                          Icons.close,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          );
                        },
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(
                      imageUrl,
                      width: 105,
                      height: 105,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) {
                        return Container(
                          width: 105,
                          height: 105,
                          color: const Color(0xFFE9EEF9),
                          child: const Icon(
                            Icons.broken_image_outlined,
                            color: Colors.grey,
                          ),
                        );
                      },
                    ),
                  ),
                );
              }).toList(),
            ),
          if (images.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text(
              'Tap a photo to view it larger.',
              style: TextStyle(
                color: Colors.grey,
                fontSize: 9,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget progressStep({
    required String title,
    required String subtitle,
    required bool completed,
    required bool current,
    required bool last,
  }) {
    final color = completed || current ? blue : Colors.grey.shade300;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: completed ? Colors.teal : Colors.white,
                    border: Border.all(color: color, width: 2),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    completed ? Icons.check : Icons.circle,
                    size: completed ? 14 : 8,
                    color: completed ? Colors.white : color,
                  ),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      color: completed
                          ? Colors.teal
                          : Colors.grey.shade300,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: current || completed ? navy : Colors.grey,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 10,
                      color: Colors.grey,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (current)
            const Text(
              'Now',
              style: TextStyle(color: blue, fontSize: 11),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Track Service')),
        body: const Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (errorMessage != null || request == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Track Service')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  errorMessage ?? 'Request not found.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: loadTrackingData,
                  child: const Text('Try Again'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final currentStatus = statusIndex(
      request!['status']?.toString() ?? 'accepted',
    );

    final category = request!['category']?.toString() ?? '';
    final title = request!['title']?.toString() ?? 'Service Request';

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: navy,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Track Service',
          style: TextStyle(fontSize: 17),
        ),
        actions: [
          IconButton(
            onPressed: loadTrackingData,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh tracking',
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: navy,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '$category • $serviceAddress',
                  style: const TextStyle(
                    fontSize: 11,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: List.generate(4, (index) {
                    final active = currentStatus >= index;

                    return Expanded(
                      child: Column(
                        children: [
                          Icon(
                            active
                                ? Icons.check_circle
                                : Icons.radio_button_unchecked,
                            color: active ? Colors.teal : Colors.grey,
                            size: 20,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            statuses[index],
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 9,
                              color: active ? Colors.teal : Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          imageSection(
            title: 'Problem Photos',
            subtitle: 'Photos uploaded when the service request was created',
            images: problemImages,
            icon: Icons.photo_library_outlined,
          ),

          const SizedBox(height: 12),

          imageSection(
            title: 'Completed Work Photos',
            subtitle: 'Photos uploaded by your service provider',
            images: completionImages,
            icon: Icons.task_alt,
          ),

          if (imageError != null) ...[
            const SizedBox(height: 8),
            Text(
              'Photos could not be loaded. Please check Supabase image permissions. Details: $imageError',
              style: const TextStyle(
                color: Colors.red,
                fontSize: 10,
              ),
            ),
          ],

          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Service Progress',
                  style: TextStyle(
                    color: navy,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 17),
                ...List.generate(4, (index) {
                  return progressStep(
                    title: statuses[index],
                    subtitle: index == 1
                        ? '$providerName is coming to your location'
                        : descriptions[index],
                    completed: currentStatus > index,
                    current: currentStatus == index,
                    last: index == 3,
                  );
                }),
                if (updates.isNotEmpty) ...[
                  const Divider(),
                  const SizedBox(height: 8),
                  const Text(
                    'Provider Updates',
                    style: TextStyle(
                      color: navy,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ...updates.map((update) {
                    final status = update['status']?.toString() ?? '';
                    final note = update['note']?.toString() ?? '';

                    final date = update['created_at'] == null
                        ? ''
                        : DateTime.parse(
                            update['created_at'].toString(),
                          ).toLocal().toString().substring(0, 16);

                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF4F5FB),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            status.replaceAll('_', ' ').toUpperCase(),
                            style: const TextStyle(
                              color: navy,
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                          if (note.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              note,
                              style: const TextStyle(
                                color: Colors.black54,
                                fontSize: 11,
                              ),
                            ),
                          ],
                          if (date.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              date,
                              style: const TextStyle(
                                color: Colors.grey,
                                fontSize: 9,
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),

          const SizedBox(height: 16),

          reviewSection(),

          const SizedBox(height: 16),

          Container(
            height: 125,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFE4EAF2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.location_on,
                  color: blue,
                  size: 32,
                ),
                const SizedBox(height: 5),
                Text(
                  serviceAddress,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: navy,
                    fontWeight: FontWeight.w600,
                    fontSize: 11,
                  ),
                ),
                Text(
                  providerName,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Colors.black54,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  backgroundColor: Color(0xFFE9EEF9),
                  child: Icon(Icons.person, color: navy),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        providerName,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: navy,
                        ),
                      ),
                      const Text(
                        'Service Provider',
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  price,
                  style: const TextStyle(
                    color: navy,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: loadTrackingData,
              icon: const Icon(Icons.refresh, size: 17),
              label: const Text('Refresh Service Status'),
              style: OutlinedButton.styleFrom(
                foregroundColor: blue,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
