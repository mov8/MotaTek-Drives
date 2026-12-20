import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:maplibre_gl/maplibre_gl.dart';
import '/classes/classes.dart';
import '/constants.dart';
import '/models/models.dart';
import '/services/services.dart';
import '/helpers/log.dart' as developer;

// choose: the start or finish is a name in several places - which?
enum PlannerStatus { idle, working, choose, done, refused, failed }

/// AI assist - the trip planner. Sends the user's request to the API and
/// follows the plan's progress, then makes the suggested trip the trip
/// being planned: the user changes it like any other (Edit mode, anchors
/// and undo) and saves it. Until it's saved it's drawn in the AI colour, and
/// everything else the planner found - the candidates - shows as dots; one
/// under the crosshair is named there and in the Status Bar (candidateAt()),
/// so the user can add it with the Waypoint chip.
///
/// The PlannerPanel (in the drawer) shows the request, the progress, what
/// was understood as chips the user can change, and the result.
class PlannerService extends ChangeNotifier {
  static final PlannerService _instance = PlannerService._internal();
  factory PlannerService() => _instance;
  PlannerService._internal();

  PlannerStatus status = PlannerStatus.idle;
  String request = '';
  String progress = '';
  String message = ''; // why there's no trip - refused or failed
  Map<String, dynamic>? result;

  /// How many plans the user has had in the last 24 hours, of how many,
  /// and when they can next have one - null until known (or offline) - and
  /// the same for Write it for me
  Map<String, dynamic>? allowance;
  Map<String, dynamic>? describeAllowance;

  bool get canDescribe =>
      describeAllowance == null ||
      (describeAllowance!['used'] ?? 0) < (describeAllowance!['limit'] ?? 1);

  /// Saving a trip that lacks a name, summary or details: Save trip opens its
  /// heading for them, and leaves here what saves it - where the drawer
  /// covers the chip, the heading's own Save trip calls it. Null otherwise.
  VoidCallback? saving;

  /// Why Save trip couldn't save, for the heading to say ('' none)
  String saveProblem = '';

  static const String detailsNeeded =
      'A trip needs a name, a summary and details.';

  void refuseSave() {
    saveProblem = detailsNeeded;
    notifyListeners();
  }

  void clearRefusal() {
    saveProblem = '';
    notifyListeners();
  }

  /// Not logged in, or the server no longer accepts their login
  bool get needsLogin => Setup().jwt.isEmpty || _loginRefused;
  bool _loginRefused = false;

  /// What the server made of their login, from a reply's status code
  void refused(int statusCode) =>
      _loginRefused = [401, 407, 408].contains(statusCode);

  /// Whether they can plan a trip now - so the panel can say so before they
  /// write a request, not after
  bool get canPlan =>
      !needsLogin &&
      (allowance == null ||
          (allowance!['entitled'] != false &&
              (allowance!['used'] ?? 0) < (allowance!['limit'] ?? 1)));

  /// What was understood, as the user has changed it with the chips
  Map<String, dynamic>? fields;
  bool edited = false;

  Timer? _poll;
  String _jobId = '';
  int _polls = 0;
  bool _checking = false;

  static const Duration _pollEvery = Duration(seconds: 2);
  static const int _mostPolls = 120; // 4 minutes - a plan takes about one

  Map<String, dynamic> get trip =>
      Map<String, dynamic>.from(result?['trip'] ?? {});
  List get candidates => result?['candidates']?['places'] ?? [];

  // ---- the start and finish chosen beside the request ------------------------
  // null: not chosen - a place named in the request is used, or else it
  // starts where the user is and comes back. Otherwise a town (getTowns),
  // {'here': true} or, for the finish, {'loop': true}.
  Map<String, dynamic>? startPlace;
  Map<String, dynamic>? finishPlace;

  void chooseStart(Map<String, dynamic> place) {
    startPlace = place;
    notifyListeners();
  }

  void chooseFinish(Map<String, dynamic> place) {
    finishPlace = place;
    notifyListeners();
  }

  /// A start or finish of the trip planned, changed - Plan again uses it.
  /// A finish of null is back to the start.
  void changePlace(String key, Map<String, dynamic>? place) {
    if (key == 'finish') {
      fields ??= {};
      fields!['round_trip'] = place == null;
    }
    changeField(key, place);
  }

  /// What the API takes for a place chosen: a town's id, or where they are
  static dynamic placeToSend(dynamic given) {
    if (given is! Map) return given; // a name, as the request has it
    if (given['here'] == true) return {'here': true};
    if (given['loop'] == true) return {'loop': true};
    return given['id'] == null ? null : {'id': given['id']};
  }

  // ---- how long a round trip is to be -----------------------------------------
  // Typed as hours or miles - one or the other. Until it's typed, the usual
  // hours are only used if the request doesn't say.

  static const String usualHours = '3';

  /// The boxes beside the request
  String hours = usualHours, miles = '';
  bool lengthTyped = false;

  /// The boxes beside the plan's other fields, once it's planned
  String plannedHours = '', plannedMiles = '';

  /// Whether what's chosen beside the request comes back to where it starts.
  /// (The request may say otherwise - then the server ignores the length.)
  bool get roundTripAhead {
    final Map? finish = finishPlace;
    if (finish == null || finish['loop'] == true) return true;
    final bool fromHere = startPlace == null || startPlace!['here'] == true;
    if (finish['here'] == true) return fromHere;
    return finish['id'] != null && finish['id'] == startPlace?['id'];
  }

  void typeHours(String text) {
    hours = text;
    miles = '';
    lengthTyped = true;
    notifyListeners();
  }

  void typeMiles(String text) {
    miles = text;
    // emptied again, it's back to the usual hours
    hours = text.isEmpty ? usualHours : '';
    lengthTyped = text.isNotEmpty;
    notifyListeners();
  }

  void changeHours(String text) {
    plannedHours = text;
    plannedMiles = '';
    final double? given = double.tryParse(text);
    fields ??= {};
    fields!['miles'] = null;
    changeField(
        'minutes', given == null || given <= 0 ? null : (given * 60).round());
  }

  void changeMiles(String text) {
    plannedMiles = text;
    plannedHours = '';
    final double? given = double.tryParse(text);
    fields ??= {};
    fields!['minutes'] = null; // the server works it out from the miles
    changeField('miles', given == null || given <= 0 ? null : given.round());
  }

  /// The length as the API takes it, for a new request
  Map<String, dynamic> get lengthToSend {
    if (!roundTripAhead) return {};
    final double? distance = double.tryParse(miles);
    final double? time = double.tryParse(hours);
    final Map<String, dynamic>? length = distance != null && distance > 0
        ? {'miles': distance}
        : time != null && time > 0
            ? {'minutes': (time * 60).round()}
            : null;
    if (length == null) return {}; // both empty - the server asks
    return lengthTyped
        ? {'length': length}
        : {'usual_minutes': length['minutes']};
  }

  /// The boxes as the plan has it
  void _showLength() {
    final num? distance = fields?['miles'], minutes = fields?['minutes'];
    plannedMiles = distance == null ? '' : '${distance.round()}';
    plannedHours = distance != null || minutes == null
        ? ''
        : (minutes / 60).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  }

  // ---- another of the places to stop -----------------------------------------

  bool changingStop = false;

  /// What the user should know after changing a stop ('' nothing)
  String stopNote = '';

  /// Whether a stop has been changed - the time, distance and roads shown are
  /// still the first route's
  bool stopsChanged = false;

  /// The title, summary and details for each set of stops there's been, so
  /// going back to one brings its words back (and nothing is written twice)
  final Map<String, List<String>> _wordings = {};

  /// The words as Drives last wrote them - the user's own aren't replaced
  List<String> _written = [];

  /// The stop [choice] would take the place of: one of the same kind, the
  /// nearest to it along the trip - or null, and it's an extra stop
  Map? stopFor(Map choice) {
    List same = [
      for (Map stop in trip['stops'] ?? [])
        if (stop['kind'] == choice['kind']) stop
    ];
    if (same.isEmpty) return null;
    double apart(Map stop) =>
        (((stop['along'] ?? 0) as num) - ((choice['along'] ?? 0) as num))
            .abs()
            .toDouble();
    return same.reduce((a, b) => apart(a) <= apart(b) ? a : b);
  }

  String _stopsKey() =>
      ([for (Map stop in trip['stops'] ?? []) '${stop['name']}']..sort())
          .join('|');

  List<String> _words() {
    CurrentTripItem current = CurrentTripItem();
    return [current.title, current.subTitle, current.body];
  }

  void _setWords(List<String> words) {
    CurrentTripItem current = CurrentTripItem();
    current.title = words[0];
    current.subTitle = words[1];
    current.body = words[2];
  }

  /// One of the other places to stop, chosen in its tile: it takes the stop's
  /// place, the route is drawn again and the description follows
  Future<void> stopAt(Map choice) async {
    CurrentTripItem current = CurrentTripItem();
    if (changingStop || result == null || !current.aiSuggestion) return;
    changingStop = true;
    stopNote = '';
    notifyListeners();
    try {
      Map? old = stopFor(choice);
      String before = _stopsKey();
      bool moved = await current.changeStop(
          from: old == null ? null : Point(old['lng'], old['lat']),
          fromName: old?['name'] ?? '',
          to: _stopPoint(choice));
      if (!moved) {
        stopNote = "Couldn't route to ${choice['name']} - try again.";
        return;
      }
      _wordings[before] = _words();
      _swap(old, choice);
      stopsChanged = true;
      await _showCandidates();
      await _reword(old);
    } finally {
      changingStop = false;
      notifyListeners();
    }
  }

  /// A stop taken out of the trip, and made one of the other places to stop
  /// - to put back if they change their mind. The route no longer goes
  /// through it, and the description follows.
  Future<void> removeStop(Map stop) async {
    CurrentTripItem current = CurrentTripItem();
    if (changingStop || result == null || !current.aiSuggestion) return;
    changingStop = true;
    stopNote = '';
    notifyListeners();
    try {
      String before = _stopsKey();
      bool done = await current.changeStop(
          from: Point(stop['lng'], stop['lat']), fromName: stop['name'] ?? '');
      if (!done) {
        stopNote = "Couldn't take ${stop['name']} out - try again.";
        return;
      }
      _wordings[before] = _words();
      Map planned = result!['trip'];
      planned['stops'] = [
        for (var s in planned['stops'] ?? [])
          if (s['id'] != stop['id']) s
      ];
      planned['choices'] = [stop, ...planned['choices'] ?? []];
      planned['waypoints'] = [
        for (var w in planned['waypoints'] ?? [])
          if (w['id'] != stop['id']) w
      ];
      checksWithout(planned['checks'] ?? [], stop);
      stopsChanged = true;
      await _showCandidates();
      await _reword(stop);
    } finally {
      changingStop = false;
      notifyListeners();
    }
  }

  /// [stop] taken out of what was ticked off. A list of places keeps the
  /// others; what's left with nothing remembers the kind it's now without
  @visibleForTesting
  static void checksWithout(List checks, Map stop) {
    final String name = '${stop['name']}';
    for (var check in checks) {
      final String got = '${check['got']}';
      if (!got.contains(name)) continue;
      final List<String> others = got.contains(', about ')
          ? []
          : [
              for (String other in got.split(', '))
                if (other != name) other
            ];
      if (others.isNotEmpty) {
        check['got'] = others.join(', ');
      } else {
        check['got'] = 'none now - you took $name out';
        check['ok'] = false;
        check['without'] = stop['kind'];
      }
    }
  }

  // how a check for a stop starts - as the server words it (plan.py)
  static const Map<String, String> _stopWords = {
    'pub': 'A pub',
    'cafe': 'A café',
    'restaurant': 'A restaurant',
    'picnic': 'A picnic spot',
    'fuel': 'Fuel',
    'toilets': 'Toilets',
  };

  /// [stop] added where there was none of its kind: whatever was waiting for
  /// one is ticked off again
  @visibleForTesting
  static void checksWith(List checks, Map stop, dynamic minutes) {
    for (var check in checks) {
      final String wanted = '${check['wanted']}';
      final String words = _stopWords[stop['kind']] ?? '';
      final bool forStop = words.isNotEmpty && wanted.startsWith('$words ');
      if (check['without'] != stop['kind'] &&
          !(forStop && check['ok'] != true)) {
        continue;
      }
      final num? along = stop['along'];
      check['got'] = forStop && along != null && minutes is num
          ? '${stop['name']}, about ${(along * minutes).round()} min in'
          : '${stop['name']}';
      check['ok'] = true;
      check.remove('without');
    }
  }

  /// The suggestion as it is now: [choice] a stop, [old] one of the others
  void _swap(Map? old, Map choice) {
    Map planned = result!['trip'];
    planned['stops'] = [
      for (var stop in planned['stops'] ?? [])
        stop['id'] == old?['id'] && old != null ? choice : stop,
      if (old == null) choice,
    ];
    planned['choices'] = [
      for (var other in planned['choices'] ?? [])
        if (other['id'] != choice['id']) other else if (old != null) old,
    ];
    if (old == null) {
      checksWith(planned['checks'] ?? [], choice, planned['minutes']);
      return;
    }
    planned['waypoints'] = [
      for (var w in planned['waypoints'] ?? [])
        w['id'] == old['id']
            ? {
                'id': choice['id'],
                'name': choice['name'],
                'lat': choice['lat'],
                'lng': choice['lng']
              }
            : w
    ];
    for (var check in planned['checks'] ?? []) {
      check['got'] =
          '${check['got']}'.replaceAll('${old['name']}', '${choice['name']}');
    }
  }

  /// The words for the stops as they are now: those already written for them,
  /// or Write it for me's - unless the user has written their own
  Future<void> _reword(Map? old) async {
    CurrentTripItem current = CurrentTripItem();
    List<String>? had = _wordings[_stopsKey()];
    if (had != null) {
      _setWords(had);
      _written = had;
      return;
    }
    if (!listEquals(_words(), _written)) {
      stopNote = 'You have changed the description, so it has been left as '
          'you wrote it - check it still suits the new stop.';
      return;
    }
    notifyListeners(); // the route has changed - the words are on their way
    var (fields, problem) = await describeTrip(current);
    checkAllowance();
    if (!current.aiSuggestion || result == null) return; // moved on
    if (fields == null) {
      stopNote = "The description hasn't been rewritten for the new stop - "
          '${problem ?? 'change it yourself, or try again later.'}';
      return;
    }
    String name = '${old?['name'] ?? ''}';
    bool names(String words) => name.isNotEmpty && words.contains(name);
    current.body = fields['description'] ?? current.body;
    if (names(current.title)) current.title = fields['title'] ?? current.title;
    if (names(current.subTitle)) {
      current.subTitle = fields['summary'] ?? current.subTitle;
    }
    _written = _words();
  }

  /// A different trip for the same request, when this one isn't to their
  /// liking - the server is told where this one stopped
  Future<void> anotherRoute() => _start(changed: fields, unlike: [
        for (var stop in trip['stops'] ?? [])
          if (stop['name'] != null) '${stop['name']}'
      ]);

  /// Plans a trip from what the user typed
  Future<void> plan(String text) async {
    request = text.trim();
    fields = null;
    await _start();
  }

  /// Plans again with the chips as the user changed them - the request
  /// isn't read again
  Future<void> planAgain() => _start(changed: fields);

  void changeField(String name, dynamic value) {
    fields ??= {};
    fields![name] = value;
    edited = true;
    notifyListeners();
  }

  // ---- route preferences -----------------------------------------------------
  // The user's settings (Settings, and Auto-route's menu) go with each
  // request - what the request itself says wins. Once it's planned, the menu
  // changes that route alone.

  /// What's avoided according to the settings, by the plan's field names
  static Map<String, bool> get settingAvoids => {
        'avoid_motorways': Setup().avoidMotorways,
        'quiet_roads': Setup().avoidAroads,
        'avoid_ferries': Setup().avoidFerries,
        'avoid_tolls': Setup().avoidTollRoads,
      };

  /// What the router is to avoid: for Auto-route's suggestion, what it was
  /// planned with (the request may differ from the settings), so the app
  /// routes it as the planner measured it
  Map<String, bool> get routeAvoids {
    final dynamic planned = result?['understood'];
    if (planned is! Map || !CurrentTripItem().aiSuggestion) {
      return settingAvoids;
    }
    return {
      for (String field in settingAvoids.keys) field: planned[field] == true
    };
  }

  /// The settings as the API takes them
  Map<String, dynamic> get preferences => {
        'avoid_motorways': Setup().avoidMotorways,
        'avoid_main_roads': Setup().avoidAroads,
        'avoid_ferries': Setup().avoidFerries,
        'avoid_tolls': Setup().avoidTollRoads,
        'likes': {
          'historic': Setup().likeHistoric,
          'museums': Setup().likeMuseums,
          'nature': Setup().likeNature,
          'views': Setup().likeViews,
          'churches': Setup().likeChurches,
        },
      };

  /// Back to the request, e.g. to ask for something else
  void newRequest() {
    _poll?.cancel();
    status = PlannerStatus.idle;
    message = '';
    notifyListeners();
  }

  /// Asks the server for the user's allowance - when the panel opens, and
  /// after each plan is asked for
  Future<void> checkAllowance() async {
    if (Setup().jwt.isEmpty) return;
    try {
      http.Response response = await getWebData(
          uri: Uri.parse('$urlPlanner/allowance'), secure: true);
      refused(response.statusCode);
      if (response.statusCode != 200) {
        notifyListeners();
        return;
      }
      Map body = jsonDecode(response.body);
      allowance = Map<String, dynamic>.from(body['plan']);
      describeAllowance = Map<String, dynamic>.from(body['describe']);
      notifyListeners();
    } catch (e) {
      developer.log('PlannerService.checkAllowance(): ${e.toString()}',
          name: 'error');
    }
  }

  Future<void> _start(
      {Map<String, dynamic>? changed, List<String> unlike = const []}) async {
    if (request.isEmpty) return;
    _poll?.cancel();
    status = PlannerStatus.working;
    progress = 'Reading your request';
    message = '';
    notifyListeners();
    try {
      LatLng here = MapService().currentPosition;
      http.Response response = await postWebData(
          uri: Uri.parse('$urlPlanner/plan'),
          body: jsonEncode({
            'request': request,
            if (MapService().hasPosition) ...{
              'lat': here.latitude,
              'lng': here.longitude,
            },
            'preferences': preferences,
            if (changed != null)
              'fields': _toSend(changed)
            else ...{
              if (startPlace != null) 'start': placeToSend(startPlace),
              if (finishPlace != null) 'finish': placeToSend(finishPlace),
              ...lengthToSend,
            },
            if (unlike.isNotEmpty) 'unlike': unlike,
            // a round trip with no length: ask, rather than pick one
            'ask_length': true,
          }));
      Map body = response.body.isEmpty ? {} : jsonDecode(response.body);
      if (response.statusCode != 202) {
        if (response.statusCode == 429) checkAllowance();
        _end(
            PlannerStatus.failed,
            [401, 407, 408].contains(response.statusCode)
                ? 'Log in to use Auto-route'
                : body['msg'] ?? "Auto-route isn't available just now");
        return;
      }
      _jobId = body['id'];
      _polls = 0;
      checkAllowance();
      _poll = Timer.periodic(_pollEvery, (_) => _check());
    } catch (e) {
      developer.log('PlannerService._start(): ${e.toString()}', name: 'error');
      _end(PlannerStatus.failed,
          "Couldn't reach Auto-route - check your connection and try again");
    }
  }

  /// The user chose which of the places with a name they meant (key is
  /// start or finish). Once none is in doubt, it's planned.
  Future<void> choosePlace(String key, Map place) async {
    fields ??= {};
    fields![key] = {
      for (MapEntry entry in place.entries)
        if (!['options', 'unsure'].contains(entry.key)) entry.key: entry.value
    };
    if (status != PlannerStatus.choose) {
      edited = true; // Plan again
      notifyListeners();
    } else if (['start', 'finish']
        .any((key) => fields![key] is Map && fields![key]['unsure'] == true)) {
      notifyListeners();
    } else {
      await planAgain();
    }
  }

  /// How long a round trip is to be, asked before it's planned
  Future<void> chooseLength(int minutes) async {
    fields ??= {};
    fields!['minutes'] = minutes;
    fields!['miles'] = null;
    await planAgain();
  }

  /// The fields as the API takes them
  Map<String, dynamic> _toSend(Map<String, dynamic> changed) => {
        ...changed,
        'start': placeToSend(changed['start']),
        'finish': placeToSend(changed['finish']),
      };

  Future<void> _check() async {
    if (_checking) return;
    if (++_polls > _mostPolls) {
      _end(PlannerStatus.failed,
          'Auto-route is taking too long - please try again');
      return;
    }
    _checking = true;
    try {
      http.Response response = await getWebData(
          uri: Uri.parse('$urlPlanner/plan/$_jobId'), secure: true);
      if (response.statusCode != 200) return; // tried again next time
      Map<String, dynamic> job = jsonDecode(response.body);
      switch (job['status']) {
        case 'working':
          if ((job['progress'] ?? '') != progress) {
            progress = job['progress'] ?? progress;
            notifyListeners();
          }
        case 'done':
          _poll?.cancel();
          result = job['result'];
          fields = Map<String, dynamic>.from(result?['understood'] ?? {});
          edited = false;
          _showLength();
          status = PlannerStatus.done;
          await _showTrip();
          notifyListeners();
        case 'choose':
          _poll?.cancel();
          result = job['result'];
          fields = Map<String, dynamic>.from(result?['understood'] ?? {});
          edited = false;
          _showLength();
          status = PlannerStatus.choose;
          message = job['message'] ?? 'Which place did you mean?';
          notifyListeners();
        default:
          _end(
              job['status'] == 'refused'
                  ? PlannerStatus.refused
                  : PlannerStatus.failed,
              job['message'] ?? "Auto-route couldn't plan that trip");
      }
    } catch (e) {
      developer.log('PlannerService._check(): ${e.toString()}', name: 'error');
    } finally {
      _checking = false;
    }
  }

  void _end(PlannerStatus ended, String why) {
    _poll?.cancel();
    status = ended;
    message = why;
    notifyListeners();
  }

  // ---- the suggested trip --------------------------------------------------

  Future<void> _showTrip() async {
    Map<String, dynamic> suggested = trip;
    List<Waypoint> waypoints = [];
    for (Map w in suggested['waypoints'] ?? []) {
      if (w['great_road'] == true) {
        waypoints.add(Waypoint(point: Point(w['start'][1], w['start'][0])));
        waypoints.add(Waypoint(point: Point(w['end'][1], w['end'][0])));
      } else {
        waypoints.add(Waypoint(point: Point(w['lng'], w['lat'])));
      }
    }
    if (waypoints.length < 2) return;
    CurrentTripItem current = CurrentTripItem();
    await current.loadSuggestion(
      // A round trip ends where it starts - a revisit of the start
      waypoints: current.markRevisits(waypoints: waypoints),
      stops: [for (Map stop in suggested['stops'] ?? []) _stopPoint(stop)],
      // The trip's details, for the user to check when they save it
      title: suggested['title'] ?? 'Auto-route trip',
      subTitle: (suggested['tagline'] ?? '').toString().isNotEmpty
          ? suggested['tagline']
          : 'Planned with Auto-route',
      // the guide, if it wrote one; they can change it before they save
      body: (suggested['guide'] ?? '').toString().isNotEmpty
          ? suggested['guide']
          : suggested['summary'] ?? '',
    );
    _written = _words();
    _wordings.clear();
    stopsChanged = false;
    stopNote = '';
    MapService().leadingWidgetController.changeWidget(1);
    await _showCandidates();
    await _fitTrip(waypoints);
  }

  PointOfInterest _stopPoint(Map stop) => PointOfInterest(
        point: Point(stop['lng'], stop['lat']),
        type: poiTypeOf(stop['kind'] ?? ''),
        name: stop['name'] ?? '',
        description: describePlace(stop),
        score: (stop['rating'] ?? 0).toDouble(),
        scored: stop['ratings'] ?? 0,
      );

  /// Shows the whole trip in the part of the map the drawer doesn't cover
  Future<void> _fitTrip(List<Waypoint> waypoints) async {
    MapLibreMapController? controller = MapService().controller;
    if (controller == null) return;
    Iterable<num> lngs = waypoints.map((w) => w.point.x);
    Iterable<num> lats = waypoints.map((w) => w.point.y);
    // On a phone the drawer covers the whole map - put it away to show the
    // trip (its handle brings Auto-route back)
    if (compactWeb) MapService().sideDrawerController?.close();
    double side =
        kIsWeb ? MapService().sideDrawerController?.coverWidth ?? 0 : 0;
    double below =
        kIsWeb ? 0 : MapService().bottomDrawerController?.getHeight() ?? 0;
    try {
      await controller.animateCamera(CameraUpdate.newLatLngBounds(
          LatLngBounds(
              southwest: LatLng(
                  lats.reduce(min).toDouble(), lngs.reduce(min).toDouble()),
              northeast: LatLng(
                  lats.reduce(max).toDouble(), lngs.reduce(max).toDouble())),
          left: 40 + side,
          top: 100,
          right: 40,
          // and above the chips
          bottom: 40 + below + (kIsWeb ? 100 : 0)));
    } catch (e) {
      developer.log('PlannerService._fitTrip(): ${e.toString()}',
          name: 'error');
    }
  }

  /// The trip's been saved - it's the user's now
  Future<void> tripSaved() async {
    await _clearCandidates();
    result = null;
    status = PlannerStatus.idle;
    notifyListeners();
  }

  /// The trip's been cleared
  Future<void> reset() async {
    _poll?.cancel();
    await _clearCandidates();
    result = null;
    fields = null;
    startPlace = null;
    finishPlace = null;
    hours = usualHours;
    miles = '';
    lengthTyped = false;
    status = PlannerStatus.idle;
    message = '';
    notifyListeners();
  }

  // ---- the candidates: everything else the planner found -------------------

  static const String _source = 'planner-candidates';
  static const String _layer = 'planner-candidates-layer';
  bool _layerAdded = false;

  /// A new style drops runtime layers - see MapService().onStyleLoaded()
  Future<void> styleLoaded() async {
    _layerAdded = false;
    if (result != null && CurrentTripItem().aiSuggestion) {
      await _showCandidates();
    }
  }

  Future<void> _addLayer() async {
    MapLibreMapController? controller = MapService().controller;
    if (_layerAdded || controller == null) return;
    // Still there from before - e.g. a style loaded event that didn't
    // replace the style
    if ((await controller.getLayerIds()).contains(_layer)) {
      _layerAdded = true;
      return;
    }
    try {
      await controller.addGeoJsonSource(
          _source, {"type": "FeatureCollection", "features": []});
    } catch (_) {} // the source outlived its layer
    CircleLayerProperties circles = CircleLayerProperties(
      circleRadius: [
        Expressions.caseExpression,
        [Expressions.get, 'choice'],
        8,
        5
      ],
      circleColor: Setup().aiRouteColourHex(),
      circleOpacity: 0.55,
      circleStrokeColor: '#ffffff',
      circleStrokeWidth: 1.5,
    );
    try {
      // Under the trip's own markers
      await controller.addCircleLayer(_source, _layer, circles,
          belowLayerId: 'way-marker-layer', enableInteraction: false);
    } catch (_) {
      await controller.addCircleLayer(_source, _layer, circles,
          enableInteraction: false);
    }
    _layerAdded = true;
  }

  Future<void> _showCandidates() async {
    MapLibreMapController? controller = MapService().controller;
    if (controller == null) return;
    Map<String, dynamic> suggested = trip;
    Set onTrip = {
      for (Map place in [...?suggested['stops'], ...?suggested['waypoints']])
        place['id']
    };
    Set choices = {for (Map place in suggested['choices'] ?? []) place['id']};
    List<Map<String, dynamic>> features = [];
    for (int i = 0; i < candidates.length; i++) {
      Map place = candidates[i];
      if (onTrip.contains(place['id']) || place['lat'] == null) continue;
      features.add({
        "type": "Feature",
        "id": i,
        "geometry": {
          "type": "Point",
          "coordinates": [place['lng'], place['lat']]
        },
        "properties": {
          "choice": choices.contains(place['id']),
          "label": placeLabel(place),
        },
      });
    }
    try {
      await _addLayer();
      await controller.setGeoJsonSource(
          _source, {"type": "FeatureCollection", "features": features});
    } catch (e) {
      developer.log('PlannerService._showCandidates(): ${e.toString()}',
          name: 'error');
    }
  }

  Future<void> _clearCandidates() async {
    placeUnderCrosshair.value = null;
    if (!_layerAdded) return;
    try {
      await MapService().controller?.setGeoJsonSource(
          _source, {"type": "FeatureCollection", "features": []});
    } catch (_) {}
  }

  /// The candidate under the crosshair, in a line - shown under the
  /// crosshair (CreateTripStack), where the user is looking
  final ValueNotifier<String?> placeUnderCrosshair = ValueNotifier(null);

  /// A candidate under the crosshair, in a line - or null. The Status Bar
  /// shows it with what the chips will do there (MapService().onIdle()).
  /// The nearest, as dots can be close together - the first found was often
  /// its neighbour.
  Future<String?> candidateAt(MapLibreMapController controller) async {
    String? place;
    if (result != null && CurrentTripItem().aiSuggestion) {
      try {
        await _addLayer();
        LatLng target = controller.cameraPosition!.target;
        Point<num> centre = await controller.toScreenLocation(target);
        Rect rect = Rect.fromCenter(
            center: Offset(centre.x.toDouble(), centre.y.toDouble()),
            width: 24,
            height: 24);
        List features =
            await controller.queryRenderedFeaturesInRect(rect, [_layer], null);
        double away(feature) {
          List at = feature['geometry']['coordinates'];
          return (pow(at[0] - target.longitude, 2) +
                  pow(at[1] - target.latitude, 2))
              .toDouble();
        }

        if (features.isNotEmpty) {
          place = features.reduce(
              (a, b) => away(a) <= away(b) ? a : b)['properties']['label'];
        }
      } catch (e) {
        developer.log('PlannerService.candidateAt(): ${e.toString()}',
            name: 'error');
      }
    }
    placeUnderCrosshair.value = place;
    return place;
  }
}

/// The app's point of interest type for a kind of place the planner found
int poiTypeOf(String kind) => switch (kind) {
      'pub' => 1,
      'cafe' => 2,
      'castle' || 'historic' || 'church' || 'windmill' => 3,
      'museum' => 5,
      'viewpoint' || 'nature' || 'birdwatching' || 'village' => 0,
      _ => 8,
    };

/// What a place is and where - e.g. "pub, Croft"
String placeWhat(Map place) => [
      (place['what'] ?? place['kind'] ?? '').toString().replaceAll('_', ' '),
      place['town'] ?? '',
    ].where((part) => part.toString().isNotEmpty).join(', ');

/// A place in a line - its name, what it is and its rating
String placeLabel(Map place) {
  String rating = (place['ratings'] ?? 0) > 0
      ? ' ★${(place['rating'] ?? 0).toStringAsFixed(1)}'
      : '';
  return '${place['name'] ?? ''} (${placeWhat(place)})$rating';
}

/// Where a source is, for a link: example.co.uk
String sourceName(String url) =>
    (Uri.tryParse(url)?.host ?? url).replaceFirst(RegExp(r'^www\.'), '');

/// A stop's description: what it is, why AI assist chose it, its rating,
/// what users said, what's known about it and where that came from - kept
/// with the trip's point of interest when it's saved
String describePlace(Map place) {
  List<String> lines = [placeWhat(place)];
  if ((place['why'] ?? '').toString().isNotEmpty) {
    lines.add('Chosen because: ${place['why']}');
  }
  int ratings = place['ratings'] ?? 0;
  if (ratings > 0) {
    lines.add('Rated ${(place['rating'] ?? 0).toStringAsFixed(1)} out of 5 '
        'by $ratings Drives user${ratings == 1 ? '' : 's'}');
  }
  if ((place['description'] ?? '').toString().isNotEmpty) {
    lines.add(place['description']);
  }
  for (Map review in place['reviews'] ?? []) {
    lines.add('"${review['comment']}"');
  }
  if ((place['story'] ?? '').toString().isNotEmpty) {
    lines.add(place['story']);
    for (Map source in place['sources'] ?? []) {
      lines.add('Source: ${source['url']}');
    }
  }
  if (place['wikipedia'] case Map wikipedia) {
    lines.add('${wikipedia['extract']} (From Wikipedia)');
  }
  lines.add(place['source'] == 'drives'
      ? 'From a trip a Drives user published.'
      : 'From OpenStreetMap.');
  return lines.join('\n');
}
