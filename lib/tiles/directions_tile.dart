import 'dart:math';
import '/classes/classes.dart';
import '/helpers/create_trip_helpers.dart';
import '/helpers/reroute_helpers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '/models/other_models.dart';
import '/tiles/maneuver_tile.dart';
import '/services/web_helper.dart';
import 'package:geolocator/geolocator.dart';
import 'package:audioplayers/audioplayers.dart';
import '/helpers/edit_helpers.dart';
import '/helpers/log.dart' as developer;
import 'package:universal_io/universal_io.dart';

/// DirectionTile sits at the top of the screen and shows the turn-by-turn information
/// it uses the DirectionsDescriptor class to prepare the raw maneuvers data for display
/// and for text-to-sound translation which it does through the speechPrompt() method

class DirectionTileController {
  _DirectionTileState? _directionTileState;
  void _addState(_DirectionTileState directionTileState) {
    _directionTileState = directionTileState;
  }

  bool get isAttached => _directionTileState != null;

  /// The route has been changed to bring the driver back to it: [maneuver]
  /// is coming up, on routes[route]
  void rejoined({required int maneuver, required int route}) {
    assert(isAttached, 'Controller must be attached to widget');
    _directionTileState?.rejoined(maneuver, route);
  }

  void updatePosition() {
    assert(isAttached, 'Controller must be attached to widget');
    try {
      _directionTileState?.updatePosition();
    } catch (e) {
      debugPrint('error with directionTile controller: ${e.toString()}');
    }
  }
}

class DirectionTile extends StatefulWidget {
  final Function(int)? currentIndex;

  /// Asks for the way back to the route, left at this point of this route
  final Function(int, int)? onTap;
  final DirectionTileController controller;
  final CurrentTripItem? tripItem;

  const DirectionTile({
    super.key,
    this.tripItem,
    this.currentIndex,
    this.onTap,
    required this.controller,
  });

  /// A test turns off the spoken prompts, which are fetched and saved
  @visibleForTesting
  static bool silent = false;

  @override
  State<DirectionTile> createState() => _DirectionTileState();
}

class _DirectionTileState extends State<DirectionTile> {
  int _sweepAngle = 0;
  int _nextManeuverIndex = 0;
  double _metersToManeuver = 99999999;
  int _routeIndex = 0;
  int _pointIndex = 0;
  double _metersToRoute = 99999999;
  Point _lastLatLng = Point(0, 0);
  // the last place the driver was on the route
  int _leftRoute = 0;
  int _leftPoint = 0;
  bool _rerouting = false;
  int _errorCount = 0;
  int _error = 0;
  late Future<List<String>> mp3s;
  late DirectionDescriptors _descriptors;
  late CurrentTripItem tripItem;

  Map<String, dynamic> _prompts = {'heading': '', 'subheading': ''};

  @override
  void initState() {
    super.initState();
    widget.controller._addState(this);
    tripItem = widget.tripItem ?? CurrentTripItem();
    _descriptors = DirectionDescriptors(
        maneuvers: tripItem.maneuvers,
        driveId: tripItem.driveUri,
        routes: tripItem.routes);
  }

  @override
  Widget build(BuildContext context) {
    try {
      if (_nextManeuverIndex >= 0) {
        if (tripItem.maneuvers[_nextManeuverIndex].type
            .contains('roundabout')) {
          _sweepAngle = getRoundaboutAngle(
            maneuvers: tripItem.maneuvers,
            index: _nextManeuverIndex,
            routes: tripItem.routes,
          );
        }
      }
    } catch (e) {
      developer.log(
          'Error DirectionTiles().build() building DirectionsTile: ${e.toString()}',
          name: 'error');
    }

    return Material(
      color:
          _error == 0 ? Colors.white.withAlpha(200) : Colors.red.withAlpha(200),
      child: InkWell(
        onTap: () => reRoute(),
        child: SizedBox(
          height: 130,
          width: MediaQuery.of(context).size.width, // - 100,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(5, 5, 5, 5),
            child: Column(
              children: [
                Row(children: [
                  Expanded(
                    flex: 3,
                    child: Padding(
                      padding: EdgeInsetsGeometry.fromLTRB(0, 10, 0, 0),
                      child: getNavIcon(
                          maneuvers: tripItem.maneuvers,
                          index: [1, 2].contains(_error)
                              ? -1
                              : [3, 4].contains(_error)
                                  ? -2
                                  : _nextManeuverIndex,
                          angle: _sweepAngle),
                    ),
                  ),
                  Expanded(
                    flex: 20,
                    child: Text(
                      _prompts['heading'] ?? '',
                      style: titleStyle(
                          context: context,
                          size: 2,
                          color: _error == 0 ? Colors.black : Colors.white),
                    ),
                  ),
                  const Expanded(flex: 3, child: SizedBox(width: 1)),
                ]),
                Row(
                  children: [
                    const Expanded(flex: 3, child: SizedBox(width: 1)),
                    Expanded(
                      flex: 20,
                      child: Text(
                        _prompts['subheading'] ?? '',
                        style: textStyle(
                          context: context,
                          size: 3,
                          color: _error == 0 ? Colors.black : Colors.white,
                        ),
                      ),
                    ),
                    const Expanded(flex: 3, child: SizedBox(width: 1)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void reRoute() async {
    if (_nextManeuverIndex == -2 && widget.onTap != null && !_rerouting) {
      _rerouting = true;
      try {
        await speechPrompt(
            text: 'calculating a new root', fileName: 'calculating.mp3');
        await widget.onTap!(_leftRoute, _leftPoint);
      } finally {
        _rerouting = false;
      }
    }
  }

  void rejoined(int maneuver, int route) {
    setState(() {
      _routeIndex = _leftRoute = route;
      _pointIndex = _leftPoint = 0;
      _descriptors = DirectionDescriptors(
          maneuvers: tripItem.maneuvers,
          driveId: tripItem.driveUri,
          routes: tripItem.routes);
      _backOnRoute(maneuver);
      _descriptors.soundIndex = _nextManeuverIndex;
      _prompts = {
        'heading': 'follow the new route',
        'subheading': 'back to the trip'
      };
    });
  }

  void _backOnRoute(int maneuver) {
    _error = 0;
    _errorCount = 0;
    _nextManeuverIndex =
        maneuver.clamp(0, max(0, tripItem.maneuvers.length - 1)).toInt();
    _metersToManeuver = _metersTo(_nextManeuverIndex);
  }

  double _metersTo(int maneuver) => Geolocator.distanceBetween(
      tripItem.tripValues.position.y.toDouble(),
      tripItem.tripValues.position.x.toDouble(),
      tripItem.maneuvers[maneuver].point.y.toDouble(),
      tripItem.maneuvers[maneuver].point.x.toDouble());

  int _maneuverAfter(int route, int point) => maneuverAhead(
      routes: tripItem.routes,
      maneuvers: tripItem.maneuvers,
      route: route,
      point: point);

  void updatePosition() {
    try {
      if (tripItem.tripValues.position != _lastLatLng) {
        bool first = _lastLatLng == Point(0, 0);
        // While off the route it can be rejoined anywhere from where it was
        // left - turning round too
        if (first) {
          getClosestPoint();
        } else if (_error == 0) {
          getClosestPoint(route: _routeIndex, point: _pointIndex, full: false);
        } else {
          getClosestPoint(route: _leftRoute, point: _leftPoint);
        }
        final bool onRoute = _metersToRoute <= 20;
        if (onRoute) {
          _leftRoute = _routeIndex;
          _leftPoint = _pointIndex;
          _errorCount = 0;
          if (_error > 0) {
            _backOnRoute(_maneuverAfter(_routeIndex, _pointIndex));
          }
        } else if (_error == 0 && _nextManeuverIndex > 1) {
          if (++_errorCount > 3) {
            _error = 1;
          }
        }

        /// Handling leaving the route -
        /// Warn once when deviation detected
        /// If deviated
        ///   Warn once when deviation > n meters
        ///   Check if route is re-joined
        ///   If rejoined find the next possible waypoint - want to try and avoid router - internet availability
        ///     Prompt to next waypoint

        _prompts = _descriptors.getDirections(
            maneuverIndex: _nextManeuverIndex,
            metersToManeuver: _metersToManeuver,
            position: tripItem.tripValues.position,
            error: _error);

        String speech = _prompts['speech']['sound'] ?? '';
        String file = _prompts['speech']['file'] ?? '';

        if (speech.isNotEmpty) {
          speechPrompt(text: speech, fileName: file);
        }

        if (_error > 0) {
          /// More than 1Km away then offer re-routing
          if (_metersToRoute > 1000) {
            _error = _error < 3 ? 3 : 4;
            _nextManeuverIndex = -2;
          } else {
            /// Close to route - assume it will be rejoined
            _error = 2;
            if (_nextManeuverIndex < 0) {
              _nextManeuverIndex = _maneuverAfter(_leftRoute, _leftPoint);
            }
          }
        }

        /// Look for very first maneuver - the closest to the current position

        if (first) {
          getClosestManeuver();
          _nextManeuverIndex = CurrentTripItem().nextManeuverIndex;
        } else if (onRoute) {
          /// Check distance away from next maneuver
          double distance = _metersTo(_nextManeuverIndex);

          /// Ensure that the target maneuver only gets incremented once we have passed the current target
          /// Allows a margin of error of 3 meters

          if (distance - _metersToManeuver > 3) {
            if (_nextManeuverIndex < tripItem.maneuvers.length - 1) {
              _nextManeuverIndex = _nextManeuverIndex + 1;
              distance = _metersTo(_nextManeuverIndex);
            }
          }
          _metersToManeuver = distance;
        }
        setState(() => _lastLatLng = tripItem.tripValues.position);
      }
    } catch (e) {
      developer.log(
          'Error DirectionsTile() updatePosition() updating directionsTile.position ${e.toString}',
          name: 'error');
    }
  }

  Future<String> speechPrompt(
      {required String text,
      required String fileName,
      bool delete = false}) async {
    // The spoken prompts are files in the app's documents folder, which a
    // browser doesn't have
    if (kIsWeb || DirectionTile.silent) return '';
    String soundDir = '${Setup().appDocumentDirectory}/sounds';
    if (!Directory(soundDir).existsSync()) {
      Directory(soundDir).createSync();
    }

    String filePath = '$soundDir/$fileName';
    if (fileName.isNotEmpty) {
      if (!File(filePath).existsSync()) {
        filePath = await getSpeech(text: text, fileName: fileName);
      }
      DeviceFileSource source = DeviceFileSource(filePath);
      try {
        final player = AudioPlayer();
        await player.play(source);
        if (delete) {
          File(filePath).delete();
        }
      } catch (e) {
        debugPrint('Error : ${e.toString()}');
      }
    }
    return filePath;
  }

  /// The stretch of line nearest the driver, looking from this one on -
  /// unless [full], only until the route has clearly moved away
  getClosestPoint({int route = 0, int point = 0, bool full = true}) {
    _metersToRoute = 999999999;
    int further = 0;
    for (int i = route; i < tripItem.routes.length; i++) {
      List<List<double>> lines = tripItem.routes[i].lines;
      // (only the first route is joined part way)
      for (int j = i == route ? point : 0; j < lines.length; j++) {
        double distance = metresToStretch(tripItem.tripValues.position,
            lines[j], lines[min(j + 1, lines.length - 1)]);
        if (distance < _metersToRoute) {
          _routeIndex = i;
          _pointIndex = j;
          _metersToRoute = distance;
          full = distance < 10 ? false : full;
          further = 0;
        } else {
          if (further++ > 10 && !full) {
            break;
          }
        }
      }
    }
    _metersToRoute = _metersToRoute == 999999999 ? 0 : _metersToRoute;
  }

  void getClosestManeuver() {
    double distance = 999999999;
    for (int i = 0; i < tripItem.maneuvers.length; i++) {
      distance = Geolocator.distanceBetween(
          tripItem.tripValues.position.y.toDouble(),
          tripItem.tripValues.position.x.toDouble(),
          tripItem.maneuvers[i].point.y.toDouble(),
          tripItem.maneuvers[i].point.x.toDouble());
      if (distance < _metersToManeuver) {
        _nextManeuverIndex = i;
        _metersToManeuver = distance;
      }
    }
  }

  String exitName(int exit) {
    switch (exit) {
      case 1:
        return 'first exit';
      case 2:
        return 'second exit';
      case 3:
        return 'third exit';
      case 4:
        return 'fourth exit';
      case 5:
        return 'fifth exit';
      case 6:
        return 'sixth exit';
      default:
        return 'exit';
    }
  }

  String exitDescriptor({required int sweepAngle}) {
    String direction = _sweepAngle < 0 ? 'left' : 'right';
    int testAngle = _sweepAngle.abs();
    String adverb = '';
    if (testAngle < 10) {
      return 'straight on';
    } else if (testAngle < 45) {
      adverb = 'slightly ';
    } else if (testAngle < 135) {
      adverb = 'sharp ';
    } else {
      adverb = 'go right around';
      direction = '';
    }
    return '$adverb$direction';
  }
}
