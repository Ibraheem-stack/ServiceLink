
class ServiceRequest {
  final String id;
  final String customerName;
  final String title;
  final String category;
  final String description;
  final double budget;
  final String location;

  String status;
  String? selectedProvider;
  double? acceptedPrice;

  final List<ServiceBid> bids;

  ServiceRequest({
    required this.id,
    required this.customerName,
    required this.title,
    required this.category,
    required this.description,
    required this.budget,
    required this.location,
    this.status = 'Open',
    this.selectedProvider,
    this.acceptedPrice,
    List<ServiceBid>? bids,
  }) : bids = bids ?? [];
}

class ServiceBid {
  final String providerName;
  final double price;

  ServiceBid({
    required this.providerName,
    required this.price,
  });
}
