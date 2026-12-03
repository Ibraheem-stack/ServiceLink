
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/service_request.dart';
import '../../services/app_data.dart';
import 'received_bids_screen.dart';
import 'select_location_screen.dart';

class CreateRequestScreen extends StatefulWidget {
  const CreateRequestScreen({super.key});

  @override
  State<CreateRequestScreen> createState() =>
      _CreateRequestScreenState();
}

class _CreateRequestScreenState extends State<CreateRequestScreen> {
  static const navy = Color(0xFF193752);
  static const blue = Color(0xFF2861F0);
  static const background = Color(0xFFF4F5FB);

  final descriptionController = TextEditingController();
  final budgetController = TextEditingController(text: '3000');

  final supabase = Supabase.instance.client;
  final ImagePicker imagePicker = ImagePicker();

  final List<XFile> selectedImages = [];
  final List<Uint8List> selectedImageBytes = [];

  String serviceType = 'Plumbing';
  DateTime? preferredDate;
  SelectedServiceLocation? selectedLocation;

  bool isSubmitting = false;

  // Show Camera and Gallery choices.
  Future<void> chooseImageSource() async {
    if (selectedImages.length >= 3) {
      showMessage('You can attach up to 3 photos.');
      return;
    }

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Add Problem Photos',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: navy,
                  ),
                ),
                const SizedBox(height: 15),
                ListTile(
                  leading: const Icon(
                    Icons.camera_alt_outlined,
                    color: blue,
                  ),
                  title: const Text('Capture with Camera'),
                  onTap: () {
                    Navigator.pop(context, ImageSource.camera);
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.photo_library_outlined,
                    color: blue,
                  ),
                  title: const Text('Choose from Gallery'),
                  onTap: () {
                    Navigator.pop(context, ImageSource.gallery);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted || source == null) return;

    if (source == ImageSource.camera) {
      await captureImage();
    } else {
      await pickGalleryImages();
    }
  }

  // Capture one photo using the camera.
  Future<void> captureImage() async {
    try {
      final remaining = 3 - selectedImages.length;

      if (remaining <= 0) {
        showMessage('You can attach up to 3 photos.');
        return;
      }

      final image = await imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 80,
        maxWidth: 1600,
      );

      if (!mounted || image == null) return;

      final bytes = await image.readAsBytes();

      if (!mounted) return;

      setState(() {
        selectedImages.add(image);
        selectedImageBytes.add(bytes);
      });
    } catch (error) {
      showMessage('Could not capture photo: $error');
    }
  }

  // Select multiple photos from the gallery.
  Future<void> pickGalleryImages() async {
    try {
      final remaining = 3 - selectedImages.length;

      if (remaining <= 0) {
        showMessage('You can attach up to 3 photos.');
        return;
      }

      final images = await imagePicker.pickMultiImage(
        imageQuality: 80,
        maxWidth: 1600,
      );

      if (!mounted || images.isEmpty) return;

      final imagesToAdd = images.take(remaining).toList();
      final List<Uint8List> bytesToAdd = [];

      for (final image in imagesToAdd) {
        bytesToAdd.add(await image.readAsBytes());
      }

      if (!mounted) return;

      setState(() {
        selectedImages.addAll(imagesToAdd);
        selectedImageBytes.addAll(bytesToAdd);
      });

      if (images.length > remaining) {
        showMessage('Only 3 photos can be attached.');
      }
    } catch (error) {
      showMessage('Could not select photos: $error');
    }
  }

  // Determine the image content type.
  String getContentType(String extension) {
    switch (extension) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      default:
        return 'image/jpeg';
    }
  }

  // Upload images using bytes for Android and Flutter Web.
  Future<void> uploadRequestImages(
    String requestId,
    String userId,
  ) async {
    for (var index = 0; index < selectedImages.length; index++) {
      final image = selectedImages[index];
      final bytes = selectedImageBytes[index];

      final extension =
          image.name.split('.').last.toLowerCase();

      final safeExtension =
          ['jpg', 'jpeg', 'png', 'webp'].contains(extension)
              ? extension
              : 'jpg';

      final fileName =
          '${DateTime.now().microsecondsSinceEpoch}_$index.$safeExtension';

      final path = '$requestId/$userId/$fileName';

      await supabase.storage
          .from('service-images')
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              contentType: getContentType(safeExtension),
              upsert: false,
            ),
          );

      // Save the image reference in the database.
      await supabase.from('service_request_images').insert({
        'request_id': requestId,
        'uploaded_by': userId,
        'image_path': path,
        'image_type': 'problem',
      });
    }
  }

  @override
  void dispose() {
    descriptionController.dispose();
    budgetController.dispose();
    super.dispose();
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: navy,
        ),
      ),
    );
  }

  Widget inputBox({
    required Widget child,
    double? height,
  }) {
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: const Color(0xFFE4E7EF),
        ),
      ),
      child: child,
    );
  }

  Future<void> selectDate() async {
    final today = DateUtils.dateOnly(DateTime.now());

    final selected = await showDatePicker(
      context: context,
      initialDate: preferredDate ?? today,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );

    if (selected != null && mounted) {
      setState(() => preferredDate = selected);
    }
  }

  Future<void> changeLocation() async {
    final result = await Navigator.push<SelectedServiceLocation>(
      context,
      MaterialPageRoute(
        builder: (_) => const SelectLocationScreen(),
      ),
    );

    if (!mounted || result == null) return;

    setState(() {
      selectedLocation = result;
    });
  }

  String formatDate(DateTime date) {
    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  Future<void> submitRequest() async {
    if (descriptionController.text.trim().isEmpty) {
      showMessage('Please enter a description.');
      return;
    }

    final budget = double.tryParse(
      budgetController.text.trim(),
    );

    if (budget == null || budget <= 0) {
      showMessage('Please enter a valid budget.');
      return;
    }

    if (selectedLocation == null) {
      showMessage('Please select your service location.');
      return;
    }

    final user = supabase.auth.currentUser;

    if (user == null) {
      showMessage('Please log in before creating a request.');
      return;
    }

    setState(() => isSubmitting = true);

    try {
      final profile = await supabase
          .from('profiles')
          .select('full_name')
          .eq('id', user.id)
          .maybeSingle();

      final customerName =
          profile?['full_name']?.toString() ?? 'Customer';

      final location = selectedLocation!;

      final requestId = await supabase.rpc(
        'create_service_request',
        params: {
          'p_title': '$serviceType Service Request',
          'p_category': serviceType,
          'p_description': descriptionController.text.trim(),
          'p_budget': budget,
          'p_preferred_date': preferredDate == null
              ? null
              : formatDate(preferredDate!),
          'p_latitude': location.latitude,
          'p_longitude': location.longitude,
          'p_exact_address': location.address,
        },
      );

      var imageUploadWarning = false;

      if (selectedImages.isNotEmpty) {
        try {
          await uploadRequestImages(
            requestId.toString(),
            user.id,
          );
        } catch (error) {
          imageUploadWarning = true;
          debugPrint('Problem photo upload error: $error');
        }
      }

      final newRequest = ServiceRequest(
        id: requestId.toString(),
        customerName: customerName,
        title: '$serviceType Service Request',
        category: serviceType,
        description: descriptionController.text.trim(),
        budget: budget,
        location: 'Location shared after bid acceptance',
        status: 'Open',
      );

      AppData.addRequest(newRequest);

      if (!mounted) return;

      if (imageUploadWarning) {
        showMessage(
          'Request created, but photo upload failed. '
          'Please check Storage permissions and try again.',
        );
      }

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ReceivedBidsScreen(
            requestId: newRequest.id,
          ),
        ),
      );
    } on PostgrestException catch (error) {
      if (!mounted) return;
      showMessage('Database error: ${error.message}');
    } catch (error) {
      if (!mounted) return;
      showMessage('Something went wrong: $error');
    } finally {
      if (mounted) {
        setState(() => isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: navy,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Create Request',
          style: TextStyle(fontSize: 17),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            sectionLabel('Service Type'),
            inputBox(
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: serviceType,
                  isExpanded: true,
                  items: [
                    'Plumbing',
                    'Electrical',
                    'Cleaning',
                  ].map(
                    (item) => DropdownMenuItem(
                      value: item,
                      child: Text(item),
                    ),
                  ).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => serviceType = value);
                    }
                  },
                ),
              ),
            ),
            const SizedBox(height: 16),

            sectionLabel('Description'),
            inputBox(
              height: 100,
              child: TextField(
                controller: descriptionController,
                maxLines: 4,
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  hintText:
                      'Describe the problem. Please explain the issue...',
                  hintStyle: TextStyle(fontSize: 12),
                ),
              ),
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      sectionLabel('Budget'),
                      inputBox(
                        child: TextField(
                          controller: budgetController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            prefixText: 'Rs. ',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      sectionLabel('Preferred Date'),
                      GestureDetector(
                        onTap: selectDate,
                        child: inputBox(
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  preferredDate == null
                                      ? 'Select date'
                                      : '${preferredDate!.day}/'
                                          '${preferredDate!.month}/'
                                          '${preferredDate!.year}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                              const Icon(
                                Icons.calendar_today_outlined,
                                size: 17,
                                color: blue,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            sectionLabel('Location'),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFFE4E7EF),
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.location_on,
                    color: selectedLocation == null
                        ? Colors.grey
                        : blue,
                    size: 30,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    selectedLocation?.address ??
                        'No location selected',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: navy,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    selectedLocation == null
                        ? 'Select where you need the service.'
                        : 'Your service location is selected.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),

            TextButton.icon(
              onPressed: isSubmitting ? null : changeLocation,
              icon: const Icon(
                Icons.edit_location_alt,
                size: 17,
              ),
              label: Text(
                selectedLocation == null
                    ? 'Select Location on Map'
                    : 'Change Location',
              ),
            ),
            const SizedBox(height: 8),

            sectionLabel('Problem Photos (up to 3)'),
            OutlinedButton.icon(
              onPressed: isSubmitting ? null : chooseImageSource,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: Text(
                selectedImages.isEmpty
                    ? 'Camera or Gallery'
                    : 'Add More Photos (${selectedImages.length}/3)',
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: blue,
                minimumSize: const Size(double.infinity, 45),
              ),
            ),

            if (selectedImages.isNotEmpty) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 104,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: selectedImages.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(width: 9),
                  itemBuilder: (context, index) {
                    return Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(9),
                          child: Image.memory(
                            selectedImageBytes[index],
                            width: 104,
                            height: 104,
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned(
                          top: 3,
                          right: 3,
                          child: InkWell(
                            onTap: isSubmitting
                                ? null
                                : () {
                                    setState(() {
                                      selectedImages.removeAt(index);
                                      selectedImageBytes.removeAt(index);
                                    });
                                  },
                            child: const CircleAvatar(
                              radius: 12,
                              backgroundColor: Colors.black54,
                              child: Icon(
                                Icons.close,
                                size: 15,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],

            const SizedBox(height: 22),

            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: blue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: isSubmitting ? null : submitRequest,
                child: isSubmitting
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Text(
                        'Submit',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
