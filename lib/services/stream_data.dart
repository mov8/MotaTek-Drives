import 'dart:async';
import 'package:geolocator/geolocator.dart';
import '/classes/route.dart' as mt;
import '/routes/routes.dart';
import '/helpers/helpers.dart';
import '/services/services.dart';
import '/classes/classes.dart' hide Position;
import '/models/other_models.dart' show Setup;
import '../constants.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

class StreamSocket {
  final _socketResponse = StreamController<String>();
  void Function(String) get addResponse => _socketResponse.sink.add;
  Stream<String> get getResponse => _socketResponse.stream;
  void dispose() {
    _socketResponse.close();
  }
}

class PositionService {
  static final PositionService _instance = PositionService._internal();
  factory PositionService() => _instance;
  PositionService._internal();

  StreamSubscription<Position>? _positionStream;
  StreamSubscription<Position>? _debuggingStream;
  static const LocationSettings locationSettings = LocationSettings(
    accuracy: LocationAccuracy.best,
    distanceFilter: 5, // 10 meters
  );
  void Initialise() {
    // Don't leave a previous subscription running alongside the new one
    _positionStream?.cancel();
    _positionStream =
        Geolocator.getPositionStream(locationSettings: locationSettings)
            .listen((position) {
      if (_movingStates.contains(CurrentTripItem().tripState)) {
        updateUserPosition(CurrentPosition(position: position));
      }
      if (_positionStream != null) {
        _positionStream!
            .onDone(() => CurrentTripItem().tripValues.streamFinished = true);
      }
    });
  }

  FollowRoute? _debugRoute;

  /// For CurrentTripItem().debugging - replays the routes' points as positions
  /// instead of reading the GPS, through the same updateUserPosition(), so
  /// tracking, following and the map orientation can be tested without
  /// driving.
  void InitialiseDebugging({required List<mt.Route> routes}) {
    cancelDebugging();
    StreamController<Position> controller = StreamController<Position>();
    _debugRoute = FollowRoute(controller: controller);
    _debuggingStream = controller.stream.listen((position) {
      if (_movingStates.contains(CurrentTripItem().tripState)) {
        updateUserPosition(CurrentPosition(position: position));
      }
    });
    _debugRoute!.follow(routes: routes);
  }

  // pause / resume / cancel apply to whichever of the GPS or the debugging
  // replay is running

  void pause() {
    _positionStream?.pause();
    pauseDebugging();
  }

  void resume() {
    _positionStream?.resume();
    resumeDebugging();
  }

  void cancel() {
    _positionStream?.cancel();
    _positionStream = null;
    cancelDebugging();
  }

  void pauseDebugging() => _debugRoute?.paused = true;

  void resumeDebugging() => _debugRoute?.paused = false;

  void cancelDebugging() {
    _debugRoute?.stop();
    _debugRoute = null;
    _debuggingStream?.cancel();
    _debuggingStream = null;
  }

  /// The states where the map follows the user's position
  static const List<TripState> _movingStates = [
    TripState.tracking,
    TripState.following,
  ];

  /// Direction of travel - kept from the last fix while moving, as GPS
  /// heading is meaningless when stationary
  double _heading = 0;

  /// Called for each position while tracking or following (every 5m -
  /// distanceFilter). Moves the position marker and the camera; when
  /// tracking it also extends the tracked route.
  void updateUserPosition(CurrentPosition position) async {
    TripState tripState = CurrentTripItem().tripState;
    if (position.point.y == 0 || !_movingStates.contains(tripState)) {
      return;
    }
    CurrentTripItem trip = CurrentTripItem();
    if (position.speed > 0 && position.heading >= 0) {
      _heading = position.heading;
    }
    trip.tripValues.position = position.point;
    trip.tripValues.heading = _heading;
    trip.tripValues.speed = position.speed; // mph, shown by CreateTripStack

    if (tripState == TripState.tracking) {
      await _extendTrackedRoute(position);
    }
    // The others in a group drive see this car move
    GroupDriveService().updatePosition(position.point);
    // Redraws the speed and, when following, the directions, which work
    // from tripValues.position
    MapService().createTripStackController?.refresh();
    if (tripState == TripState.following) {
      // First - the directions can fail (a trip with no turns), and the log
      // mustn't miss the position
      trip.drivenLog?.update(position.point, DateTime.now());
      MapService().createTripStackController?.updateDirections();
    }
    await MapService()
        .showLocation(position: position.point, bearing: _heading);
    _followCamera(position);
  }

  /// Setup().rotateMap chooses the orientation:
  ///   false - "always points north": bearing 0, the marker turns
  ///   true  - "marker points up": the map turns to the direction of travel
  /// Moved without animation - fixes arrive every few hundred milliseconds.
  void _followCamera(CurrentPosition position) {
    MapLibreMapController? controller = MapService().controller;
    if (controller == null) return;
    controller.moveCamera(CameraUpdate.newCameraPosition(CameraPosition(
      target: position.latLng,
      zoom: controller.cameraPosition?.zoom ?? 14,
      tilt: controller.cameraPosition?.tilt ?? 0,
      bearing: Setup().rotateMap ? _heading : 0,
    )));
  }

  /// The tracked route is extended and redrawn straight away. It used to wait
  /// for the map's onIdle, which rarely fires while the camera follows the
  /// user, so the line lagged behind the position marker.
  Future<void> _extendTrackedRoute(CurrentPosition position) async {
    CurrentTripItem trip = CurrentTripItem();
    if (trip.routes.isEmpty) {
      trip.routes = [mt.Route()];
    }
    MapUpdates changes = MapUpdates.routes;

    // A waypoint where tracking starts and then every kilometre - measured
    // from the last waypoint, not the last position which is only 5m back
    List<Waypoint> waypoints = trip.routes.last.waypoints;
    if (waypoints.isEmpty ||
        getDistanceBetween(
                startXY: waypoints.last.point, endXY: position.point) >
            1000) {
      trip.newWaypoint(point: position.point);
      changes = changes.add(MapUpdates.waypoints);
    }

    trip.routes.last.lines.add(position.list);
    if (trip.isGoodRoad &&
        trip.greatRoadStopAt == null &&
        trip.goodRoads.isNotEmpty) {
      trip.goodRoads.last.lines.add(position.list);
      changes = changes.add(MapUpdates.goodRoads);
    }
    await MapService().updateMapGeoJson(mapUpdates: changes);
  }
}

class FollowRoute<T> {
  int _currentIndex = 0;
  int _index = 0;
  int _route = 0;
  int _delay = 1;
  bool run = false;
  StreamController<Position> controller;
  List<mt.Route> _routes = [];
  Position? position;

  FollowRoute({required this.controller});

  /// Stops the replay waiting rather than ending it - see PositionService
  bool paused = false;

  /// Replays the routes' line points as positions, one every delay seconds.
  /// The routes are copied, so a route being tracked can't grow under it.
  void follow({required List<mt.Route> routes, index = 0, delay = 1}) {
    run = true;
    paused = false;
    _routes = [
      for (mt.Route route in routes)
        mt.Route(lines: [
          for (List<double> point in route.lines) [point[0], point[1]]
        ])
    ];
    _index = index;
    _delay = delay;
    move();
  }

  void stop() => run = false;

  Position? get getPosition => position;

  int get getIndex => _currentIndex;
  List<double> getPositionAt(int index) => _routes[_route].lines[index];

  /// Each position's heading and speed come from the previous point, like a
  /// real GPS fix, so the marker and map orientation can be tested.
  void move() async {
    List<double>? previous;
    for (int r = 0; r < _routes.length && run; r++) {
      mt.Route route = _routes[r];
      _route = r;
      for (int i = r == 0 ? _index : 0; i < route.lines.length && run; i++) {
        _currentIndex = i;
        await Future.delayed(Duration(seconds: _delay));
        while (paused && run) {
          await Future.delayed(const Duration(milliseconds: 250));
        }
        if (!run) break;
        List<double> point = route.lines[i];
        double heading = 0;
        double speed = 0;
        if (previous != null) {
          double metres = Geolocator.distanceBetween(
              previous[1], previous[0], point[1], point[0]);
          if (metres > 0) {
            heading = (Geolocator.bearingBetween(
                        previous[1], previous[0], point[1], point[0]) +
                    360) %
                360;
            speed = metres / _delay; // metres per second, as Geolocator
          }
        }
        previous = point;
        position = Position(
            longitude: point[0],
            latitude: point[1],
            timestamp: DateTime.now(),
            accuracy: 1,
            altitude: 0,
            altitudeAccuracy: 0,
            heading: heading,
            headingAccuracy: 0,
            speed: speed,
            speedAccuracy: 0);
        controller.add(position!);
      }
    }
  }

  void close() {
    controller.close();
  }
}
