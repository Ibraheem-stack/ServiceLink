
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ReceivedBidsScreen extends StatefulWidget {
  final String requestId;

  const ReceivedBidsScreen({
    super.key,
    required this.requestId,
  });

  @override
  State<ReceivedBidsScreen> createState() =>
      _ReceivedBidsScreenState();
}

class _ReceivedBidsScreenState extends State<ReceivedBidsScreen> {
  static const navy = Color(0xFF193752);
  static const blue = Color(0xFF2861F0);
  static const background = Color(0xFFF4F5FB);

  final supabase = Supabase.instance.client;

  Map<String, dynamic>? request;
  List<Map<String, dynamic>> bids = [];
  Map<String, List<Map<String, dynamic>>> providerReviews = {};
  Map<String, double> providerRatings = {};

  bool isLoading = true;
  bool isAccepting = false;
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    loadRequestAndBids();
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

  Future<void> loadRequestAndBids() async {
    if (mounted) {
      setState(() {
        isLoading = true;
        errorMessage = null;
      });
    }

    try {
      final requestData = await supabase
          .from('service_requests')
          .select()
          .eq('id', widget.requestId)
          .maybeSingle();

      if (requestData == null) {
        throw Exception('Service request not found.');
      }

      final bidData = await supabase
          .from('bids')
          .select()
          .eq('request_id', widget.requestId)
          .order('created_at', ascending: false);

      final loadedBids = List<Map<String, dynamic>>.from(bidData);

      final providerIds = loadedBids
          .map((bid) => bid['provider_id'].toString())
          .toSet()
          .toList();

      final providerNames = <String, String>{};

      if (providerIds.isNotEmpty) {
        final profiles = await supabase
            .from('profiles')
            .select('id, full_name')
            .inFilter('id', providerIds);

        for (final profile in profiles) {
          providerNames[profile['id'].toString()] =
              (profile['full_name'] ?? 'Service Provider').toString();
        }
      }

      for (final bid in loadedBids) {
        bid['provider_name'] =
            providerNames[bid['provider_id'].toString()] ??
                'Service Provider';
      }

      final reviewsByProvider =
          <String, List<Map<String, dynamic>>>{};
      final ratingsByProvider = <String, double>{};

      if (providerIds.isNotEmpty) {
        final reviewData = await supabase
            .from('reviews')
            .select('id, reviewer_id, reviewee_id, rating, comment, created_at')
            .inFilter('reviewee_id', providerIds)
            .order('created_at', ascending: false);

        final loadedReviews =
            List<Map<String, dynamic>>.from(reviewData);

        final reviewerIds = loadedReviews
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

        for (final review in loadedReviews) {
          final providerId = review['reviewee_id'].toString();

          review['reviewer_name'] =
              reviewerNames[review['reviewer_id'].toString()] ?? 'User';

          reviewsByProvider.putIfAbsent(
            providerId,
            () => [],
          ).add(review);
        }

        for (final providerId in providerIds) {
          final reviews = reviewsByProvider[providerId] ?? [];

          if (reviews.isEmpty) {
            ratingsByProvider[providerId] = 0;
          } else {
            final total = reviews.fold<double>(
              0,
              (sum, review) =>
                  sum + (review['rating'] as num).toDouble(),
            );

            ratingsByProvider[providerId] =
                total / reviews.length;
          }
        }
      }

      if (!mounted) return;

      setState(() {
        request = Map<String, dynamic>.from(requestData);
        bids = loadedBids;
        providerReviews = reviewsByProvider;
        providerRatings = ratingsByProvider;
        isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        errorMessage =
            error.toString().replaceFirst('Exception: ', '');
        isLoading = false;
      });
    }
  }

  void showProviderReviews(String providerId, String providerName) {
    final reviews = providerReviews[providerId] ?? [];

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text('$providerName - Reviews'),
          content: SizedBox(
            width: double.maxFinite,
            child: reviews.isEmpty
                ? const Text('This provider has no reviews yet.')
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: reviews.length,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 20),
                    itemBuilder: (context, index) {
                      final review = reviews[index];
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

  Widget providerRatingSection(String providerId) {
    final reviews = providerReviews[providerId] ?? [];

    if (reviews.isEmpty) {
      return const Text(
        'No reviews yet',
        style: TextStyle(
          color: Colors.grey,
          fontSize: 11,
        ),
      );
    }

    final rating = providerRatings[providerId] ?? 0;

    return InkWell(
      onTap: () {
        final bid = bids.firstWhere(
          (item) => item['provider_id'].toString() == providerId,
        );

        showProviderReviews(
          providerId,
          (bid['provider_name'] ?? 'Service Provider').toString(),
        );
      },
      child: Row(
        children: [
          const Icon(Icons.star, color: Colors.amber, size: 18),
          const SizedBox(width: 4),
          Text(
            rating.toStringAsFixed(1),
            style: const TextStyle(
              color: navy,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            '(${reviews.length} reviews)',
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

  Future<void> acceptBid(Map<String, dynamic> bid) async {
    if (isAccepting) return;

    final shouldAccept = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Accept Bid'),
        content: Text(
          'Do you want to accept this provider\'s offer for Rs. ${bid['price']}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Accept'),
          ),
        ],
      ),
    );

    if (shouldAccept != true || !mounted) return;

    setState(() {
      isAccepting = true;
    });

    try {
      await supabase.rpc(
        'accept_bid',
        params: {
          'p_bid_id': bid['id'],
        },
      );

      await loadRequestAndBids();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bid accepted successfully.'),
        ),
      );
    } on PostgrestException catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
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
          isAccepting = false;
        });
      }
    }
  }

  Widget bidCard(Map<String, dynamic> bid, bool requestAccepted) {
    final bidStatus = (bid['status'] ?? 'pending').toString();
    final isThisAccepted = bidStatus == 'accepted';
    final isRejected = bidStatus == 'rejected';
    final providerId = bid['provider_id'].toString();

    return Container(
      margin: const EdgeInsets.only(bottom: 13),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: const Color(0xFFE8EAF0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CircleAvatar(
                radius: 22,
                backgroundColor: Color(0xFFE9EEF9),
                child: Icon(Icons.person, color: navy),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bid['provider_name'] ?? 'Service Provider',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: navy,
                      ),
                    ),
                    const Text(
                      'Service provider',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 5),
                    providerRatingSection(providerId),
                  ],
                ),
              ),
              Text(
                'Rs. ${(bid['price'] as num).toStringAsFixed(0)}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: navy,
                  fontSize: 15,
                ),
              ),
            ],
          ),
          if ((bid['message'] ?? '').toString().trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                bid['message'].toString(),
                style: const TextStyle(
                  color: Colors.black54,
                  fontSize: 12,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (isThisAccepted)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: const Color(0xFFE2F7EF),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'This bid has been accepted.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFF16865B),
                  fontWeight: FontWeight.bold,
                ),
              ),
            )
          else if (isRejected)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: const Color(0xFFF2F2F2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'This bid was not selected.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.black54,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          else
            SizedBox(
              width: double.infinity,
              height: 40,
              child: ElevatedButton(
                onPressed: requestAccepted || isAccepting
                    ? null
                    : () => acceptBid(bid),
                style: ElevatedButton.styleFrom(
                  backgroundColor: blue,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Colors.grey.shade400,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: isAccepting
                    ? const SizedBox(
                        height: 19,
                        width: 19,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Text('Accept Bid'),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = (request?['status'] ?? 'open').toString();
    final isAccepted = status != 'open';

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: navy,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Received Bids',
          style: TextStyle(fontSize: 17),
        ),
        actions: [
          IconButton(
            onPressed: isLoading ? null : loadRequestAndBids,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: Colors.red,
                          size: 40,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          errorMessage!,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 15),
                        ElevatedButton(
                          onPressed: loadRequestAndBids,
                          child: const Text('Try Again'),
                        ),
                      ],
                    ),
                  ),
                )
              : request == null
                  ? const Center(child: Text('Request not found.'))
                  : ListView(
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
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      request!['title'] ?? 'Service Request',
                                      style: const TextStyle(
                                        color: navy,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    getStatusText(status),
                                    style: TextStyle(
                                      color: isAccepted ? blue : Colors.green,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 7),
                              Text(
                                '${request!['category'] ?? ''} • ${request!['location'] ?? ''}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                'Budget: Rs. ${(request!['budget'] as num).toStringAsFixed(0)}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          '${bids.length} ${bids.length == 1 ? 'bid' : 'bids'} received',
                          style: const TextStyle(
                            color: navy,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (bids.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Column(
                              children: [
                                Icon(
                                  Icons.hourglass_empty,
                                  size: 35,
                                  color: blue,
                                ),
                                SizedBox(height: 10),
                                Text(
                                  'No bids received yet',
                                  style: TextStyle(
                                    color: navy,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                SizedBox(height: 5),
                                Text(
                                  'Provider bids will appear here when submitted.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.grey,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          ...bids.map(
                            (bid) => bidCard(bid, isAccepted),
                          ),
                        if (isAccepted)
                          Container(
                            margin: const EdgeInsets.only(top: 8),
                            padding: const EdgeInsets.all(13),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE6F7F2),
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: const Text(
                              'Your request has been accepted by a provider. You can view its current status above.',
                              style: TextStyle(
                                color: Color(0xFF087D62),
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                      ],
                    ),
    );
  }
}
