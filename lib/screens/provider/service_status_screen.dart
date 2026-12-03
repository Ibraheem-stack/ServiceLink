
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ServiceStatusScreen extends StatefulWidget {
  final String requestId;

  const ServiceStatusScreen({
    super.key,
    required this.requestId,
  });

  @override
  State<ServiceStatusScreen> createState() =>
      _ServiceStatusScreenState();
}

class _ServiceStatusScreenState extends State<ServiceStatusScreen> {
  static const navy = Color(0xFF193752);
  static const blue = Color(0xFF2861F0);
  static const bg = Color(0xFFF4F5FB);

  final supabase = Supabase.instance.client;
  final ImagePicker imagePicker = ImagePicker();

  final TextEditingController reviewController =
      TextEditingController();

  final statuses = [
    'Accepted',
    'On the Way',
    'In Progress',
    'Completed',
  ];

  final descriptions = [
    'Request has been accepted',
    'Provider is travelling to customer',
    'Service work has started',
    'Service has been completed',
  ];

  Map<String, dynamic>? request;
  List<Map<String, dynamic>> updates = [];

  Map<String, dynamic>? myReview;

  final List<XFile> selectedImages = [];
  final List<Uint8List> selectedImageBytes = [];

  int selectedStatus = 0;
  int selectedRating = 5;

  bool isLoading = true;
  bool isSaving = false;
  bool isSubmittingReview = false;

  String? errorMessage;
  String? reviewError;

  @override
  void initState() {
    super.initState();
    loadJob();
  }

  @override
  void dispose() {
    reviewController.dispose();
    super.dispose();
  }

  int statusIndex(String status) {
    switch (status) {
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

  String databaseStatus(int index) {
    switch (index) {
      case 1:
        return 'on_the_way';
      case 2:
        return 'in_progress';
      case 3:
        return 'completed';
      default:
        return 'accepted';
    }
  }

  Future<void> loadJob() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final requestResult = await supabase
          .from('service_requests')
          .select()
          .eq('id', widget.requestId)
          .single();

      final bidResult = await supabase
          .from('bids')
          .select('price, provider_id')
          .eq('request_id', widget.requestId)
          .eq('status', 'accepted')
          .single();

      final customerResult = await supabase
          .from('profiles')
          .select('full_name')
          .eq('id', requestResult['customer_id'])
          .maybeSingle();

      final updateResult = await supabase
          .from('service_updates')
          .select()
          .eq('request_id', widget.requestId)
          .order('created_at', ascending: true);

      final currentUserId = supabase.auth.currentUser?.id;

      if (bidResult['provider_id'] != currentUserId) {
        throw Exception(
          'You are not the accepted provider for this job.',
        );
      }

      Map<String, dynamic>? loadedReview;

      if (currentUserId != null) {
        final reviewResult = await supabase
            .from('reviews')
            .select('rating, comment, created_at')
            .eq('request_id', widget.requestId)
            .eq('reviewer_id', currentUserId)
            .maybeSingle();

        if (reviewResult != null) {
          loadedReview = Map<String, dynamic>.from(reviewResult);
        }
      }

      final loadedRequest =
          Map<String, dynamic>.from(requestResult);

      loadedRequest['accepted_price'] = bidResult['price'];
      loadedRequest['customer_name'] =
          customerResult?['full_name'] ?? 'Customer';

      final loadedUpdates =
          List<Map<String, dynamic>>.from(updateResult);

      final currentIndex = statusIndex(
        loadedRequest['status']?.toString() ?? 'accepted',
      );

      if (!mounted) return;

      setState(() {
        request = loadedRequest;
        updates = loadedUpdates;
        myReview = loadedReview;
        selectedStatus = currentIndex;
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

  Future<void> chooseImageSource() async {
    if (isSaving) return;

    if (selectedImages.length >= 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You can upload a maximum of 3 photos.'),
        ),
      );
      return;
    }

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Take a Photo'),
                onTap: () {
                  Navigator.pop(context, ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Choose from Gallery'),
                onTap: () {
                  Navigator.pop(context, ImageSource.gallery);
                },
              ),
            ],
          ),
        );
      },
    );

    if (source == null || !mounted) return;

    try {
      if (source == ImageSource.camera) {
        final image = await imagePicker.pickImage(
          source: ImageSource.camera,
          imageQuality: 80,
          maxWidth: 1600,
        );

        if (image != null) {
          await addSelectedImage(image);
        }
      } else {
        final remaining = 3 - selectedImages.length;

        final images = await imagePicker.pickMultiImage(
          imageQuality: 80,
          maxWidth: 1600,
          limit: remaining,
        );

        for (final image in images.take(remaining)) {
          await addSelectedImage(image);
        }
      }
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not select image: $error'),
        ),
      );
    }
  }

  Future<void> addSelectedImage(XFile image) async {
    final bytes = await image.readAsBytes();

    if (!mounted) return;

    setState(() {
      selectedImages.add(image);
      selectedImageBytes.add(bytes);
    });
  }

  void removeSelectedImage(int index) {
    setState(() {
      selectedImages.removeAt(index);
      selectedImageBytes.removeAt(index);
    });
  }

  Future<void> uploadCompletionImages() async {
    final userId = supabase.auth.currentUser?.id;

    if (userId == null) {
      throw Exception('Please log in again.');
    }

    for (int i = 0; i < selectedImages.length; i++) {
      final image = selectedImages[i];
      final bytes = selectedImageBytes[i];

      final extension = image.name.contains('.')
          ? image.name.split('.').last.toLowerCase()
          : 'jpg';

      final fileName =
          'completion_${DateTime.now().microsecondsSinceEpoch}_$i.$extension';

      final imagePath = '${widget.requestId}/$userId/$fileName';

      final contentType = image.mimeType ??
          (extension == 'png'
              ? 'image/png'
              : extension == 'webp'
                  ? 'image/webp'
                  : 'image/jpeg');

      await supabase.storage
          .from('service-images')
          .uploadBinary(
            imagePath,
            bytes,
            fileOptions: FileOptions(
              contentType: contentType,
              upsert: false,
            ),
          );

      await supabase.from('service_request_images').insert({
        'request_id': widget.requestId,
        'uploaded_by': userId,
        'image_path': imagePath,
        'image_type': 'completion',
      });
    }
  }

  Future<void> saveStatus() async {
    if (request == null || isSaving) return;

    final currentStatus = statusIndex(
      request!['status']?.toString() ?? 'accepted',
    );

    if (selectedStatus != currentStatus + 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select the next progress step.'),
        ),
      );
      return;
    }

    if (selectedStatus == 3 && selectedImages.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Please add at least one completion photo before completing the service.',
          ),
        ),
      );
      return;
    }

    setState(() => isSaving = true);

    try {
      if (selectedStatus == 3) {
        await uploadCompletionImages();
      }

      await supabase.rpc(
        'update_service_status',
        params: {
          'p_request_id': widget.requestId,
          'p_status': databaseStatus(selectedStatus),
          'p_note': descriptions[selectedStatus],
        },
      );

      if (!mounted) return;

      setState(() {
        selectedImages.clear();
        selectedImageBytes.clear();
      });

      await loadJob();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Status updated: ${statuses[selectedStatus]}',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not update status: $error'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => isSaving = false);
      }
    }
  }

  // PROVIDER REVIEW OF CUSTOMER

  Future<void> submitCustomerReview() async {
    if (isSubmittingReview || request == null || myReview != null) {
      return;
    }

    final userId = supabase.auth.currentUser?.id;
    final customerId = request!['customer_id']?.toString();

    if (userId == null || customerId == null) {
      setState(() {
        reviewError = 'Could not identify the customer or provider.';
      });
      return;
    }

    if (userId == customerId) {
      setState(() {
        reviewError = 'You cannot review your own account.';
      });
      return;
    }

    final comment = reviewController.text.trim();

    if (comment.length > 1000) {
      setState(() {
        reviewError = 'Your review must be 1000 characters or less.';
      });
      return;
    }

    setState(() {
      isSubmittingReview = true;
      reviewError = null;
    });

    try {
      await supabase.from('reviews').insert({
        'request_id': widget.requestId,
        'reviewer_id': userId,
        'reviewee_id': customerId,
        'rating': selectedRating,
        'comment': comment.isEmpty ? null : comment,
      });

      if (!mounted) return;

      setState(() {
        myReview = {
          'rating': selectedRating,
          'comment': comment.isEmpty ? null : comment,
          'created_at': DateTime.now().toIso8601String(),
        };
        reviewController.clear();
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Your review has been published!'),
        ),
      );
    } catch (error) {
      if (!mounted) return;

      setState(() {
        reviewError = 'Could not submit review: $error';
      });
    } finally {
      if (mounted) {
        setState(() => isSubmittingReview = false);
      }
    }
  }

  Widget customerReviewSection() {
    final review = myReview;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Review Customer',
            style: TextStyle(
              color: navy,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Share your experience working with this customer.',
            style: TextStyle(
              color: Colors.grey,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 14),

          if (review != null) ...[
            const Row(
              children: [
                Icon(
                  Icons.check_circle,
                  color: Colors.teal,
                  size: 19,
                ),
                SizedBox(width: 7),
                Text(
                  'Your review is published',
                  style: TextStyle(
                    color: Colors.teal,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: List.generate(
                5,
                (index) => Icon(
                  index < ((review['rating'] as num?)?.toInt() ?? 0)
                      ? Icons.star
                      : Icons.star_border,
                  color: Colors.amber,
                  size: 25,
                ),
              ),
            ),
            if ((review['comment'] ?? '').toString().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                review['comment'].toString(),
                style: const TextStyle(
                  color: Colors.black87,
                  fontSize: 12,
                ),
              ),
            ],
          ] else ...[
            const Text(
              'Your Rating',
              style: TextStyle(
                color: navy,
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: List.generate(
                5,
                (index) => IconButton(
                  onPressed: isSubmittingReview
                      ? null
                      : () {
                          setState(() {
                            selectedRating = index + 1;
                          });
                        },
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 38,
                    minHeight: 38,
                  ),
                  icon: Icon(
                    index < selectedRating
                        ? Icons.star
                        : Icons.star_border,
                    color: Colors.amber,
                    size: 30,
                  ),
                ),
              ),
            ),
            Text(
              '$selectedRating out of 5 stars',
              style: const TextStyle(
                color: Colors.grey,
                fontSize: 10,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reviewController,
              enabled: !isSubmittingReview,
              maxLines: 4,
              maxLength: 1000,
              decoration: InputDecoration(
                hintText: 'Write your experience (optional)...',
                hintStyle: const TextStyle(fontSize: 11),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                contentPadding: const EdgeInsets.all(12),
              ),
            ),
            if (reviewError != null) ...[
              const SizedBox(height: 6),
              Text(
                reviewError!,
                style: const TextStyle(
                  color: Colors.red,
                  fontSize: 11,
                ),
              ),
            ],
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: ElevatedButton(
                onPressed: isSubmittingReview
                    ? null
                    : submitCustomerReview,
                style: ElevatedButton.styleFrom(
                  backgroundColor: blue,
                  foregroundColor: Colors.white,
                ),
                child: isSubmittingReview
                    ? const SizedBox(
                        height: 19,
                        width: 19,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Text('Publish Review'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget completionPhotoSection() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Completion Photos',
            style: TextStyle(
              color: navy,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Add photos of your completed work. At least one photo is required.',
            style: TextStyle(
              color: Colors.grey,
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 12),
          if (selectedImageBytes.isNotEmpty)
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: List.generate(
                selectedImageBytes.length,
                (index) {
                  return Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.memory(
                          selectedImageBytes[index],
                          width: 88,
                          height: 88,
                          fit: BoxFit.cover,
                        ),
                      ),
                      Positioned(
                        top: 3,
                        right: 3,
                        child: GestureDetector(
                          onTap: isSaving
                              ? null
                              : () => removeSelectedImage(index),
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: const BoxDecoration(
                              color: Colors.black54,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close,
                              color: Colors.white,
                              size: 15,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: isSaving ? null : chooseImageSource,
            icon: const Icon(Icons.add_a_photo_outlined),
            label: Text(
              selectedImages.length >= 3
                  ? 'Maximum 3 Photos Selected'
                  : 'Camera or Gallery (${selectedImages.length}/3)',
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: blue,
              minimumSize: const Size(double.infinity, 42),
            ),
          ),
        ],
      ),
    );
  }

  Widget statusOption(int index, int currentStatus) {
    final selected = selectedStatus == index;
    final completed = currentStatus > index;

    return InkWell(
      onTap: index <= currentStatus || index > currentStatus + 1
          ? null
          : () {
              setState(() {
                selectedStatus = index;
              });
            },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        margin: const EdgeInsets.only(bottom: 9),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFE9F0FF) : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? blue : const Color(0xFFE6E8EE),
          ),
        ),
        child: Row(
          children: [
            Icon(
              completed
                  ? Icons.check_circle
                  : selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
              color: completed
                  ? Colors.teal
                  : selected
                      ? blue
                      : Colors.grey,
              size: 19,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    statuses[index],
                    style: const TextStyle(
                      color: navy,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    descriptions[index],
                    style: const TextStyle(
                      color: Colors.grey,
                      fontSize: 9,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              const Icon(Icons.check, color: blue, size: 17),
          ],
        ),
      ),
    );
  }

  Widget progressStep(int index, int currentStatus) {
    final completed = currentStatus >= index;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Icon(
            completed ? Icons.check_circle : Icons.circle_outlined,
            color: completed ? Colors.teal : Colors.grey.shade400,
            size: 17,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              statuses[index],
              style: TextStyle(
                fontSize: 10,
                color: completed ? navy : Colors.grey,
                fontWeight:
                    completed ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ),
          if (currentStatus == index)
            const Text(
              'Current',
              style: TextStyle(fontSize: 9, color: blue),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Update Status')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (errorMessage != null || request == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Update Status')),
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
                  onPressed: loadJob,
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

    final budget =
        (request!['accepted_price'] as num?)?.toDouble() ?? 0;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: navy,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Update Status',
          style: TextStyle(fontSize: 17),
        ),
        actions: [
          IconButton(
            onPressed: loadJob,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(15),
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
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        request!['title']?.toString() ??
                            'Service Request',
                        style: const TextStyle(
                          color: navy,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    Text(
                      'Rs. ${budget.toStringAsFixed(0)}',
                      style: const TextStyle(
                        color: Colors.teal,
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 13),
                Row(
                  children: [
                    const CircleAvatar(
                      radius: 17,
                      backgroundColor: Color(0xFFE9EEF9),
                      child: Icon(Icons.person, color: navy, size: 19),
                    ),
                    const SizedBox(width: 9),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          request!['customer_name'].toString(),
                          style: const TextStyle(
                            color: navy,
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                          ),
                        ),
                        const Text(
                          'Customer',
                          style: TextStyle(
                            color: Colors.grey,
                            fontSize: 9,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                const Row(
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 13,
                      color: Colors.grey,
                    ),
                    SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        'Customer location is shared after bid acceptance',
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.grey,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 17),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Service progress',
                  style: TextStyle(
                    color: navy,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 16),
                ...List.generate(
                  4,
                  (index) => progressStep(index, currentStatus),
                ),
                if (updates.isNotEmpty) ...[
                  const Divider(),
                  const Text(
                    'Update history',
                    style: TextStyle(
                      color: navy,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...updates.map((update) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        '${update['status']} — ${update['note'] ?? ''}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.black54,
                        ),
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
          const SizedBox(height: 17),
          const Text(
            'Update Status',
            style: TextStyle(
              color: navy,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 10),
          ...List.generate(
            4,
            (index) => statusOption(index, currentStatus),
          ),

          if (selectedStatus == 3 && currentStatus < 3) ...[
            const SizedBox(height: 8),
            completionPhotoSection(),
          ],

          if (currentStatus == 3) ...[
            const SizedBox(height: 17),
            customerReviewSection(),
          ],

          const SizedBox(height: 17),
          SizedBox(
            height: 46,
            child: ElevatedButton(
              onPressed: selectedStatus == currentStatus + 1 &&
                      !isSaving &&
                      currentStatus < 3
                  ? saveStatus
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: blue,
                foregroundColor: Colors.white,
              ),
              child: isSaving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Text('Save Status Update'),
            ),
          ),
        ],
      ),
    );
  }
}
