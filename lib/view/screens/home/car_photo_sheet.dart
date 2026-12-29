import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:motorsport/constants/app_colors.dart';
import 'package:motorsport/services/home_service.dart';
import 'package:motorsport/utils/app_error.dart';
import 'package:motorsport/utils/app_snackbar.dart';

/// "Add a photo of your car": take one or choose one (Alan's brief, 29 Dec
/// 2026). Returns true when a photo was saved.
Future<bool> showCarPhotoSheet(BuildContext context) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) => const _CarPhotoSheet(),
  );
  if (source == null || !context.mounted) return false;
  try {
    final saved = await HomeService.instance.pickCarPhoto(source);
    if (saved) HapticFeedback.mediumImpact();
    return saved;
  } catch (e) {
    showErrorSnackbar(friendlyError(e), title: "Couldn't save the photo");
    return false;
  }
}

class _CarPhotoSheet extends StatelessWidget {
  const _CarPhotoSheet();

  @override
  Widget build(BuildContext context) {
    final gold = kSecondaryColor;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(18));
    return Container(
      decoration: BoxDecoration(
        color: kQuaternaryColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        10,
        16,
        12 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: kTertiaryColor.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Add a photo of your car',
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Side-on works best. You can change it any time.',
            style: TextStyle(color: Color(0xffaab6d6), fontSize: 13.5),
          ),
          const SizedBox(height: 18),
          ElevatedButton.icon(
            onPressed: () => Navigator.of(context).pop(ImageSource.camera),
            icon: const Icon(Icons.photo_camera_outlined, size: 22),
            label: const Text('Take a photo'),
            style: ElevatedButton.styleFrom(
              backgroundColor: gold,
              foregroundColor: kPrimaryColor,
              elevation: 0,
              minimumSize: const Size.fromHeight(54),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              shape: shape,
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).pop(ImageSource.gallery),
            icon: const Icon(Icons.photo_library_outlined, size: 22),
            label: const Text('Choose from your photos'),
            style: OutlinedButton.styleFrom(
              foregroundColor: gold,
              side: BorderSide(color: gold, width: 1.5),
              minimumSize: const Size.fromHeight(54),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              shape: shape,
            ),
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Color(0xffaab6d6), fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }
}
