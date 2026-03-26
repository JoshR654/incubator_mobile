import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:firebase_messaging/firebase_messaging.dart'; // MOVED TO TOP
import 'firebase_options.dart'; 
import 'package:wakelock_plus/wakelock_plus.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(MaterialApp(
    theme: ThemeData.dark(), 
    home: IncubatorMonitor(),
    debugShowCheckedModeBanner: false,
  ));
}

class IncubatorMonitor extends StatefulWidget {
  @override
  _IncubatorMonitorState createState() => _IncubatorMonitorState();
}

class _IncubatorMonitorState extends State<IncubatorMonitor> {
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();
  RTCPeerConnection? _peerConnection;
  final String roomId = "incubator_1"; 

  @override
  void initState() {
    super.initState();
    _initWebRTC();
    setupNotifications(); // This will now find the function below
    WakelockPlus.enable();
  }

  // --- NEW SEPARATE FUNCTION FOR NOTIFICATIONS ---
  void setupNotifications() async {
    FirebaseMessaging messaging = FirebaseMessaging.instance;

    // Request permission (Required for Android 13+)
    NotificationSettings settings = await messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    if (settings.authorizationStatus == AuthorizationStatus.authorized) {
      // Subscribe to the "incubator_alerts" channel
      await messaging.subscribeToTopic("incubator_alerts");
      print("🔔 Subscribed to Incubator Alerts");
    }
  }

  Future<void> _initWebRTC() async {
    await _remoteRenderer.initialize();
    
    _peerConnection = await createPeerConnection({
  'iceServers': [
    {'urls': ['stun:stun.l.google.com:19302']},
    {'urls': ['stun:stun1.l.google.com:19302']},
  ],
  'sdpSemantics': 'unified-plan',
});

    _peerConnection!.onTrack = (RTCTrackEvent event) {
      if (event.track.kind == 'video') {
        _remoteRenderer.srcObject = event.streams[0];
        setState(() {}); 
      }
    };

    var roomRef = FirebaseFirestore.instance.collection('rooms').doc(roomId);
    var doc = await roomRef.get();

    if (doc.exists && doc.data()!.containsKey('offer')) {
      var data = doc.data()!;
      var offer = data['offer'];

      await _peerConnection!.setRemoteDescription(
        RTCSessionDescription(offer['sdp'], offer['type']),
      );

      var answer = await _peerConnection!.createAnswer();
      await _peerConnection!.setLocalDescription(answer);

      await roomRef.update({'answer': {'type': answer.type, 'sdp': answer.sdp}});
      print("✅ Handshake complete. Waiting for video...");
    } else {
      print("❌ No offer found in Firestore. Make sure Python script is running!");
    }
  }

  @override
  void dispose() {
    _remoteRenderer.dispose();
    _peerConnection?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("Incubator Live Stream")),
      body: Container(
        color: Colors.black,
        child: Center(
          child: _remoteRenderer.srcObject == null 
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(color: Colors.blue),
                    SizedBox(height: 20),
                    Text("Waiting for Incubator Connection...", style: TextStyle(color: Colors.white)),
                  ],
                ) 
              : RTCVideoView(_remoteRenderer, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain),
        ),
      ),
    );
  }
}