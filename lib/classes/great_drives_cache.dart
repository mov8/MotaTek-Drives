import 'dart:async';
import 'dart:convert';
import '/helpers/log.dart' as developer;
import 'dart:math';
import 'package:drives/constants.dart';
import 'package:flutter/foundation.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import '/models/other_models.dart';
import '/classes/classes.dart';
import '/services/services.dart';
import '/helpers/helpers.dart';

/// Implements the Great Drives page routes cache. The functionality that has it be implemented is:
///   Optimise the routes held im memory based on a fence, and zoom level 12, 10, 8, <=8
///   Only fetch just the records needed
///   Discard records only based on the fence
///   Uses a POST request to get records based on the current fence and zoom level
///   The fence should be intelligent, and based around the viewport coverage, and not just distance
///   https://moldstud.com/articles/p-understanding-spatial-relationships-in-mariadb-what-why-and-how-to-leverage-geospatial-data
///
/// If the user changes the zoom level or moves outside the fence
/// will have to hit the api:
///
///   If they move outside the fence - a complete refresh
///
///   If they zoom inside the fence the cache will have to be
///   updated:
///       If they are zooming in then low res lines will be saved, and
///       the visible high res ones loaded
///
///       If they are zooming out, but remain within the fence nothing
///       will have to be loaded, as all lines within the fence will
///       already be there.
///
/// Current zoom levels in Drives.py are
///     Zoom    Point density   Km /Shield
/// 1   > 12             100%            2
/// 2   >  5              10%           10
/// 3   >  0               1%          100
///
/// These are defined in the api drive.py 166 add_json()
///
/// Will implement a 3-D cache:
///   Each zoom level will have the current fence for that zoom stored
///   along with all the GeoJson objects
///
///   When zooming in should send all the exclude lines from the next level
///   to zoom to (if there are any)
///
///   When zooming out should exclude all the all the cached objects
///   from the higher density layers.
///

const zoomLower = 7.0;
const zoomUpper = 10.0;

/// The published trip picked out by the crosshair: its [uri], the [point] on
/// its route nearest the crosshair, and its [label] moved there
typedef PickedTrip = ({String uri, List<double> point, Map label});

/// The published trips on Published: fetched for an area round the map's
/// view (three times its size), at the line detail that suits the zoom, and
/// fetched again when the view leaves that area or the zoom changes level.
/// The drawer lists the trips on the part of the map that's in view, and
/// follows every move and zoom - it listed the whole fetched area, and kept
/// trips that had gone out of view until the zoom changed level.
class DrivesRequest {
  Function(int) onUpdated;
  Function(int, String)? onGetDownload;
  Function(int)? onGetDetails;
  ImageRepository? imageRepository;

  DrivesRequest({
    required this.onUpdated,
    this.onGetDetails,
    this.onGetDownload,
    this.imageRepository,
  });

  /// The area fetched, and the level of detail it was fetched at ('' none)
  Map<String, dynamic> _fence = {};
  String _level = '';

  /// What was fetched: the map's features, the trips, and each trip's
  /// extent [west, south, east, north] from its line
  List _features = [];
  List<TripItem> _trips = [];
  final Map<String, List<double>> _extents = {};

  /// Where each trip's label goes when nothing's in its way: its start
  final Map<String, List> _labelStarts = {};

  /// The trips the drawer lists now, by uri - it's only refilled when they
  /// change, so an open tile isn't closed by every move of the map
  List<String> _listed = [];

  /// Each fetch's number - a slower, older one is thrown away
  int _fetch = 0;

  /// The published trip whose details are open (MapService().
  /// showPublishedTrip()) - kept in the list while it's open
  String openTrip = '';

  /// After publishing: fetched again whatever the view
  void invalidate() => _level = '';

  /// [uri]'s trip has been rated: its label shows everyone's rating now,
  /// not the one fetched before
  Future<void> rated(String uri, double average, int count) async {
    bool changed = false;
    for (var feature in _features) {
      if (feature['group'] != 'shield') continue;
      final Map? properties = feature['properties'];
      if (properties == null || properties['uri'] != uri) continue;
      properties['rated'] = count;
      properties['rating'] = unratedStars(count, toStars(rating: average));
      changed = true;
    }
    if (!changed) return;
    try {
      await MapService().controller?.setGeoJsonSource("published-data",
          {"type": "FeatureCollection", "features": _features});
    } catch (e) {
      developer.log('rated(): ${e.toString()}', name: 'error');
    }
  }

  Future<void> update(
      {required LatLngBounds bounds,
      required double zoom,
      bool force = false}) async {
    String zLevel = level(zoom: zoom);
    if (force || zLevel != _level || outsideFence(bounds: bounds)) {
      int fetch = ++_fetch;
      Map<String, dynamic> fence = fenceFor(bounds);
      try {
        dynamic geoJson =
            await getGeoJson(boundingBox: fence, exclude: const [], zoom: zoom);
        if (fetch != _fetch) return; // a later one is on its way
        var jsonData = geoJson is String ? jsonDecode(geoJson) : null;
        if (jsonData is! Map) return; // not reached - tried again next time
        read(jsonData['features'] ?? []);
        placeLabels(bounds, zoom);
        _fence = fence;
        _level = zLevel;
        onUpdated(zoom.toInt());
        await MapService().controller!.setGeoJsonSource("published-data",
            {"type": "FeatureCollection", "features": _features});
        _listed = []; // refill the drawer - its trips are new objects
      } catch (e) {
        developer.log('Error using 3-DCache: ${e.toString()}', name: 'error');
        return;
      }
    } else if (placeLabels(bounds, zoom)) {
      await MapService().controller!.setGeoJsonSource("published-data",
          {"type": "FeatureCollection", "features": _features});
    }
    _showInDrawer(bounds);
  }

  /// The API's features: a 'line' and a 'shield' for each of a trip's
  /// routes. The trips come from their shields, once each.
  void read(List features) {
    _features = [];
    _trips = [];
    _extents.clear();
    _labelStarts.clear();
    // Each trip's line shares its id - its first point is the start
    Map<String, List> starts = {};
    for (var feature in features) {
      String id = '${feature['id']}';
      Map properties = feature['properties'] ?? {};
      if (feature['group'] == 'line' && feature['geometry'] != null) {
        List coordinates = feature['geometry']['coordinates'] ?? [];
        while (coordinates.isNotEmpty && coordinates.first is List) {
          if (coordinates.first.first is! List) break;
          coordinates = coordinates.first; // a MultiLineString
        }
        if (coordinates.isNotEmpty) {
          starts.putIfAbsent(id, () => coordinates.first);
        }
        List<double>? extent = _extentOf(properties);
        if (extent != null) {
          List<double>? had = _extents[id];
          _extents[id] = had == null
              ? extent
              : [
                  min(had[0], extent[0]),
                  min(had[1], extent[1]),
                  max(had[2], extent[2]),
                  max(had[3], extent[3]),
                ];
        }
      }
    }
    Set<String> labelled = {};
    // When each was published, to list the newest first
    final Map<String, String> when = {};
    for (var feature in features) {
      String id = '${feature['id']}';
      // Its trip, for a tap on the route or label - MapLibre on the web
      // replaces text feature ids with numbers
      (feature['properties'] ??= {})['uri'] = id;
      // The user's colour for published trips, line and label - the API's
      // is always purple, and Setup's choice did nothing
      feature['properties']['color'] = Setup().publishedTripColourHex();
      if (feature['group'] != 'shield') {
        _features.add(feature);
        continue;
      }
      // One label per trip, at its start - the API sends a point every mile
      // or so along each route, which crowded the map with the same label
      if (!labelled.add(id)) continue;
      List points = feature['geometry']?['coordinates'] ?? [];
      List? start = starts[id] ??
          (points.isNotEmpty && points.first is List ? points.first : null);
      if (start != null) {
        feature['geometry'] = {'type': 'Point', 'coordinates': start};
        _labelStarts[id] = start;
      }
      Map properties = feature['properties'];
      when[id] = _publishedAt(properties);
      if (!_extents.containsKey(id)) {
        List<double>? extent = _extentOf(properties);
        if (extent != null) _extents[id] = extent;
      }
      _trips.add(TripItem.from3DCache(
          map: Map<String, dynamic>.from(properties), uri: id)
        ..startPoint = starts[id] ?? const []);
      // the label's stars - none until it's rated
      properties['rating'] =
          unratedStars(properties['rated'], properties['rating']);
      _features.add(feature);
    }
    // Newest first: titles start with a place, "The" or "A", and there can be
    // many with the map zoomed out
    final Map<String, int> sent = {
      for (int i = 0; i < _trips.length; i++) _trips[i].uri: i
    };
    _trips.sort((a, b) {
      final int order = (when[b.uri] ?? '').compareTo(when[a.uri] ?? '');
      return order != 0 ? order : sent[a.uri]!.compareTo(sent[b.uri]!);
    });
  }

  /// When a trip was published, to sort by: published_at (a date and time),
  /// or from published (dd/mm/yyyy) with a server that doesn't send it yet
  String _publishedAt(Map properties) {
    final String at = '${properties['published_at'] ?? ''}';
    if (at.isNotEmpty) return at;
    final List<String> date = '${properties['published'] ?? ''}'.split('/');
    return date.length == 3 ? '${date[2]}-${date[1]}-${date[0]}' : '';
  }

  /// About how big a label is, in pixels
  static const double _labelWidth = 190, _labelHeight = 175;

  /// Trips that start near each other had their labels on top of each other,
  /// and the map draws only one of them. A label that would be over an
  /// earlier one goes further along its own trip, where it's in view and
  /// clear; with nowhere clear it stays at the start. True if any moved.
  bool placeLabels(LatLngBounds bounds, double zoom) {
    final double perPixel = 360 / (512 * pow(2, zoom));
    final double middle =
        (bounds.southwest.latitude + bounds.northeast.latitude) / 2;
    final double stretch = 1 / cos(middle * pi / 180);
    final List<List> placed = [];
    bool clear(List point) => !placed.any((other) =>
        (point[0] - other[0]).abs() / perPixel < _labelWidth &&
        (point[1] - other[1]).abs() * stretch / perPixel < _labelHeight);
    bool moved = false;
    for (var feature in _features) {
      if (feature['group'] != 'shield') continue;
      final String uri = '${feature['properties']?['uri']}';
      final List? start = _labelStarts[uri];
      if (start == null) continue;
      List at = start;
      if (!clear(start)) {
        at = _along(uri, 40 * perPixel).firstWhere(
            (point) => _isIn(bounds, point) && clear(point),
            orElse: () => [for (var v in start) (v as num).toDouble()]);
      }
      placed.add(at);
      if (!listEquals(feature['geometry']?['coordinates'], at)) {
        feature['geometry'] = {'type': 'Point', 'coordinates': at};
        moved = true;
      }
    }
    return moved;
  }

  /// A trip's label for when it's picked out without being under the
  /// crosshair (it's open in the list): where it is, if that's in view,
  /// else on the part of the trip nearest the middle of the view
  PickedTrip? labelOf(String uri, LatLngBounds bounds) {
    for (var feature in _features) {
      if (feature['group'] != 'shield' ||
          feature['properties']?['uri'] != uri) {
        continue;
      }
      List<double> at = [
        for (var value in feature['geometry']['coordinates'])
          (value as num).toDouble()
      ];
      if (!_isIn(bounds, at)) {
        final double x =
            (bounds.southwest.longitude + bounds.northeast.longitude) / 2;
        final double y =
            (bounds.southwest.latitude + bounds.northeast.latitude) / 2;
        double nearest = double.infinity;
        final double step =
            (bounds.northeast.longitude - bounds.southwest.longitude) / 40;
        for (List<double> point in _along(uri, step)) {
          final double away =
              (pow(point[0] - x, 2) + pow(point[1] - y, 2)).toDouble();
          if (away < nearest && _isIn(bounds, point)) {
            nearest = away;
            at = point;
          }
        }
      }
      return (
        uri: uri,
        point: at,
        label: {
          ...feature,
          'geometry': {'type': 'Point', 'coordinates': at},
        }
      );
    }
    return null;
  }

  bool _isIn(LatLngBounds bounds, List point) =>
      point[0] >= bounds.southwest.longitude &&
      point[0] <= bounds.northeast.longitude &&
      point[1] >= bounds.southwest.latitude &&
      point[1] <= bounds.northeast.latitude;

  /// Points along a trip's line, no more than [step] degrees apart
  Iterable<List<double>> _along(String uri, double step) sync* {
    Iterable<List<double>> walk(List coordinates) sync* {
      if (coordinates.isEmpty) return;
      if (coordinates.first.first is List) {
        for (var part in coordinates) {
          yield* walk(part); // a MultiLineString
        }
        return;
      }
      for (int i = 0; i + 1 < coordinates.length; i++) {
        final List a = coordinates[i], b = coordinates[i + 1];
        final double length = sqrt(pow(b[0] - a[0], 2) + pow(b[1] - a[1], 2));
        final int pieces = max(1, (length / step).ceil());
        for (int piece = 0; piece <= pieces; piece++) {
          yield [
            a[0] + (b[0] - a[0]) * piece / pieces,
            a[1] + (b[1] - a[1]) * piece / pieces,
          ];
        }
      }
    }

    for (var feature in _features) {
      if (feature['group'] == 'line' && feature['properties']?['uri'] == uri) {
        yield* walk(feature['geometry']?['coordinates'] ?? const []);
      }
    }
  }

  List<double>? _extentOf(Map properties) {
    List values = [
      properties['min_lon'],
      properties['min_lat'],
      properties['max_lon'],
      properties['max_lat']
    ];
    if (values.any((v) => v is! num)) return null;
    return [for (var v in values) (v as num).toDouble()];
  }

  /// How near the crosshair a route must be to be picked out, in pixels (a
  /// route is only a few wide)
  static const double _reach = 12;

  /// The trip whose route is under the crosshair - [target], the middle of
  /// the map at [zoom] - or null. The nearest, if more than one; but where
  /// routes share a road [current], the one picked out already, stays.
  PickedTrip? tripAt(LatLng target, double zoom, {String current = ''}) {
    // Degrees of longitude to a logical pixel (512px tiles). A degree of
    // latitude covers more pixels, the further from the equator.
    final double perPixel = 360 / (512 * pow(2, zoom));
    final double stretch = 1 / cos(target.latitude * pi / 180);
    List<double> onScreen(List point) => [
          (point[0] - target.longitude) / perPixel,
          (point[1] - target.latitude) * stretch / perPixel,
        ];

    // Each trip's nearest approach: how far, and where
    final Map<String, ({double away, List<double> point})> near = {};
    void measure(String uri, List coordinates) {
      if (coordinates.isEmpty) return;
      if (coordinates.first.first is List) {
        for (var part in coordinates) {
          measure(uri, part); // a MultiLineString
        }
        return;
      }
      for (int i = 0; i + 1 < coordinates.length; i++) {
        final List a = coordinates[i], b = coordinates[i + 1];
        final List<double> from = onScreen(a), to = onScreen(b);
        final double dx = to[0] - from[0], dy = to[1] - from[1];
        final double length = dx * dx + dy * dy;
        // how far along the stretch is nearest the crosshair, 0 to 1
        final double along = length == 0
            ? 0
            : (-(from[0] * dx + from[1] * dy) / length).clamp(0.0, 1.0);
        final double x = from[0] + along * dx, y = from[1] + along * dy;
        final double away = sqrt(x * x + y * y);
        if (away <= _reach && away < (near[uri]?.away ?? double.infinity)) {
          near[uri] = (
            away: away,
            point: [
              a[0] + along * (b[0] - a[0]),
              a[1] + along * (b[1] - a[1]),
            ]
          );
        }
      }
    }

    for (var feature in _features) {
      if (feature['group'] == 'line') {
        measure('${feature['properties']?['uri']}',
            feature['geometry']?['coordinates'] ?? const []);
      }
    }
    if (near.isEmpty) return null;
    String uri =
        near.keys.reduce((a, b) => near[b]!.away < near[a]!.away ? b : a);
    // within a pixel or two of the nearest, it's the same road
    if (near.containsKey(current) &&
        near[current]!.away <= near[uri]!.away + 2) {
      uri = current;
    }
    for (var feature in _features) {
      if (feature['group'] == 'shield' &&
          feature['properties']?['uri'] == uri) {
        final List<double> point = near[uri]!.point;
        return (
          uri: uri,
          point: point,
          label: {
            ...feature,
            'geometry': {'type': 'Point', 'coordinates': point},
          }
        );
      }
    }
    return null;
  }

  /// The trips on the part of the map in view (and the open one)
  List<TripItem> inView(LatLngBounds bounds) => [
        for (TripItem trip in _trips)
          if (trip.uri == openTrip || _overlaps(_extents[trip.uri], bounds))
            trip
      ];

  bool _overlaps(List<double>? extent, LatLngBounds bounds) {
    if (extent == null) return true; // can't tell
    return extent[0] <= bounds.northeast.longitude &&
        extent[2] >= bounds.southwest.longitude &&
        extent[1] <= bounds.northeast.latitude &&
        extent[3] >= bounds.southwest.latitude;
  }

  void _showInDrawer(LatLngBounds bounds) {
    // Only over the trip list - not a form or anything else the user opened
    // there (it was replaced by the trips as the map moved). It catches up
    // when the list is back.
    BottomDrawerItems? showing = kIsWeb
        ? MapService().sideDrawerController?.content
        : MapService().bottomDrawerController?.content;
    if (![BottomDrawerItems.drives, BottomDrawerItems.none, null]
        .contains(showing)) {
      _listed = [];
      return;
    }
    List<TripItem> trips = inView(bounds);
    List<String> uris = [for (TripItem trip in trips) trip.uri];
    if (listEquals(uris, _listed)) return;
    _listed = uris;
    if (kIsWeb) {
      MapService()
          .sideDrawerController
          ?.setContent(content: BottomDrawerItems.drives, drawerItems: trips);
    } else {
      // The user opens the drawer to see them
      MapService().bottomDrawerController?.setContent(
          content: BottomDrawerItems.drives, drawerItems: trips, open: false);
    }
  }

  String level({required double zoom}) {
    if (zoom >= zoomUpper) {
      return 'upper';
    } else if (zoom > zoomLower) {
      return 'middle';
    }
    return 'lower';
  }

  bool outsideFence({required LatLngBounds bounds}) {
    if (_fence.isEmpty) return true;
    return bounds.southwest.longitude < _fence["sw"]["lng"] ||
        bounds.southwest.latitude < _fence["sw"]["lat"] ||
        bounds.northeast.longitude > _fence["ne"]["lng"] ||
        bounds.northeast.latitude > _fence["ne"]["lat"];
  }

  /// The area to fetch: the view with a view's width and height added all
  /// round
  Map<String, dynamic> fenceFor(LatLngBounds bounds) {
    double lngSpan =
        (bounds.southwest.longitude - bounds.northeast.longitude).abs();
    double latSpan =
        (bounds.northeast.latitude - bounds.southwest.latitude).abs();
    return {
      "sw": {
        "lng": bounds.southwest.longitude - lngSpan,
        "lat": bounds.southwest.latitude - latSpan
      },
      "ne": {
        "lng": bounds.northeast.longitude + lngSpan,
        "lat": bounds.northeast.latitude + latSpan
      }
    };
  }
}
