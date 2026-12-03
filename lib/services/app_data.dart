
import 'package:flutter/foundation.dart';
import '../models/service_request.dart';

class AppData {
  AppData._();

  static final ValueNotifier<List<ServiceRequest>> requests =
      ValueNotifier<List<ServiceRequest>>([]);

  static void addRequest(ServiceRequest request) {
    requests.value = [...requests.value, request];
  }

  static void addBid(String requestId, ServiceBid bid) {
    final request = findRequest(requestId);

    if (request == null || request.status != 'Open') {
      return;
    }

    request.bids.add(bid);

    // Assign a new list to notify listening screens.
    requests.value = [...requests.value];
  }

  static void acceptBid(String requestId, ServiceBid bid) {
    final request = findRequest(requestId);

    if (request == null) return;

    request.selectedProvider = bid.providerName;
    request.acceptedPrice = bid.price;
    request.status = 'Accepted';

    requests.value = [...requests.value];
  }

  static void updateStatus(String requestId, String status) {
    final request = findRequest(requestId);

    if (request == null) return;

    request.status = status;

    requests.value = [...requests.value];
  }

  static ServiceRequest? findRequest(String requestId) {
    for (final request in requests.value) {
      if (request.id == requestId) {
        return request;
      }
    }

    return null;
  }
}
