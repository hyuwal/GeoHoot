import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:camera/camera.dart';
import 'package:intl/intl.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geocoding/geocoding.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

List<CameraDescription> cameras = [];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    cameras = await availableCameras();
  } on CameraException catch (e) {
    debugPrint('Error: ${e.code}\nError Message: ${e.description}');
  }
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Memories Camera',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF121212),
        primaryColor: Colors.blue,
      ),
      home: const CameraScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  CameraController? controller;
  Position? currentPosition;
  XFile? lastCapturedFile;
  int _selectedCameraIndex = 0;
  List<Map<String, dynamic>> capturedPhotos = [];

  @override
  void initState() {
    super.initState();
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    await _initCurrentCamera();
    await _determinePosition();
    await _firebaseMessagingBackgroundHandler();
  }

  FirebaseMessaging messaging = FirebaseMessaging.instance;

  Future<void> _firebaseMessagingBackgroundHandler() async {
    NotificationSettings settings = await messaging.requestPermission(
      alert: true,
      announcement: false,
      badge: true,
      carPlay: false,
      criticalAlert: false,
      provisional: false,
      sound: true,
    );

    print('User granted permission: ${settings.authorizationStatus}');


    FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
      print('Got a message whilst in the foreground!');
      print('Message data: ${message.data}');
      print('Device Token: ${await messaging.getToken()}');

      if (message.notification != null) {
        print('Message also contained a notification: ${message.notification}');
      }
    });


  }

  Future<void> _initCurrentCamera() async {
    if (cameras.isEmpty) return;

    if (controller != null) {
      await controller!.dispose();
    }

    controller = CameraController(
      cameras[_selectedCameraIndex],
      ResolutionPreset.high,
      enableAudio: false,
    );

    try {
      await controller!.initialize();
      if (!mounted) return;
      setState(() {});
    } catch (e) {
      debugPrint("Camera Error: $e");
    }
  }

  void _switchCamera() {
    if (cameras.length < 2) return;
    setState(() {
      _selectedCameraIndex = (_selectedCameraIndex + 1) % cameras.length;
    });
    _initCurrentCamera();
  }

  Future<void> _determinePosition() async {
    bool serviceEnabled;
    LocationPermission permission;

    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      // Small delay to prevent overlapping permission dialogs
      await Future.delayed(const Duration(milliseconds: 500));
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }

    if (permission == LocationPermission.deniedForever) return;

    try {
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      if (mounted) {
        setState(() {
          currentPosition = position;
        });
      }
    } catch (e) {
      debugPrint("Error fetching position: $e");
    }
  }

  Future<void> captureImage() async {
    if (controller == null || !controller!.value.isInitialized) return;

    try {
      final image = await controller!.takePicture();

      final photoData = {
        'imagePath': image.path,
        'position': currentPosition,
        'timestamp': DateTime.now(),
      };

      setState(() {
        lastCapturedFile = image;
        capturedPhotos.add(photoData);
      });

      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => DetailScreen(
            imagePath: image.path,
            position: currentPosition,
            onDelete: () {
              setState(() {
                capturedPhotos.removeWhere((p) => p['imagePath'] == image.path);
                if (lastCapturedFile?.path == image.path) {
                  lastCapturedFile = capturedPhotos.isNotEmpty ? XFile(capturedPhotos.last['imagePath']) : null;
                }
              });
            },
          ),
        ),
      );
    } catch (e) {
      debugPrint("Capture Error: $e");
    }
  }

  @override
  void dispose() {
    controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF808080),
      body: SafeArea(
        child: Stack(
          children: [
            Positioned(
              top: 10,
              right: 20,
              child: IconButton(
                icon: const Icon(Icons.logout, color: Colors.black),
                onPressed: () {},
              ),
            ),
            Center(
              child: Container(
                width: MediaQuery.of(context).size.width * 0.85,
                height: MediaQuery.of(context).size.height * 0.75,
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1A1A),
                  borderRadius: BorderRadius.circular(25),
                  border: Border.all(color: Colors.black, width: 2),
                ),
                padding: const EdgeInsets.fromLTRB(15, 20, 15, 15),
                child: Column(
                  children: [
                    const Text(
                      "Memories Camera",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 15),
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: controller != null && controller!.value.isInitialized
                            ? FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox(
                            width: controller!.value.previewSize!.height,
                            height: controller!.value.previewSize!.width,
                            child: CameraPreview(controller!),
                          ),
                        )
                            : const Center(
                          child: CircularProgressIndicator(color: Colors.black),
                        ),
                      ),
                    ),
                    const SizedBox(height: 15),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        GestureDetector(
                          onTap: () {
                            if (capturedPhotos.isNotEmpty) {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => GalleryScreen(
                                    photos: capturedPhotos,
                                    onDelete: (path) {
                                      setState(() {
                                        capturedPhotos.removeWhere((p) => p['imagePath'] == path);
                                        if (lastCapturedFile?.path == path) {
                                          lastCapturedFile = capturedPhotos.isNotEmpty ? XFile(capturedPhotos.last['imagePath']) : null;
                                        }
                                      });
                                    },
                                  ),
                                ),
                              );
                            }
                          },
                          child: Container(
                            width: 50,
                            height: 45,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(2),
                            ),
                            child: Center(
                              child: lastCapturedFile != null
                                  ? ClipRRect(
                                borderRadius: BorderRadius.circular(2),
                                child: kIsWeb
                                    ? Image.network(lastCapturedFile!.path, fit: BoxFit.cover)
                                    : Image.file(File(lastCapturedFile!.path), fit: BoxFit.cover),
                              )
                                  : const Text(
                                "Photo",
                                style: TextStyle(
                                  color: Colors.black,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: captureImage,
                          child: Container(
                            width: 110,
                            height: 45,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFFE0E0E0), Color(0xFF9E9E9E)],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.grey[700]!, width: 1),
                            ),
                            child: const Icon(Icons.camera_alt, color: Colors.black54),
                          ),
                        ),
                        GestureDetector(
                          onTap: _switchCamera,
                          child: Container(
                            width: 50,
                            height: 45,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(2),
                            ),
                            child: const Icon(Icons.flip_camera_ios, color: Colors.white70, size: 20),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class GalleryScreen extends StatefulWidget {
  final List<Map<String, dynamic>> photos;
  final Function(String) onDelete;

  const GalleryScreen({super.key, required this.photos, required this.onDelete});

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Gallery"),
        backgroundColor: Colors.black,
      ),
      body: widget.photos.isEmpty
          ? const Center(child: Text("No photos captured yet."))
          : GridView.builder(
        padding: const EdgeInsets.all(10),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
        ),
        itemCount: widget.photos.length,
        itemBuilder: (context, index) {
          final photo = widget.photos[index];
          return GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => DetailScreen(
                    imagePath: photo['imagePath'],
                    position: photo['position'],
                    onDelete: () {
                      widget.onDelete(photo['imagePath']);
                      setState(() {});
                    },
                  ),
                ),
              );
            },
            onDoubleTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => FullScreenImage(imagePath: photo['imagePath']),
                ),
              );
            },
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: kIsWeb
                  ? Image.network(photo['imagePath'], fit: BoxFit.cover)
                  : Image.file(File(photo['imagePath']), fit: BoxFit.cover),
            ),
          );
        },
      ),
    );
  }
}

class FullScreenImage extends StatelessWidget {
  final String imagePath;

  const FullScreenImage({super.key, required this.imagePath});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTap: () => Navigator.pop(context),
        child: Center(
          child: Hero(
            tag: imagePath,
            child: kIsWeb
                ? Image.network(imagePath, fit: BoxFit.contain)
                : Image.file(File(imagePath), fit: BoxFit.contain),
          ),
        ),
      ),
    );
  }
}

class DetailScreen extends StatefulWidget {
  final String imagePath;
  final Position? position;
  final VoidCallback? onDelete;

  const DetailScreen({super.key, required this.imagePath, this.position, this.onDelete});

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  Position? _currentPosition;
  String _address = "Fetching address...";

  @override
  void initState() {
    super.initState();
    _currentPosition = widget.position;
    if (_currentPosition == null) {
      _fetchLocation();
    } else {
      _getAddressFromLatLng();
    }
  }

  Future<void> _fetchLocation() async {
    try {
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      if (mounted) {
        setState(() {
          _currentPosition = position;
        });
        _getAddressFromLatLng();
      }
    } catch (e) {
      debugPrint("Error fetching location in DetailScreen: $e");
    }
  }

  Future<void> _getAddressFromLatLng() async {
    if (_currentPosition == null) return;
    try {
      List<Placemark> placemarks = await placemarkFromCoordinates(
        _currentPosition!.latitude,
        _currentPosition!.longitude,
      );
      if (mounted && placemarks.isNotEmpty) {
        Placemark place = placemarks[0];
        setState(() {
          _address = "${place.street}, ${place.locality}, ${place.country}";
        });
      }
    } catch (e) {
      debugPrint("Error getting address: $e");
      if (mounted) {
        setState(() => _address = "Address unavailable");
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    String formattedDate = DateFormat('MMMM dd, yyyy').format(DateTime.now());
    String formattedTime = DateFormat('hh:mm a').format(DateTime.now());

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text("Dashboard"),
        backgroundColor: Colors.black,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete, color: Colors.red),
            onPressed: () {
              if (widget.onDelete != null) {
                widget.onDelete!();
                Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            flex: 3,
            child: Container(
              width: double.infinity,
              color: const Color(0xFFC0C0C0),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  kIsWeb
                      ? Image.network(widget.imagePath, fit: BoxFit.cover, width: double.infinity)
                      : Image.file(File(widget.imagePath), fit: BoxFit.cover, width: double.infinity),
                ],
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              color: const Color(0xFF121212),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Add a Caption",
                      style: TextStyle(color: Color(0xFF333333), fontSize: 18),
                    ),
                    const Divider(color: Colors.white24, height: 25),
                    _buildAdjustRow("Date and Time", "$formattedDate - $formattedTime"),
                    const Text("Image_number", style: TextStyle(color: Colors.grey, fontSize: 12)),
                    const SizedBox(height: 20),
                    const Text(
                      "Location",
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      height: 120,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.white24),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: _currentPosition != null
                          ? GoogleMap(
                        initialCameraPosition: CameraPosition(
                          target: LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
                          zoom: 16,
                        ),
                        markers: {
                          Marker(
                            markerId: const MarkerId('photoLocation'),
                            position: LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
                            infoWindow: InfoWindow(title: _address),
                          ),
                        },
                        liteModeEnabled: false,
                        myLocationButtonEnabled: true,
                        zoomControlsEnabled: true,
                      )
                          : const Center(
                        child: CircularProgressIndicator(color: Colors.blue),
                      ),
                    ),
                    const SizedBox(height: 10),
                    _buildAdjustRow("Memories Location", _address),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAdjustRow(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: Colors.white, fontSize: 14)),
                Text(subtitle, style: const TextStyle(color: Colors.grey, fontSize: 12), overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          const Text(
            "Adjust",
            style: TextStyle(color: Colors.blue, fontSize: 14),
          ),
        ],
      ),
    );
  }
}