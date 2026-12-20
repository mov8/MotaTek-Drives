import 'dart:async';
import 'package:flutter/services.dart';
import '/helpers/log.dart' as developer;
import 'dart:math';
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import '/classes/in_app_notice.dart';
import 'package:socket_io_client/socket_io_client.dart' as sio;
import '/classes/classes.dart';
import '/models/other_models.dart';
import '/services/services.dart';
import '../constants.dart';

/// A group drive in progress - the one place that knows about it.
///
/// The other participants are CurrentTripItem().followers, which the map
/// draws (the style's streamed-data source), and the messages are
/// CurrentTripItem().tripMessages. The group drive's id is
/// CurrentTripItem().groupDriveId, which shows the Group and Messages chips.
///
/// Everyone in the drive is in a Socket.IO room named after it. Joining
/// (trip_join) marks the participant as joined on the server and tells the
/// others, with their car's details; positions and messages go out as
/// trip_message and arrive as message_from_trip.
class GroupDriveService {
  static final GroupDriveService _instance = GroupDriveService._();
  factory GroupDriveService() => _instance;
  GroupDriveService._();

  sio.Socket? _socket;

  /// Whether this user leads the drive - they organised it. Only the leader
  /// chooses whose cars are tracked on the map (FollowerTile)
  bool leading = false;

  /// This user's car, from their invitation
  Follower? me;

  /// Messages that arrived while the Messages drawer wasn't showing - on the
  /// Messages chip
  final ValueNotifier<int> unreadMessages = ValueNotifier(0);
  int get unread => unreadMessages.value;
  set unread(int count) => unreadMessages.value = count;

  DateTime _lastSent = DateTime(2000);

  /// The latest message from someone else, shown under the directions while
  /// following (GroupMessageBanner) - a driver can't open the drawer for it
  final ValueNotifier<TripMessage?> arrived = ValueNotifier(null);
  Timer? _arrivedTimer;

  /// How long a message that arrives stays on the screen
  static const Duration messageShownFor = Duration(seconds: 30);

  void _show(TripMessage message) {
    final CurrentTripItem trip = CurrentTripItem();
    if (trip.tripState == TripState.following &&
        trip.maneuvers.isNotEmpty &&
        NavigationService().page == 2) {
      arrived.value = message;
      HapticFeedback.vibrate();
      _arrivedTimer?.cancel();
      _arrivedTimer = Timer(messageShownFor, dismissMessage);
    } else {
      InAppNotice.show('${message.sender}: ${message.message}',
          showFor: messageShownFor);
    }
  }

  void dismissMessage() {
    _arrivedTimer?.cancel();
    arrived.value = null;
  }

  /// Walkie-talkie: not played while muted
  final ValueNotifier<bool> muted = ValueNotifier(false);

  // clips waiting to be heard - one at a time
  final List<({Uint8List audio, String who})> _toHear = [];
  bool _playing = false;
  AudioPlayer? _player;

  bool get active => CurrentTripItem().groupDriveId.isNotEmpty;

  /// Joins the group drive [groupDriveId] - its trip already loaded.
  /// [askCar] is given this user's car to confirm or fill in before they join
  /// - false stops them joining.
  Future<bool> start(
      {required String groupDriveId,
      bool leading = false,
      Future<bool> Function(Follower me)? askCar}) async {
    stop();
    this.leading = leading;
    CurrentTripItem().groupDriveId = groupDriveId;
    CurrentTripItem().tripMessages.clear();
    unread = 0;
    await _loadParticipants();
    if (askCar != null && !await askCar(me!)) {
      stop();
      return false;
    }
    _connect();
    return true;
  }

  /// Leaves the group drive
  void stop() {
    String groupDriveId = CurrentTripItem().groupDriveId;
    if (_socket != null) {
      if (_socket!.connected && groupDriveId.isNotEmpty) {
        _socket!.emit('trip_leave', {'trip': groupDriveId});
      }
      _socket!.dispose();
      _socket = null;
    }
    CurrentTripItem().groupDriveId = '';
    CurrentTripItem().followers = [];
    dismissMessage();
    _toHear.clear();
    _player?.stop();
    me = null;
    leading = false;
    _redraw();
  }

  /// Everyone invited who hasn't declined - each with a colour of their own
  /// for their car on the map
  Future<void> _loadParticipants() async {
    List<Follower> participants = [];
    try {
      participants = await getDrivers(
          groupDriveId: CurrentTripItem().groupDriveId, accepted: 2);
    } catch (e) {
      developer.log('Error loading the group drive: ${e.toString()}',
          name: 'error');
    }
    List<Follower> others = [];
    int colour = 2;
    for (Follower participant in participants) {
      if (participant.accepted == 1) continue; // declined
      colour = colour < 16 ? colour + 1 : 3;
      participant.iconColour = colour;
      if (participant.email == Setup().user.email) {
        me = participant;
      } else {
        others.add(participant);
      }
    }
    me ??= Follower(
      forename: Setup().user.forename,
      surname: Setup().user.surname,
      email: Setup().user.email,
      phoneNumber: Setup().user.phone,
      position: [0, 0],
    );
    CurrentTripItem().followers = others;
    _redraw();
  }

  void _connect() {
    _socket = sio.io(urlBase, <String, dynamic>{
      'transports': ['websocket'],
      'autoConnect': false,
    });
    // Joined again after a dropped connection too - the server keeps the
    // room in the connection's session
    _socket!.onConnect((_) => _join());
    _socket!.onConnectError(
        (e) => developer.log('Group drive connect error: $e', name: 'error'));
    _socket!.on('message_from_trip', (data) => _received(data));
    _socket!.on('voice_from_trip', (data) => _heard(data));
    _socket!.connect();
  }

  void _join() {
    Point position = CurrentTripItem().tripValues.position;
    _socket?.emit('trip_join', {
      'token': Setup().jwt,
      'trip': CurrentTripItem().groupDriveId,
      'make': me?.manufacturer ?? '',
      'model': me?.model ?? '',
      'colour': me?.carColour ?? '',
      'reg': me?.registration ?? '',
      'phone': me?.phoneNumber ?? '',
      'lat': position.y.toDouble(),
      'lng': position.x.toDouble(),
    });
  }

  /// Sends this user's position - at most every 2 seconds, as fixes come
  /// every 5 metres
  void updatePosition(Point position) {
    if (!active || !(_socket?.connected ?? false)) return;
    DateTime now = DateTime.now();
    if (now.difference(_lastSent).inMilliseconds < 2000) return;
    _lastSent = now;
    _socket!.emit('trip_message', {
      'message': '',
      'lat': position.y.toDouble(),
      'lng': position.x.toDouble(),
    });
  }

  /// A message to everyone in the group drive
  void sendMessage(String message) {
    if (message.trim().isEmpty) return;
    if (!(_socket?.connected ?? false)) {
      InAppNotice.show("Not connected - your message wasn't sent");
      return;
    }
    InAppNotice.show('Sent: ${message.trim()}',
        showFor: const Duration(seconds: 3));
    Point position = CurrentTripItem().tripValues.position;
    _socket!.emit('trip_message', {
      'message': message.trim(),
      'lat': position.y.toDouble(),
      'lng': position.x.toDouble(),
    });
  }

  /// A walkie-talkie clip to everyone on the drive, or to one of them
  /// ([to] their email). Says when nobody could hear it.
  void sendVoice(Uint8List audio, {String to = ''}) {
    if (!(_socket?.connected ?? false)) {
      InAppNotice.show("Not connected - your message wasn't sent");
      return;
    }
    _socket!.emitWithAck('trip_voice', {'audio': audio, 'to': to},
        ack: (reply) {
      if (reply is Map && reply['sent'] != true) {
        InAppNotice.show(to.isEmpty
            ? 'Nobody else has joined the drive to hear that'
            : "They aren't on the drive just now");
      }
    });
  }

  void _heard(dynamic data) {
    try {
      if (muted.value) return;
      dynamic audio = data['audio'];
      Uint8List bytes = audio is Uint8List
          ? audio
          : audio is ByteBuffer
              ? audio.asUint8List()
              : Uint8List.fromList(List<int>.from(audio));
      _toHear.add((
        audio: bytes,
        who: '${data['sender']}'
            '${data['private'] == true ? ' (to you only)' : ''}'
      ));
      _playNext();
    } catch (e) {
      developer.log('Error with a voice message: ${e.toString()}',
          name: 'error');
    }
  }

  /// Plays what's waiting, one after another, saying who it is
  Future<void> _playNext() async {
    if (_playing) return;
    _playing = true;
    while (_toHear.isNotEmpty) {
      final clip = _toHear.removeAt(0);
      try {
        _player ??= AudioPlayer();
        InAppNotice.show('${clip.who} is talking');
        final Future<void> finished = _player!.onPlayerComplete.first
            .timeout(const Duration(seconds: 35), onTimeout: () {});
        await _player!.play(BytesSource(clip.audio, mimeType: 'audio/wav'));
        await finished;
      } catch (e) {
        developer.log('Error playing a voice message: ${e.toString()}',
            name: 'error');
      }
    }
    _playing = false;
  }

  /// A join (type 's'), a position (type 'p', no message) or a message -
  /// this user's own come back from the room too
  void _received(dynamic data) {
    try {
      TripMessage tripMessage =
          TripMessage.fromSocketMap(Map<String, dynamic>.from(data));
      bool mine = tripMessage.email == Setup().user.email;
      if (!mine && ['p', 's'].contains(tripMessage.type)) {
        _moveFollower(tripMessage);
      }
      if (tripMessage.message.isNotEmpty && tripMessage.message != 'join') {
        Follower? follower = mine ? me : _follower(tripMessage.email);
        tripMessage.manufacturer = follower?.manufacturer ?? '';
        tripMessage.model = follower?.model ?? '';
        tripMessage.carColour = follower?.carColour ?? '';
        tripMessage.registration = follower?.registration ?? '';
        CurrentTripItem().tripMessages.add(tripMessage);
        if (!mine) {
          unread++;
          _show(tripMessage);
        }
        _refreshDrawer(BottomDrawerItems.tripMessages);
      }
    } catch (e) {
      developer.log('Error with a group drive message: ${e.toString()}',
          name: 'error');
    }
  }

  Follower? _follower(String email) {
    for (Follower follower in CurrentTripItem().followers) {
      if (follower.email == email) return follower;
    }
    return null;
  }

  void _moveFollower(TripMessage tripMessage) {
    Follower? follower = _follower(tripMessage.email);
    if (follower == null) {
      // Joined without an invitation showing - e.g. the organiser
      if (tripMessage.type != 's') return;
      follower = Follower(
        forename: tripMessage.sender,
        email: tripMessage.email,
        iconColour: 3 + CurrentTripItem().followers.length % 14,
        position: [0, 0],
      );
      CurrentTripItem().followers.add(follower);
    }
    if (tripMessage.type == 's') {
      follower.accepted = 3; // joined
      if (tripMessage.manufacturer.isNotEmpty) {
        follower.manufacturer = tripMessage.manufacturer;
        follower.model = tripMessage.model;
        follower.carColour = tripMessage.carColour;
        follower.registration = tripMessage.registration;
      }
      if (tripMessage.phoneNumber.isNotEmpty) {
        follower.phoneNumber = tripMessage.phoneNumber;
      }
      _refreshDrawer(BottomDrawerItems.group);
    }
    if (tripMessage.lat != 0 && tripMessage.lng != 0) {
      follower.position = [tripMessage.lng, tripMessage.lat];
      follower.reported = DateTime.now();
      _redraw();
    }
  }

  /// A car's track box changed - the map follows without waiting for it to
  /// move
  void trackingChanged() => _redraw();

  void _redraw() {
    if (MapService().controller == null) return;
    MapService().updateMapGeoJson(mapUpdates: MapUpdates.followers);
  }

  /// Refreshes the drawer if it's showing the group or the messages
  void _refreshDrawer(BottomDrawerItems content) {
    if (MapService().sideDrawerController?.content == content) {
      MapService().sideDrawerController?.setContent(
          content: content,
          drawerItems: content == BottomDrawerItems.group
              ? CurrentTripItem().followers
              : null);
    }
    if (MapService().bottomDrawerController?.content == content) {
      MapService().bottomDrawerController?.setContent(
          content: content,
          drawerItems: content == BottomDrawerItems.group
              ? CurrentTripItem().followers
              : null,
          open: false);
    }
  }
}
