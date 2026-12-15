import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'look.dart';
import 'native.dart';

/// A photo of the person's own, from the camera or their library. Null if they change their mind.
Future<XFile?> pickPhoto(BuildContext context) async {
  final source = await choose(context, const [
    Choice(ImageSource.camera, 'Take a photo', icon: Icons.photo_camera_outlined),
    Choice(ImageSource.gallery, 'Choose a photo', icon: Icons.photo_library_outlined),
  ]);
  if (source == null) return null;
  try {
    return await ImagePicker().pickImage(source: source, maxWidth: 1800, imageQuality: 86);
  } catch (_) {
    if (context.mounted) {
      context.say(
        'No access to your ${source == ImageSource.camera ? 'camera' : 'photos'}. Allow access in your phone’s settings.',
      );
    }
    return null;
  }
}
