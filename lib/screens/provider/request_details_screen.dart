
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/app_data.dart';

class RequestDetailsScreen extends StatefulWidget {
  final String requestId;
  final String requestTitle;
  final String category;
  final String budget;

  final String? remoteDescription;
  final String? remoteCustomerName;
  final String? remoteLocation;

  const RequestDetailsScreen({
    super.key,
    required this.requestId,
    required this.requestTitle,
    required this.category,
    required this.budget,
    this.remoteDescription,
    this.remoteCustomerName,
    this.remoteLocation,
  });

  @override
  State<RequestDetailsScreen> createState() =>
      _RequestDetailsScreenState();
}

class _RequestDetailsScreenState extends State<RequestDetailsScreen> {
  static const navy = Color(0xFF193752);
  static const blue = Color(0xFF2861F0);
  static const bg = Color(0xFFF4F5FB);

  final priceController = TextEditingController();
  final supabase = Supabase.instance.client;

  bool bidSubmitted = false;
  bool isSubmitting = false;
  bool isLoadingPhotos = true;
  bool isLoadingReviews = true;

  List<String> photoUrls = [];
  List<Map<String, dynamic>> customerReviews = [];

  String? customerId;
  double averageRating = 0;

  @override
  void initState() {
    super.initState();
    loadRequestPhotos();
    loadCustomerReviews();
  }

  Future<void> loadCustomerReviews() async {
    try {
      final requestData = await supabase
          .from('service_requests')
          .select('customer_id')
          .eq('id', widget.requestId)
          .maybeSingle();

      if (requestData == null) {
        throw Exception('Request not found.');
      }

      final id = requestData['customer_id'].toString();

      final response = await supabase
          .from('reviews')
          .select('id, reviewer_id, rating, comment, created_at')
          .eq('reviewee_id', id)
          .order('created_at', ascending: false);

      final reviews = List<Map<String, dynamic>>.from(response);

      final reviewerIds = reviews
          .map((review) => review['reviewer_id'].toString())
          .toSet()
          .toList();

      final reviewerNames = <String, String>{};

      if (reviewerIds.isNotEmpty) {
        final profiles = await supabase
            .from('profiles')
            .select('id, full_name')
            .inFilter('id', reviewerIds);

        for (final profile in profiles) {
          reviewerNames[profile['id'].toString()] =
              (profile['full_name'] ?? 'User').toString();
        }
      }

      for (final review in reviews) {
        review['reviewer_name'] =
            reviewerNames[review['reviewer_id'].toString()] ?? 'User';
      }

      double total = 0;

      for (final review in reviews) {
        total += (review['rating'] as num).toDouble();
      }

      if (!mounted) return;

      setState(() {
        customerId = id;
        customerReviews = reviews;
        averageRating =
            reviews.isEmpty ? 0 : total / reviews.length;
        isLoadingReviews = false;
      });
    } catch (error) {
      debugPrint('Could not load customer reviews: $error');

      if (mounted) {
        setState(() {
          isLoadingReviews = false;
        });
      }
    }
  }

  Future<void> loadRequestPhotos() async {
    try {
      final response = await supabase
          .from('service_request_images')
          .select('image_path')
          .eq('request_id', widget.requestId)
          .eq('image_type', 'problem')
          .order('created_at', ascending: true);

      final urls = <String>[];

      for (final image in response) {
        final imagePath = image['image_path'] as String?;

        if (imagePath == null || imagePath.isEmpty) continue;

        try {
          final signedUrl = await supabase.storage
              .from('service-images')
              .createSignedUrl(imagePath, 3600);

          urls.add(signedUrl);
        } catch (error) {
          debugPrint('Could not create image URL: $error');
        }
      }

      if (mounted) {
        setState(() {
          photoUrls = urls;
        });
      }
    } catch (error) {
      debugPrint('Could not load request photos: $error');
    } finally {
      if (mounted) {
        setState(() {
          isLoadingPhotos = false;
        });
      }
    }
  }

  void showCustomerReviews() {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Customer Reviews'),
          content: SizedBox(
            width: double.maxFinite,
            child: customerReviews.isEmpty
                ? const Text('This customer has no reviews yet.')
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: customerReviews.length,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 20),
                    itemBuilder: (context, index) {
                      final review = customerReviews[index];
                      final rating =
                          (review['rating'] as num).toInt();
                      final comment =
                          (review['comment'] ?? '').toString();

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            review['reviewer_name'] ?? 'User',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Row(
                            children: List.generate(
                              5,
                              (i) => Icon(
                                i < rating
                                    ? Icons.star
                                    : Icons.star_border,
                                color: Colors.amber,
                                size: 18,
                              ),
                            ),
                          ),
                          if (comment.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(comment),
                          ],
                        ],
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  Widget customerRatingSection() {
    if (isLoadingReviews) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 10),
        child: Center(
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    if (customerReviews.isEmpty) {
      return const Text(
        'No reviews yet',
        style: TextStyle(
          color: Colors.grey,
          fontSize: 11,
        ),
      );
    }

    return InkWell(
      onTap: showCustomerReviews,
      child: Row(
        children: [
          const Icon(Icons.star, color: Colors.amber, size: 19),
          const SizedBox(width: 4),
          Text(
            averageRating.toStringAsFixed(1),
            style: const TextStyle(
              color: navy,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            '(${customerReviews.length} reviews)',
            style: const TextStyle(
              color: blue,
              fontSize: 11,
              decoration: TextDecoration.underline,
            ),
          ),
        ],
      ),
    );
  }

  void showFullImage(String imageUrl) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.black,
          insetPadding: const EdgeInsets.all(12),
          child: Stack(
            children: [
              InteractiveViewer(
                minScale: 0.5,
                maxScale: 4,
                child: Image.network(
                  imageUrl,
                  fit: BoxFit.contain,
                  width: double.infinity,
                  errorBuilder: (_, _, _) {
                    return const Center(
                      child: Icon(
                        Icons.broken_image_outlined,
                        color: Colors.white,
                        size: 50,
                      ),
                    );
                  },
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: IconButton(
                  onPressed: () => Navigator.pop(dialogContext),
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
  }

  @override
  void dispose() {
    priceController.dispose();
    super.dispose();
  }

  Future<void> submitBid() async {
    if (bidSubmitted || isSubmitting) return;

    final bidAmount = double.tryParse(
      priceController.text.trim(),
    );

    if (bidAmount == null || bidAmount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a valid bid amount.'),
        ),
      );
      return;
    }

    setState(() {
      isSubmitting = true;
    });

    try {
      await supabase.rpc(
        'submit_bid',
        params: {
          'p_request_id': widget.requestId,
          'p_price': bidAmount,
          'p_message': '',
        },
      );

      if (!mounted) return;

      setState(() {
        bidSubmitted = true;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Your bid has been submitted successfully.'),
        ),
      );

      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error.toString().replaceFirst('Exception: ', ''),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          isSubmitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final request = AppData.findRequest(widget.requestId);

    final description = widget.remoteDescription ??
        request?.description ??
        'No description available.';

    final location = widget.remoteLocation ??
        request?.location ??
        'Location details are not available.';

    final customerName = widget.remoteCustomerName ??
        request?.customerName ??
        'Customer';

    final budget = request != null
        ? 'Rs. ${request.budget.toStringAsFixed(0)}'
        : widget.budget;

    final category = widget.category.toUpperCase();

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: navy,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Request Details',
          style: TextStyle(fontSize: 17),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(15),
        children: [
          Row(
            children: [
              Text(
                category,
                style: const TextStyle(
                  color: blue,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              const Text(
                'Open for bids',
                style: TextStyle(
                  color: Colors.teal,
                  fontSize: 10,
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Text(
            widget.requestTitle,
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.bold,
              color: navy,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Request #${widget.requestId}',
            style: const TextStyle(
              fontSize: 10,
              color: Colors.grey,
            ),
          ),
          const Divider(height: 22),
          Row(
            children: [
              const CircleAvatar(
                radius: 17,
                backgroundColor: Color(0xFFE7ECF8),
                child: Icon(Icons.person, color: navy, size: 19),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      customerName,
                      style: const TextStyle(
                        color: navy,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                    const Text(
                      'ServiceLink customer',
                      style: TextStyle(
                        fontSize: 9,
                        color: Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 5),
                    customerRatingSection(),
                  ],
                ),
              ),
              const Icon(
                Icons.verified_user_outlined,
                color: Colors.teal,
                size: 19,
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            'Description',
            style: TextStyle(
              color: navy,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            description,
            style: const TextStyle(
              fontSize: 11,
              color: Colors.black54,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 15),
          const Text(
            'Customer Problem Photos',
            style: TextStyle(
              color: navy,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 8),
          if (isLoadingPhotos)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (photoUrls.isEmpty)
            const Text(
              'No problem photos attached to this request.',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            )
          else
            SizedBox(
              height: 105,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: photoUrls.length,
                separatorBuilder: (_, _) => const SizedBox(width: 9),
                itemBuilder: (context, index) {
                  return GestureDetector(
                    onTap: () => showFullImage(photoUrls[index]),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(9),
                      child: Image.network(
                        photoUrls[index],
                        width: 120,
                        height: 105,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) {
                          return Container(
                            width: 120,
                            color: const Color(0xFFF0F2F7),
                            child: const Icon(
                              Icons.broken_image_outlined,
                            ),
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 15),
          const Text(
            'Approximate Location',
            style: TextStyle(
              color: navy,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            height: 100,
            decoration: BoxDecoration(
              color: const Color(0xFFE1E9F2),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.location_on, color: blue, size: 28),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      location,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: navy,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 13),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Customer budget',
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ),
                Text(
                  budget,
                  style: const TextStyle(
                    color: navy,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 15),
          const Text(
            'Your offer (Rs.)',
            style: TextStyle(
              color: navy,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 7),
          TextField(
            controller: priceController,
            enabled: !bidSubmitted && !isSubmitting,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
            ),
            decoration: InputDecoration(
              hintText: 'Enter your price',
              prefixText: 'Rs. ',
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 13,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 13),
          SizedBox(
            height: 46,
            child: ElevatedButton.icon(
              onPressed: bidSubmitted || isSubmitting
                  ? null
                  : submitBid,
              icon: isSubmitting
                  ? const SizedBox(
                      height: 17,
                      width: 17,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(
                      bidSubmitted ? Icons.check : Icons.send,
                      size: 17,
                    ),
              label: Text(
                isSubmitting
                    ? 'Submitting...'
                    : bidSubmitted
                        ? 'Bid Submitted'
                        : 'Submit Bid',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B99B),
                foregroundColor: Colors.white,
                disabledBackgroundColor: Colors.teal,
                disabledForegroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
        ],
      ),
    );
  }
}
