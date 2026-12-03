
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ProfileScreen extends StatefulWidget {
  final bool isProvider;

  const ProfileScreen({
    super.key,
    required this.isProvider,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const navy = Color(0xFF193752);
  static const blue = Color(0xFF3478A8);
  static const background = Color(0xFFF5F7FA);

  final supabase = Supabase.instance.client;
  final nameController = TextEditingController();

  bool isLoading = true;
  bool isSaving = false;
  bool isLoadingReviews = true;

  String email = '';
  String role = '';
  String createdAt = '';

  List<Map<String, dynamic>> reviews = [];

  double averageRating = 0;
  int totalReviews = 0;

  @override
  void initState() {
    super.initState();
    loadProfile();
  }

  @override
  void dispose() {
    nameController.dispose();
    super.dispose();
  }

  Future<void> loadProfile() async {
    final user = supabase.auth.currentUser;

    if (user == null) {
      setState(() => isLoading = false);
      return;
    }

    try {
      final data = await supabase
          .from('profiles')
          .select('full_name, role, created_at')
          .eq('id', user.id)
          .single();

      if (!mounted) return;

      nameController.text = data['full_name'] ?? '';
      email = user.email ?? '';
      role = data['role'] ?? '';
      createdAt = data['created_at'] ?? '';

      setState(() => isLoading = false);

      await loadReviews();
    } catch (error) {
      if (!mounted) return;

      setState(() => isLoading = false);
      showMessage('Could not load profile: $error');
    }
  }

  Future<void> loadReviews() async {
    final user = supabase.auth.currentUser;

    if (user == null) {
      setState(() => isLoadingReviews = false);
      return;
    }

    setState(() => isLoadingReviews = true);

    try {
      final result = await supabase
          .from('reviews')
          .select(
            'id, reviewer_id, rating, comment, created_at',
          )
          .eq('reviewee_id', user.id)
          .order('created_at', ascending: false);

      final loadedReviews =
          List<Map<String, dynamic>>.from(result);

      final reviewerIds = loadedReviews
          .map((review) => review['reviewer_id'].toString())
          .toSet()
          .toList();

      Map<String, String> reviewerNames = {};

      if (reviewerIds.isNotEmpty) {
        final profiles = await supabase
            .from('profiles')
            .select('id, full_name')
            .inFilter('id', reviewerIds);

        for (final profile in profiles) {
          reviewerNames[profile['id'].toString()] =
              profile['full_name']?.toString() ?? 'User';
        }
      }

      double totalRating = 0;

      for (final review in loadedReviews) {
        final rating = (review['rating'] as num).toDouble();
        totalRating += rating;

        final reviewerId = review['reviewer_id'].toString();

        review['reviewer_name'] =
            reviewerNames[reviewerId] ?? 'User';
      }

      if (!mounted) return;

      setState(() {
        reviews = loadedReviews;
        totalReviews = loadedReviews.length;
        averageRating = totalReviews == 0
            ? 0
            : totalRating / totalReviews;
        isLoadingReviews = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() => isLoadingReviews = false);
      showMessage('Could not load reviews: $error');
    }
  }

  Future<void> saveProfile() async {
    final user = supabase.auth.currentUser;
    final name = nameController.text.trim();

    if (user == null) {
      showMessage('Please log in again.');
      return;
    }

    if (name.isEmpty) {
      showMessage('Please enter your name.');
      return;
    }

    setState(() => isSaving = true);

    try {
      await supabase
          .from('profiles')
          .update({'full_name': name})
          .eq('id', user.id);

      if (!mounted) return;

      setState(() => isSaving = false);
      showMessage('Profile updated successfully.');
    } catch (error) {
      if (!mounted) return;

      setState(() => isSaving = false);
      showMessage('Could not update profile: $error');
    }
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  String get initials {
    final name = nameController.text.trim();

    if (name.isEmpty) return 'U';

    final parts = name.split(' ');

    if (parts.length == 1) {
      return parts.first[0].toUpperCase();
    }

    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  String formatDate(dynamic value) {
    if (value == null) return '';

    final date = DateTime.tryParse(value.toString());

    if (date == null) return '';

    return '${date.day}/${date.month}/${date.year}';
  }

  Widget ratingStars(double rating, {double size = 20}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (index) {
        final filled = rating >= index + 1;
        final half = !filled && rating > index;

        return Icon(
          filled
              ? Icons.star
              : half
                  ? Icons.star_half
                  : Icons.star_border,
          color: Colors.amber,
          size: size,
        );
      }),
    );
  }

  Widget reviewsSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Reviews & Ratings',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: navy,
            ),
          ),
          const SizedBox(height: 16),

          if (isLoadingReviews)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(15),
                child: CircularProgressIndicator(),
              ),
            )
          else ...[
            Row(
              children: [
                Text(
                  averageRating.toStringAsFixed(1),
                  style: const TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.bold,
                    color: navy,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ratingStars(averageRating, size: 22),
                      const SizedBox(height: 4),
                      Text(
                        '$totalReviews ${totalReviews == 1 ? 'review' : 'reviews'}',
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: loadReviews,
                  tooltip: 'Refresh reviews',
                  icon: const Icon(
                    Icons.refresh,
                    color: blue,
                  ),
                ),
              ],
            ),

            const Divider(height: 25),

            if (reviews.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 15),
                child: Center(
                  child: Column(
                    children: [
                      Icon(
                        Icons.rate_review_outlined,
                        size: 38,
                        color: Colors.grey,
                      ),
                      SizedBox(height: 10),
                      Text(
                        'No reviews yet',
                        style: TextStyle(
                          color: Colors.black54,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Reviews from other users will appear here.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.grey,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              ...reviews.map((review) {
                final rating =
                    (review['rating'] as num).toDouble();

                final comment =
                    review['comment']?.toString() ?? '';

                return Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: background,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const CircleAvatar(
                            radius: 17,
                            backgroundColor: Color(0xFFE3EAF3),
                            child: Icon(
                              Icons.person,
                              color: navy,
                              size: 19,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Text(
                                  review['reviewer_name']?.toString() ??
                                      'User',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: navy,
                                    fontSize: 12,
                                  ),
                                ),
                                Text(
                                  formatDate(review['created_at']),
                                  style: const TextStyle(
                                    color: Colors.grey,
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 9),
                      ratingStars(rating, size: 19),
                      if (comment.isNotEmpty) ...[
                        const SizedBox(height: 9),
                        Text(
                          comment,
                          style: const TextStyle(
                            color: Colors.black87,
                            fontSize: 12,
                            height: 1.4,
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
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        title: const Text(
          'My Profile',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: navy,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const SizedBox(height: 15),

                  CircleAvatar(
                    radius: 48,
                    backgroundColor: navy,
                    child: Text(
                      initials,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 30,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  Text(
                    nameController.text.isEmpty
                        ? 'Your Name'
                        : nameController.text,
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                      color: navy,
                    ),
                  ),

                  const SizedBox(height: 5),

                  Text(
                    widget.isProvider
                        ? 'Service Provider'
                        : 'Customer',
                    style: const TextStyle(
                      color: blue,
                      fontSize: 14,
                    ),
                  ),

                  const SizedBox(height: 28),

                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Personal Information',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: navy,
                          ),
                        ),

                        const SizedBox(height: 20),

                        const Text(
                          'Full Name',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                          ),
                        ),

                        const SizedBox(height: 8),

                        TextField(
                          controller: nameController,
                          decoration: InputDecoration(
                            prefixIcon:
                                const Icon(Icons.person_outline),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),

                        const SizedBox(height: 18),

                        const Text(
                          'Email Address',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                          ),
                        ),

                        const SizedBox(height: 8),

                        TextFormField(
                          initialValue: email,
                          readOnly: true,
                          decoration: InputDecoration(
                            prefixIcon:
                                const Icon(Icons.email_outlined),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            filled: true,
                            fillColor: background,
                          ),
                        ),

                        const SizedBox(height: 18),

                        const Text(
                          'Account Type',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                          ),
                        ),

                        const SizedBox(height: 8),

                        TextFormField(
                          initialValue: role.isEmpty
                              ? (widget.isProvider
                                  ? 'provider'
                                  : 'customer')
                              : role,
                          readOnly: true,
                          decoration: InputDecoration(
                            prefixIcon:
                                const Icon(Icons.badge_outlined),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            filled: true,
                            fillColor: background,
                          ),
                        ),

                        const SizedBox(height: 18),

                        const Text(
                          'Member Since',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                          ),
                        ),

                        const SizedBox(height: 8),

                        Text(
                          createdAt.isEmpty
                              ? 'Not available'
                              : createdAt.substring(0, 10),
                          style: const TextStyle(
                            color: Colors.black54,
                          ),
                        ),

                        const SizedBox(height: 25),

                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton(
                            onPressed:
                                isSaving ? null : saveProfile,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: navy,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: isSaving
                                ? const CircularProgressIndicator(
                                    color: Colors.white,
                                  )
                                : const Text(
                                    'Save Changes',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  reviewsSection(),
                ],
              ),
            ),
    );
  }
}
