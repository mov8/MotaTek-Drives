import 'dart:math';
import '/helpers/log.dart' as developer;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import '../classes/classes.dart';
import '../services/services.dart';
import 'package:go_router/go_router.dart';
import '../constants.dart';
import '/models/other_models.dart';
import '/screens/sign_up.dart';
import '/theme.dart';
import 'package:socket_io_client/socket_io_client.dart' as sio;

// Web version
//  1. Connects anonymously to Socket.IO.                                  │
//  2. Displays temporary 4-digit code on screen (e.g. "8842").

// Mobile version
//  1. User enters "8842" on phone screen.                                 │
//  2. Socket.IO hands PC Web the mobile's IP (192.168.1.88:8080).         │
//  3. Phone starts Shelf server with GET/POST download endpoints.

//  • PC Web fetches trip archive directly via standard browser GET request:│
//    `http://192.168.1.88:8080/download-trip`                             │
//  • Web app unpacks `.trip` zip in browser memory (`archive` package).    │
//  • Saves trip directly into Hive / IndexedDB on Web.

class ImportExport extends StatelessWidget {
  final MyTripItem? tripItem;

  /// Called instead of popping the route when the screen isn't a route of
  /// its own - on the web it's shown in the SideDrawer
  final VoidCallback? onClose;
  const ImportExport({super.key, this.tripItem, this.onClose});

  void _close(BuildContext context) =>
      onClose != null ? onClose!() : context.pop();

  // Mobile_arrow_down / up_right
  @override
  Widget build(BuildContext context) {
    sio.Socket socket = sio.io(urlBase, <String, dynamic>{
      // sio.Socket socket = sio.io('http://192.168.1.10:5000', <String, dynamic>{
      'transports': ['websocket'], // Specify WebSocket transport
      'autoConnect': false, // Prevent auto-connection
    });
    String _key = getRandomInt(1000, 9999).toString();
    socket.onConnectError((_) => debugPrint('connect error'));
    socket.onError((data) =>
        developer.log('socket error: ${data.toString()}', name: 'error'));
    if (kIsWeb) {
      socket.onConnect((_) {
        socket.emit('pairing', {'message': 'web connected'});
      });
    } else {
      socket.onConnect((_) {
        socket.emit('pairing', {'message': 'device connected'});
      });
    }
    final Widget content = FormCard(child: _form(context, socket, _key));
    if (kIsWeb) {
      return ScreensAppBarBottom(
        prompt: 'Synchronise over WiFi',
        textColor: DrivesColours.current.ink,
        leadingButton: IconButton(
          icon: Icon(Icons.close, color: DrivesColours.current.ink),
          tooltip: 'Close',
          onPressed: () => _close(context),
        ),
        content: content,
      );
    }
    return Scaffold(
      backgroundColor: DrivesColours.current.brand,
      appBar: ScreensAppBar(
        heading: 'Synchronise',
        prompt: 'Copy a trip over WiFi.',
      ),
      body: content,
    );
  }

  void _register(BuildContext context) {
    if (kIsWeb) {
      MapService()
          .sideDrawerController
          ?.setContent(content: BottomDrawerItems.register);
    } else {
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const SignupForm()));
    }
  }

  Widget _text(String text, {bool bold = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Text(text,
            style: TextStyle(
                fontSize: 16,
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                color: DrivesColours.current.ink)),
      );

  int getRandomInt(int min, int max) {
    final random = Random();
    return min + random.nextInt(max - min + 1);
  }

  Widget _form(BuildContext context, sio.Socket socket, String code) {
    const String other = kIsWeb ? 'device' : 'PC';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _text('Synchronise is specifically for the Browser version of Drives '
            'to synchronise data with the mobile version.'),
        _text('Both the sender and receiver must be running Drives on the same '
            'WiFi network.'),
        if (tripItem == null)
          _text('In the Favourites screen on your $other open the details of '
              'the trip you want to send and tap the Synchronise button to '
              'show this screen.')
        else
          _text('Open the trip Explore screen on your $other and tap the '
              'Synchronise button at the top right hand side.'),
        if (kIsWeb) ...[
          _text('The following 4 digit code must be typed into the Synchronise '
              'screen of your device. Please note that the link will expire '
              'after 5 minutes.'),
          const Padding(
            padding: EdgeInsets.only(bottom: 14),
            child: Text('1234',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 38, letterSpacing: 6, color: Colors.black)),
          ),
        ] else ...[
          _text('In this Synchronise screen on your PC you will see a 4-digit '
              'code. Enter it into the box below and tap proceed.'),
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: TextField(
              maxLength: 4,
              textAlign: TextAlign.center,
              textInputAction: TextInputAction.done,
              keyboardType: TextInputType.number,
              style: formTextStyle.copyWith(fontSize: 30, letterSpacing: 6),
              decoration: formDecoration('4-digit code'),
              onChanged: (value) => {},
            ),
          ),
        ],
        FilledButton.icon(
          style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              textStyle: const TextStyle(fontSize: 20)),
          icon: const Icon(Icons.import_export_outlined),
          label: const Text('Proceed'),
          onPressed: () => transfer(socket, code),
        ),
        if (Setup().jwt.isEmpty) ...[
          const SizedBox(height: 20),
          _text('Register now to synchronise automatically.', bold: true),
          _text("It's FREE, and allows you to share trips with friends, club "
              'members and the rest of the world.'),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                textStyle: const TextStyle(fontSize: 18)),
            icon: const Icon(Icons.person_add_alt),
            label: const Text('Register'),
            onPressed: () => _register(context),
          ),
        ],
      ],
    );
  }

  Future<void> transfer(sio.Socket socket, String code) async {
    /// If kIsWeb the send the 4-digit code
    /// If !kIsWeb send the ip address
    if (!kIsWeb) {
      WifiReceiverService wifi = WifiReceiverService();
      String ipAddress = await wifi.getIPaddress();
      socket.emit('pairing', {'ip_address': ipAddress});
    } else {
      socket.emit('pairing', {'code': code});
    }
    socket.connect();
    return;
  }

  Future<bool> getTrip() async {
    return true;
  }

  Future<bool> sendTrip() async {
    if (kIsWeb && tripItem != null) {
      if (tripItem!.imageUrls.isNotEmpty) {
        WifiReceiverService wifiService = WifiReceiverService();
        await wifiService.startServer(
            onFileReceived: (_) => {}, onError: (_) => {});
      }
    }
    return true;
  }
}
