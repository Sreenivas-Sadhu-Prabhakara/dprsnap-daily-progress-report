import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import '../domain/dpr.dart';

/// What came back from trying to take a site photograph.
///
/// A photograph and a position are two separate successes. Getting the picture
/// and failing to get the position is the normal case in a basement, a lift
/// shaft or a tunnel, and it must read as exactly that: a photograph with no
/// position, with the reason said out loud. The tool never fills a position in
/// from anywhere else.
class CaptureResult {
  const CaptureResult({this.photo, this.problem, this.locationProblem});

  /// Null when no picture was taken: the user backed out, or the camera
  /// refused. [problem] then says which.
  final SitePhoto? photo;

  /// Why there is no photograph. Null when there is one.
  final String? problem;

  /// Why the photograph has no position, when it has none. Null when the
  /// position was obtained, and null when no photograph was taken at all.
  final String? locationProblem;

  bool get cancelled => photo == null && problem == null;
}

/// The camera and the device's own position sensor.
///
/// Subclass it in tests; the app holds one instance and the screens call
/// [capture] on it.
class SiteCapture {
  SiteCapture({ImagePicker? picker, this.newPhotoId = _clockId})
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// Makes the opaque id a photograph is stored under. Injectable so a test
  /// gets a stable one.
  final String Function() newPhotoId;

  static String _clockId() =>
      'p-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';

  /// The longest edge a stored photograph is scaled to, and the JPEG quality.
  ///
  /// The register is one document on the device and it holds the pictures, so
  /// the pictures have to be small enough that a month of reports still opens
  /// quickly. 1600 px is more than enough to show a reinforcement mat or a
  /// cracked formwork panel.
  static const double maxEdge = 1600;
  static const int jpegQuality = 70;

  /// Takes a photograph and, separately, asks the device where it is.
  Future<CaptureResult> capture({bool fromGallery = false}) async {
    final takenAt = DateTime.now();
    final String base64Bytes;
    try {
      final file = await _picker.pickImage(
        source: fromGallery ? ImageSource.gallery : ImageSource.camera,
        maxWidth: maxEdge,
        maxHeight: maxEdge,
        imageQuality: jpegQuality,
      );
      if (file == null) return const CaptureResult();
      base64Bytes = base64Encode(await file.readAsBytes());
    } on Exception catch (e) {
      return CaptureResult(
        problem: 'The camera could not be used on this device: $e',
      );
    }

    final located = await _position();
    return CaptureResult(
      photo: SitePhoto(
        id: newPhotoId(),
        bytesBase64: base64Bytes,
        takenAt: takenAt,
        geotag: located.geotag,
      ),
      locationProblem: located.problem,
    );
  }

  /// Asks the device for a position. Every failure comes back as a sentence a
  /// site engineer can act on, never as a silently missing geotag.
  Future<({Geotag? geotag, String? problem})> _position() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return (
          geotag: null,
          problem:
              'Location is switched off on this device, so this '
              'photograph has no position.',
        );
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return (
          geotag: null,
          problem:
              'This app has not been given permission to read the '
              'position, so this photograph has no position.',
        );
      }
      final fix = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      return (
        geotag: Geotag(
          latMicro: (fix.latitude * 1000000).round(),
          lonMicro: (fix.longitude * 1000000).round(),
          accuracyMetres: fix.accuracy.isFinite ? fix.accuracy.ceil() : 0,
          at: fix.timestamp,
        ),
        problem: null,
      );
    } on Exception catch (e) {
      return (
        geotag: null,
        problem: 'The device did not give a position for this photograph: $e',
      );
    }
  }
}
