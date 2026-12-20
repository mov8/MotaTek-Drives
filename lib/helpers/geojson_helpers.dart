import 'dart:convert';
import 'dart:math';
import '/helpers/log.dart' as developer;
import '../classes/classes.dart';
import '../models/models.dart';
import '../constants.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

/// saveMyTrip saves a complete trip locally
/// All lists should be stored in SQLite as strings using jsonEncode()
///
/// {'uri': '0203023..', 'title': 'Drive name', 'sub_title': 'Drive sub_title',
/// 'body': 'Drive description', 'added': '01/01/2006', 'score': 5,
/// 'scored': 0, 'distance': 125, 'downloads': 0, 'author_uri': '',
/// 'author': 'James Seddon',
/// 'ne': [-0.765, 51.9879], 'sw':[-0.765, 51.9879],
/// 'routes':[
///   {'uri': '98018...',
///     'lines': {'type': 'LineString', 'coordinates':[[-0.765, 51.9879], [-0.7654, 519978], ...]},
///     'shields': {'type': 'MultiPoint', 'coordinates': [[-0.765, 51.9879], [-0.7654, 519978], ...]}},
///   ],
/// 'good_roads':[
///   {'uri': '98018...', 'point_of_interest_id': '98018...', 'ne': [-0.765, 51.9879], 'sw':[-0.765, 51.9879],
///     'lines': {'type': 'LineString', 'coordinates':[[-0.765, 51.9879], [-0.7654, 519978], ...]},
///     'shields': {'type': 'MultiPoint', 'coordinates': [[-0.765, 51.9879], [-0.7654, 519978], ...]}},
///   ],
/// 'maneuvers':[
///   {'uri': '98018...',
///     'road_from': 'jkhk', 'road_to': 'hkkkjh', 'bearing_before': 45,
///     'bearing_after': 67, 'point': {'type': 'Point', 'coordinates': [-0.5454, 54.3]},
///     'modifier': 'left', 'type': 'roundabout',
///     'distance': 12.6,
///     'point': }, {...}
///  ],
/// 'points_of_interest':[
///   {'uri': '98018...', 'type': 12, 'name': 'start', 'description': 'hgjghj',
///   'images': [], 'point': {'type': 'Point', 'coordinates': [-0.65, 51.23]},
///   'score': 5, 'scored': 0, 'comment': ' '}, {...}
///   ]
/// }

/// GeoJSON considerations:
/// Each source should be tied to a single FeatureCollection so that only the data that has
/// been changed is updated on the map
/// All api data changes on zoom and bounding box
/// Waypoints can change when a waypoint is highlighted without changing user-route
/// User-routes
/// Driving data - driven route and followers
///
///   Data                  Source                    Flutter geoJSON List      Flutter data        Drives route
///   ====                  ======                    ====================      =============       ============
///   api-routes            route-data                routeDataGEOJSON          routes              Great Drives
///   api-goodRoads         route-data                routeDataGEOJSON          routes              Great Drives / My Trip
///   waypoints             waypoint-data             waypointsGEOJSON          waypoints           My Trip
///   edited-routes         user-data                 userRouteGEOJSON          routes              My Trip
///   edited-goodRoads      goodRoad-data             goodRoadsGEOJSON          goodRoads           My Trip
///   points of interest    point-of-interest-data    pointsOfInterestGEOJSON   pointsOfInterest    My Tri
///
/// Should have two methods for each FeatureCollection
///   1 updateFeatures()
///       Flutter list is cleared
///       Flutter list is generated
///       geoJSON FeatureList is generated
///       MapLibre FeatureList is updated
///   2 addFeature()
///       feature is added to the Flutter List
///       feature geoJSON is regenerated
///       LibreMap is updated with just adding the feature
///

/// stateFilter() is to allow features to be hidden if the TripState is inappropriate
/// The geoJson has 4 possible state properties that matches a TripState.name where
/// the filtered item should be exposed.

List tripStateFilter({TripState tripState = TripState.none}) {
  List filter = [
    "any", // <- any conditions must be met so NOT "all"
    [
      "==",
      ["get", "trip-state-1"], // <- option 1
      tripState.name
    ],
    [
      "==",
      ["get", "trip-state-2"], // <- option 2
      tripState.name
    ],
    [
      "==",
      ["get", "trip-state-3"], // <- option 3
      tripState.name
    ],
    [
      "==",
      ["get", "trip-state-4"], // <- option 4 - a saved trip, e.g. from My Trips
      tripState.name
    ]
  ];
  return filter;
}

/// The sources the app fills - the trips, their waypoints and points of
/// interest - as against the map's own (motatek_uk)
const List<String> appSources = [
  'published-data',
  'route-data',
  'good-road-data',
  'user-data',
  'streamed-data',
  'waypoint-data',
  'good-road-waypoint-data',
  'point-of-interest-data',
];

/// The source and layers for a trip opened on Published - its waypoints and
/// points of interest - added to the style here, as the style may become the
/// user's own (see waypointsAbovePointsOfInterest())
const String publishedTripSource = 'published-trip-data';
const String publishedTripWaypoints = 'published-trip-waypoints';
const String publishedTripPointsOfInterest =
    'published-trip-points-of-interest';

/// Published: the trip under the crosshair - its label, on a source of its
/// own so it can be put where the crosshair is, and the layers that make its
/// route stand out (see publishedHighlightLayers())
const String publishedHighlightSource = 'published-highlight-data';
const String publishedHighlightLabel = 'published-highlighted-label';
const String publishedHighlightEdge = 'published-highlight-edge';
const String publishedHighlightGap = 'published-highlight-gap';
const String publishedHighlightLine = 'published-highlight-line';

/// The layers showing which trip's route they are, on 'published-data'
const List<String> publishedHighlightLineLayers = [
  publishedHighlightEdge,
  publishedHighlightGap,
  publishedHighlightLine,
];

/// A line [extra] pixels wider than the picked out trip's - which is a little
/// wider than the style's published lines
List _highlightWidth(double extra) => [
      'interpolate',
      ['linear'],
      ['zoom'],
      10,
      [
        '+',
        [
          '*',
          ['get', 'width'],
          2
        ],
        extra
      ],
      13,
      [
        '+',
        [
          '*',
          ['get', 'width'],
          3.5
        ],
        extra
      ],
    ];

/// Adds what picks out the trip under the crosshair on Published:
///  - its route drawn again above every other, in the trips' colour with a
///    white then a dark edge, so it shows whatever colour the user has chosen
///    (the style's glow was faint, and under the other routes). Their filters
///    - none at first - are set as the map moves.
///  - a label layer like the trips', always drawn and above theirs, with one
///    feature: that trip's label, on its route at the crosshair - so it's in
///    view wherever the trip starts (publishedHighlightSource).
String publishedHighlightLayers(String style) {
  try {
    Map<String, dynamic> parsed = jsonDecode(style);
    List layers = parsed['layers'];
    int at = layers.indexWhere((l) => l['id'] == 'route-marker-layer');
    if (at < 0) return style;
    parsed['sources'][publishedHighlightSource] = {
      'type': 'geojson',
      'data': {'type': 'FeatureCollection', 'features': []},
    };
    Map copy = jsonDecode(jsonEncode(layers[at]))
      ..['id'] = publishedHighlightLabel
      ..['source'] = publishedHighlightSource
      ..remove('minzoom') // at any zoom
      ..['filter'] = [
        "==",
        ["get", "group"],
        "shield"
      ];
    copy['layout'] = {
      ...?copy['layout'],
      'icon-allow-overlap': true,
      'text-allow-overlap': true,
      // and takes no space from the others: the map dropped every label near
      // it, so only the picked trip's showed
      'icon-ignore-placement': true,
      'text-ignore-placement': true,
      'icon-padding': 0,
      'symbol-avoid-edges': false,
    };
    layers.insert(at + 1, copy);

    int routes =
        layers.indexWhere((l) => l['id'] == 'planned_routes_highlighted');
    if (routes >= 0) {
      Map line(String id, Object colour, double extra) => {
            'id': id,
            'type': 'line',
            'source': 'published-data',
            'filter': publishedHighlightFilter(const [], 'line'),
            'layout': {'line-cap': 'round', 'line-join': 'round'},
            'paint': {
              'line-color': colour,
              'line-width': _highlightWidth(extra),
            },
          };
      layers.insertAll(routes + 1, [
        line(publishedHighlightEdge, '#011D33', 8),
        line(publishedHighlightGap, '#FFFFFF', 4),
        line(publishedHighlightLine, ['get', 'color'], 0),
      ]);
    }
    return jsonEncode(parsed);
  } catch (_) {
    return style;
  }
}

/// The trips' labels on Published, all but [highlighted]'s - and the
/// filters for the highlighted trips' label and their routes' glow
List publishedLabelsFilter(List<String> highlighted) => [
      "all",
      [
        "==",
        ["get", "group"],
        "shield"
      ],
      [
        "!",
        [
          "in",
          ["get", "uri"],
          ["literal", highlighted]
        ]
      ],
    ];

List publishedHighlightFilter(List<String> highlighted, String group) => [
      "all",
      [
        "==",
        ["get", "group"],
        group
      ],
      [
        "in",
        ["get", "uri"],
        ["literal", highlighted]
      ],
    ];

/// The great roads and points of interest in published trips, on Explore -
/// their source and layers (see publishedPlaceLayers())
const String publishedPlacesSource = 'published-places-data';
const String publishedGreatRoads = 'published-great-roads';
const String publishedPlaces = 'published-places';

/// The map style as the app needs it, from the server's - see each change:
/// waypointsBelowShields(), routeLayers(), publishedTripLayers(),
/// publishedHighlightLayers(), publishedPlaceLayers()
String appStyle(String style) => publishedPlaceLayers(publishedHighlightLayers(
    publishedTripLayers(routeLayers(waypointsBelowShields(style)))));

/// What others have published, shown on Explore so a trip can be planned
/// along it - only the great roads and points of interest, not the trips'
/// routes (a trip can be downloaded for those). A great road is a line like
/// the trip's own, a little see-through and under the trip being planned; its
/// shield, like the other points of interest's, is a copy of the trip's
/// shield layer. Under the trip's own, which have first claim on the space.
/// On a source of their own, as the others are the trip's.
String publishedPlaceLayers(String style) {
  try {
    Map<String, dynamic> parsed = jsonDecode(style);
    List layers = parsed['layers'];
    Map? find(String id) =>
        layers.firstWhere((l) => l['id'] == id, orElse: () => null);
    Map? greatRoads = find('published_good_roads');
    Map? shields = find('point-of-interest-shield-layer');
    if (greatRoads == null || shields == null) return style;
    parsed['sources'][publishedPlacesSource] = {
      'type': 'geojson',
      'data': {'type': 'FeatureCollection', 'features': []},
    };
    Map copy(Map layer, String id, String group) =>
        jsonDecode(jsonEncode(layer))
          ..['id'] = id
          ..['source'] = publishedPlacesSource
          ..['filter'] = [
            "==",
            ["get", "group"],
            group
          ];
    Map line = copy(greatRoads, publishedGreatRoads, 'line');
    line['layout'] = {
      ...?line['layout'],
      'line-cap': 'round',
      'line-join': 'round',
    };
    // wider than a trip's, or it passed for the road under it
    line['paint'] = {
      ...?line['paint'],
      'line-opacity': 0.7,
      'line-width': [
        'interpolate',
        ['linear'],
        ['zoom'],
        8,
        4,
        14,
        8
      ],
    };
    Map places = copy(shields, publishedPlaces, 'point_of_interest');
    // when shields crowd, a point of interest keeps its place over a road's
    // (the lower number is placed first)
    places['layout'] = {
      ...?places['layout'],
      'symbol-sort-key': ['get', 'sort'],
    };
    layers.insert(layers.indexOf(shields), places);
    int at = layers.indexWhere((l) => l['id'] == 'planned_routes');
    layers.insert(at < 0 ? layers.length : at, line);
    return jsonEncode(parsed);
  } catch (_) {
    return style;
  }
}

/// publishedPlacesSource's features, from the API's published great roads
/// ([roads]) and points of interest ([points]): the roads' lines, each with
/// its shields along it (as a trip's labels are - the road can be long, and
/// one shield would be off the screen), and a shield for each other point of
/// interest. Not waypoints, starts and ends, which are only parts of a trip.
List<Map<String, dynamic>> publishedPlacesToGeoJson(List roads, List points) {
  const List<int> partsOfATrip = [12, 14, 16, 17, 18, 19];
  const int greatRoad = 13; // its shields are the road's own, above
  List<Map<String, dynamic>> features = [];
  for (var road in roads) {
    Map properties = road['properties'] ?? {};
    if (!['line', 'shield'].contains(properties['group'])) continue;
    final bool line = properties['group'] == 'line';
    features.add({
      ...Map<String, dynamic>.from(road),
      'properties': {
        ...Map<String, dynamic>.from(properties),
        'color': Setup().goodRouteColourHex(),
        // what a tap on it finds (see MapService.exploreOnTap())
        'kind': 'road',
        'uri': 'road:${road['id']}',
        // drawn by the points of interest's layer, after theirs (see
        // publishedPlaceLayers()) - a road's shield gives way to them
        if (!line) 'group': 'point_of_interest',
        if (!line) 'sort': 1,
        if (!line) 'rated': properties['rated'] ?? 0,
      },
    });
  }
  for (var point in points) {
    Map properties = point['properties'] ?? {};
    int type = int.tryParse('${properties['type']}') ?? -1;
    if (type < 0 || type == greatRoad || partsOfATrip.contains(type)) continue;
    var geometry = point['geometry'];
    features.add({
      'type': 'Feature',
      'geometry': geometry is String ? jsonDecode(geometry) : geometry,
      'properties': {
        'group': 'point_of_interest',
        'kind': 'point',
        'uri': 'point:${properties['uri']}',
        'type': type,
        'description': properties['description'] ?? '',
        'author': properties['author'] ?? '',
        'name': properties['name'] ?? '',
        'rating': properties['rating'] ?? '',
        'rated': properties['rated'] ?? 0,
        'sort': 0,
        'color': type == 13
            ? Setup().goodRouteColourHex()
            : Setup().pointOfInterestColourHex(),
      },
    });
  }
  return features;
}

/// [features] as they are to be drawn for the view - [south], [west], [north]
/// and [east]: a great road has one shield, the one of its own nearest the
/// middle of the view (the server gives several along its length), and none
/// when none is in view. Published by more than one trip, it's still one road:
/// the same name is one shield, and none if it's in [shown] (the names of the
/// trip's own, in lower case). The others are as they were.
List<Map<String, dynamic>> shieldsForView(List<Map<String, dynamic>> features,
    {required double south,
    required double west,
    required double north,
    required double east,
    Set<String> shown = const {}}) {
  double lat = (south + north) / 2, lng = (west + east) / 2;
  List<Map<String, dynamic>> out = [];
  // each road's nearest shield so far: how far, and where it is in out
  final Map<Object, (double, int)> roads = {};
  for (Map<String, dynamic> feature in features) {
    Map geometry = feature['geometry'] ?? {};
    if (geometry['type'] != 'MultiPoint') {
      out.add(feature);
      continue;
    }
    final Map properties = feature['properties'] ?? {};
    final String name = '${properties['name'] ?? ''}'.trim().toLowerCase();
    if (name.isNotEmpty && shown.contains(name)) continue;
    final Object road = name.isNotEmpty
        ? name
        : properties['uri'] ?? feature['id'] ?? feature;
    for (List point in geometry['coordinates'] ?? []) {
      double x = (point[0] as num).toDouble(), y = (point[1] as num).toDouble();
      if (x < west || x > east || y < south || y > north) continue;
      double away = (x - lng) * (x - lng) + (y - lat) * (y - lat);
      final (double, int)? best = roads[road];
      if (best != null && away >= best.$1) continue;
      final Map<String, dynamic> shield = {
        ...feature,
        'geometry': {'type': 'Point', 'coordinates': point},
      };
      roads[road] = (away, best?.$2 ?? out.length);
      best == null ? out.add(shield) : out[best.$2] = shield;
    }
  }
  return out;
}

/// A label's shield, in its feature's own colour - nearly solid, so the text
/// on it is read against that colour rather than the map showing through
const List labelShieldColour = [
  'let',
  'rgba',
  [
    'to-rgba',
    ['get', 'color']
  ],
  [
    'rgba',
    [
      'at',
      0,
      ['var', 'rgba']
    ],
    [
      'at',
      1,
      ['var', 'rgba']
    ],
    [
      'at',
      2,
      ['var', 'rgba']
    ],
    0.9
  ],
];

/// Black text on a light shield, white on a dark one, by the colour's
/// brightness - the users choose the colours, so it can't be fixed. (The
/// style's waypoint numbers choose theirs the same way.)
const List labelTextColour = [
  'let',
  'rgba',
  [
    'to-rgba',
    ['get', 'color']
  ],
  [
    'case',
    [
      '>',
      [
        '+',
        [
          '*',
          [
            'at',
            0,
            ['var', 'rgba']
          ],
          0.299
        ],
        [
          '*',
          [
            'at',
            1,
            ['var', 'rgba']
          ],
          0.587
        ],
        [
          '*',
          [
            'at',
            2,
            ['var', 'rgba']
          ],
          0.114
        ]
      ],
      128
    ],
    '#000000',
    '#ffffff'
  ],
];

/// A point of interest's name was always dark blue, whatever its shield
void _nameInTextColour(Map layer) {
  final field = layer['layout']?['text-field'];
  if (field is! List || field.isEmpty || field.first != 'format') return;
  for (int i = 1; i < field.length - 1; i++) {
    final part = field[i], options = field[i + 1];
    if (part is List &&
        part.length == 2 &&
        part[0] == 'get' &&
        part[1] == 'name' &&
        options is Map) {
      options.remove('text-color');
    }
  }
}

/// The trips' lines with round ends and corners - square ends looked odd -
/// the trip labels only for the trips, and readable on their colour; and no
/// glow round a published trip until one's picked out. A trip label
/// keeps only a little space clear round it: it kept 100 pixels, from when a
/// trip had a label every mile, so the trip's own points of interest pushed
/// its one label off the map at some zooms.
String routeLayers(String style) {
  try {
    Map<String, dynamic> parsed = jsonDecode(style);
    for (Map layer in parsed['layers']) {
      if (layer['type'] == 'line' && appSources.contains(layer['source'])) {
        layer['layout'] = {
          ...?layer['layout'],
          'line-cap': 'round',
          'line-join': 'round',
        };
      }
      if (['route-marker-layer', 'point-of-interest-shield-layer']
          .contains(layer['id'])) {
        layer['paint'] = {
          ...?layer['paint'],
          'icon-color': labelShieldColour,
          'text-color': labelTextColour,
        };
        _nameInTextColour(layer);
        // The shield's sides are drawn a little inside its picture, and more
        // so the wider it's stretched: long words ran over them
        layer['layout'] = {
          ...?layer['layout'],
          'icon-text-fit-padding': layer['id'] == 'route-marker-layer'
              ? [10, 18, 1, 18]
              : [5, 16, 5, 16],
        };
      }
      // the style's own has no filter, so every published trip glowed
      if (layer['id'] == 'good_roads_highlighted') {
        layer['filter'] = publishedHighlightFilter(const [], 'line');
      }
      if (layer['id'] == 'route-marker-layer') {
        layer['filter'] = [
          "==",
          ["get", "group"],
          "shield"
        ];
        layer['layout'] = {...?layer['layout'], 'icon-padding': 4};
      }
    }
    return jsonEncode(parsed);
  } catch (_) {
    return style;
  }
}

/// A published trip's waypoints and points of interest, drawn as Explore
/// draws a trip's - copies of its layers, on a source of their own so
/// Explore's trip is left alone. The waypoints only from zoom 10, where
/// they're far enough apart to read.
String publishedTripLayers(String style) {
  try {
    Map<String, dynamic> parsed = jsonDecode(style);
    List layers = parsed['layers'];
    Map? waypoints = layers.firstWhere((l) => l['id'] == 'way-marker-layer',
        orElse: () => null);
    Map? pointsOfInterest = layers.firstWhere(
        (l) => l['id'] == 'point-of-interest-shield-layer',
        orElse: () => null);
    if (waypoints == null || pointsOfInterest == null) return style;
    parsed['sources'][publishedTripSource] = {
      'type': 'geojson',
      'data': {'type': 'FeatureCollection', 'features': []},
    };
    Map copy(Map layer, String id, String group) =>
        jsonDecode(jsonEncode(layer))
          ..['id'] = id
          ..['source'] = publishedTripSource
          ..['filter'] = [
            "==",
            ["get", "group"],
            group
          ];
    // The waypoints under the trip labels, the points of interest above them
    int labels = layers.indexWhere((l) => l['id'] == 'route-marker-layer');
    layers.insert(labels < 0 ? layers.length : labels,
        copy(waypoints, publishedTripWaypoints, 'waypoint')..['minzoom'] = 10);
    int at = layers.indexWhere((l) => l['id'] == 'route-marker-layer') + 1;
    layers.insert(
        at == 0 ? layers.length : at,
        copy(pointsOfInterest, publishedTripPointsOfInterest,
            'point_of_interest'));
    return jsonEncode(parsed);
  } catch (_) {
    return style;
  }
}

/// A published trip's waypoints - numbered from the start, revisits sharing
/// the earlier one's marker - and its points of interest, for
/// publishedTripSource
Map<String, dynamic> publishedTripToGeoJson(MyTripItem trip) {
  List<Map<String, dynamic>> features = [];
  String colour = Setup().routeColourHex();
  for (Route route in trip.routes) {
    int number = 0;
    for (Waypoint waypoint in route.waypoints) {
      if (waypoint.revisit) continue;
      number++;
      features.add({
        "type": "Feature",
        "id": 'pwp$number',
        "geometry": {
          "type": "Point",
          "coordinates": [waypoint.point.x, waypoint.point.y]
        },
        "properties": {
          "group": 'waypoint',
          "number": number,
          "color": waypoint.isGoodRoad ? Setup().goodRouteColourHex() : colour,
        }
      });
    }
  }
  features.addAll(
      pointsOfInterestToGeoJson(pointsOfInterest: trip.pointsOfInterest));
  return {"type": "FeatureCollection", "features": features};
}

/// Waypoint markers lie under every shield - a waypoint over a shield looked
/// strange. They're always drawn, and take no space from the labels, so none
/// is dropped for being near a shield, nor drops one. Done in the app, as the
/// style may become the user's own. A style that isn't JSON is returned as it
/// is.
String waypointsBelowShields(String style) {
  const List<String> markers = [
    'way-marker-layer',
    'good-road-way-marker-layer'
  ];
  const List<String> shields = [
    'route-marker-layer',
    'point-of-interest-shield-layer'
  ];
  try {
    Map<String, dynamic> parsed = jsonDecode(style);
    List layers = parsed['layers'];
    List moved =
        layers.where((layer) => markers.contains(layer['id'])).toList();
    layers.removeWhere((layer) => markers.contains(layer['id']));
    final int at = layers.indexWhere((layer) => shields.contains(layer['id']));
    if (at < 0 || moved.isEmpty) return style;
    for (Map layer in moved) {
      layer['layout'] = {
        ...?layer['layout'],
        'icon-allow-overlap': true,
        'icon-ignore-placement': true,
        'text-ignore-placement': true,
        'text-allow-overlap': true,
      };
    }
    layers.insertAll(at, moved);
    return jsonEncode(parsed);
  } catch (_) {
    return style;
  }
}

/// The waypoint whose marker is under the crosshair - [target], the middle of
/// the map at [zoom] - or -1: the nearest within [reach] pixels. Revisits have
/// no marker of their own.
///
/// Worked out from the waypoints, not by asking the map what it has drawn
/// there: just after a move the map can answer with where the markers were,
/// so the chips and highlighting only followed once it was moved again.
int waypointUnder(
    {required List<Waypoint> waypoints,
    required LatLng target,
    required double zoom,
    double reach = 18}) {
  // Degrees of longitude to a logical pixel (512px tiles). A degree of
  // latitude covers more pixels, the further from the equator.
  final double perPixel = 360 / (512 * pow(2, zoom));
  final double stretch = 1 / cos(target.latitude * pi / 180);
  int under = -1;
  double nearest = reach;
  for (int i = 0; i < waypoints.length; i++) {
    if (waypoints[i].revisit) continue;
    final double x = (waypoints[i].point.x - target.longitude) / perPixel;
    final double y =
        (waypoints[i].point.y - target.latitude) * stretch / perPixel;
    final double away = sqrt(x * x + y * y);
    if (away <= nearest) {
      nearest = away;
      under = i;
    }
  }
  return under;
}

/// Whether [target] is beyond the start of a route, its end, or - on a round
/// trip, where they're the same place - both: it is when the nearest part of
/// the route's [line] to it is that end. Beside the route, however near an
/// end, the nearest part is somewhere along it, and a waypoint is inserted.
/// (The ends were judged against the waypoints next to them, which on a round
/// trip offered Extend end beside the first leg.) [waypoints] do for a line
/// not yet drawn.
({bool start, bool end}) beyondEnds(
    {required List<Waypoint> waypoints,
    required List line,
    required Point target}) {
  final List<List<double>> route = [
    if (line.length > 1)
      for (var point in line) [point[0].toDouble(), point[1].toDouble()]
    else
      for (Waypoint waypoint in waypoints)
        [waypoint.point.x.toDouble(), waypoint.point.y.toDouble()]
  ];
  if (route.length < 2) return (start: false, end: false);
  // Metres east and north of the target
  const double degree = 111320;
  final double narrowing = cos(target.y * pi / 180);
  List<double> from(List<double> point) => [
        (point[0] - target.x) * degree * narrowing,
        (point[1] - target.y) * degree
      ];
  double length(double x, double y) => sqrt(x * x + y * y);

  final double nearest = _metresToLine(route, target);
  final List<double> first = from(route.first), last = from(route.last);
  // (the line wanders a little as it leaves an end)
  final double allowed = nearest * 1.03 + 30;
  bool start = length(first[0], first[1]) <= allowed;
  bool end = length(last[0], last[1]) <= allowed;
  if (length(first[0] - last[0], first[1] - last[1]) < 500) {
    start = end = start || end; // a round trip
  } else if (start && end) {
    // between the ends of a horseshoe, say - only a round trip moves both
    start = length(first[0], first[1]) <= length(last[0], last[1]);
    end = !start;
  }
  return (start: start, end: end);
}

/// Metres from [target] to the nearest part of [line]
double _metresToLine(List<List<double>> line, Point target) {
  const double degree = 111320;
  final double narrowing = cos(target.y * pi / 180);
  List<double> from(List<double> point) => [
        (point[0] - target.x) * degree * narrowing,
        (point[1] - target.y) * degree
      ];
  double nearest = double.infinity;
  for (int i = 0; i < line.length; i++) {
    final List<double> a = from(line[i]),
        b = from(line[min(i + 1, line.length - 1)]);
    final double dx = b[0] - a[0], dy = b[1] - a[1];
    final double square = dx * dx + dy * dy;
    final double along =
        square == 0 ? 0 : (-(a[0] * dx + a[1] * dy) / square).clamp(0.0, 1.0);
    final double x = a[0] + along * dx, y = a[1] + along * dy;
    nearest = min(nearest, sqrt(x * x + y * y));
  }
  return nearest;
}

/// The leg - waypoints i and i + 1 - that Insert waypoint breaks into: the
/// one whose part of the drawn route is nearest [target]. Returns i.
///
/// Where legs are about as near as each other (by a waypoint, or out and back
/// along one road) it's the one the new waypoint adds the least to, going
/// straight; a tie goes to the earlier. That straight line sum used to decide
/// everything, which couldn't tell the way out from the way home when both
/// join the same two places. It still does for a line not yet drawn.
int insertionLeg(
    {required List<Waypoint> waypoints,
    required List line,
    required Point target}) {
  if (waypoints.length < 3) return 0;
  List<double> xy(Point point) => [point.x.toDouble(), point.y.toDouble()];
  final List<List<double>> route = [
    for (var point in line) [point[0].toDouble(), point[1].toDouble()]
  ];
  final List<int> at = route.length > 1
      ? waypointLineIndices(Route(waypoints: waypoints, lines: route))
      : [];
  final List<double> away = [
    for (int i = 0; i + 1 < waypoints.length; i++)
      _metresToLine(
          at.isEmpty
              ? [xy(waypoints[i].point), xy(waypoints[i + 1].point)]
              : route.sublist(at[i], at[i + 1] + 1),
          target)
  ];
  final double allowed = away.reduce(min) * 1.03 + 30;

  double metres(Point a, Point b) => _metresToLine([xy(b)], a);
  int leg = 0;
  double least = double.infinity;
  for (int i = 0; i < away.length; i++) {
    if (at.isNotEmpty && away[i] > allowed) continue;
    final double added = metres(waypoints[i].point, target) +
        metres(target, waypoints[i + 1].point) -
        metres(waypoints[i].point, waypoints[i + 1].point);
    // (a metre, so that rounding doesn't settle a tie)
    if (added < least - 1) {
      least = added;
      leg = i;
    }
  }
  return leg;
}

List<Map<String, dynamic>> routesToGeoJson(
    {List<Route>? routes,
    int index = -1,
    String? colour,
    String? indexColour,
    bool? highlighted}) {
  routes ??= CurrentTripItem().routes;
  // A trip AI assist suggested is in the AI colour until it's saved
  colour ??= CurrentTripItem().aiSuggestion &&
          identical(routes, CurrentTripItem().routes)
      ? Setup().aiRouteColourHex()
      : Setup().routeColourHex();
  highlighted ??= false;
  indexColour = indexColour ?? Setup().highlightedColourHex();

  String goodRoadColour = Setup().goodRouteColourHex();
  List<Map<String, dynamic>> features = [];
  if (routes.isNotEmpty) {
    for (int i = 0; i < routes.length; i++) {
      // A LineString needs 2+ points - an invalid one makes MapLibre reject
      // the whole source and keep drawing the previous route
      if (routes[i].lines.length < 2) continue;
      // Great road legs (arriving at waypoints flagged isGoodRoad) are drawn
      // in the great road colour as part of the route
      for (({List<List<double>> lines, bool goodRoad}) segment
          in routeSegments(routes[i])) {
        if (segment.lines.length < 2) continue;
        features.add({
          "type": "Feature",
          "geometry": {"type": "LineString", "coordinates": segment.lines},
          "id": i,
          "properties": {
            "group": 'route',
            "width": 2,
            "color": i == index
                ? indexColour
                : segment.goodRoad
                    ? goodRoadColour
                    : colour,
          }
        });
      }
    }
  }
  return features;
}

/// Splits a route's line into stretches of ordinary and great road. A
/// waypoint flagged isGoodRoad makes the leg arriving at it great road.
/// Consecutive legs of the same kind are joined.
List<({List<List<double>> lines, bool goodRoad})> routeSegments(Route route) {
  List<Waypoint> waypoints = route.waypoints;
  if (waypoints.length < 2 || !waypoints.any((w) => w.isGoodRoad)) {
    return [(lines: route.lines, goodRoad: false)];
  }
  List<int> indices = waypointLineIndices(route);
  List<({List<List<double>> lines, bool goodRoad})> segments = [];
  int start = 0;
  bool goodRoad = waypoints[1].isGoodRoad;
  for (int k = 2; k < waypoints.length; k++) {
    if (waypoints[k].isGoodRoad != goodRoad) {
      segments.add((
        lines: route.lines.sublist(start, indices[k - 1] + 1),
        goodRoad: goodRoad
      ));
      start = indices[k - 1];
      goodRoad = waypoints[k].isGoodRoad;
    }
  }
  segments.add((lines: route.lines.sublist(start), goodRoad: goodRoad));
  return segments;
}

/// The index in route.lines nearest each waypoint, searching forwards from
/// the previous waypoint. It takes the first pass that comes close (within
/// 30m) rather than the closest overall, so a point visited twice - a
/// revisit, or the crossing of a figure of eight - splits at the right pass.
List<int> waypointLineIndices(Route route) {
  List<int> indices = [];
  int from = 0;
  double metres(Point p, List<double> q) {
    double dx = (q[0] - p.x) * cos(p.y * pi / 180) * 111320;
    double dy = (q[1] - p.y) * 110540;
    return sqrt(dx * dx + dy * dy);
  }

  for (Waypoint waypoint in route.waypoints) {
    int index = from;
    double closest = double.infinity;
    for (int j = from; j < route.lines.length; j++) {
      double distance = metres(waypoint.point, route.lines[j]);
      if (distance < 30) {
        // Follow the pass to its nearest point
        index = j;
        while (index + 1 < route.lines.length &&
            metres(waypoint.point, route.lines[index + 1]) <=
                metres(waypoint.point, route.lines[index])) {
          index++;
        }
        break;
      }
      if (distance < closest) {
        closest = distance;
        index = j;
      }
    }
    indices.add(index);
    from = index;
  }
  return indices;
}

List<Map<String, dynamic>> goodRoadsToGeoJson(
    {List<Route>? routes,
    int index = -1,
    String? colour,
    String? indexColour,
    bool? highlighted}) {
  colour ??= Setup().goodRouteColourHex();
  // The current trip's great roads made from its route are drawn by the
  // route itself (routesToGeoJson()) - only those off the route need drawing
  bool currentTrip = routes == null;
  routes ??= CurrentTripItem().goodRoads;
  highlighted ??= false;
  indexColour = indexColour ?? Setup().highlightedColourHex();
  List<Map<String, dynamic>> features = [];
  if (routes.isNotEmpty) {
    for (int i = 0; i < routes.length; i++) {
      // A LineString needs 2+ points - an invalid one makes MapLibre reject
      // the whole source and keep drawing the previous route
      if (routes[i].lines.length < 2) continue;
      if (currentTrip &&
          (routes[i].fromRoute ||
              (routes[i].waypoints.isNotEmpty &&
                  routes[i]
                      .waypoints
                      .every((w) => routeWaypointNumber(w.point) > 0)))) {
        continue;
      }
      features.add({
        "type": "Feature",
        "geometry": {"type": "LineString", "coordinates": routes[i].lines},
        "id": i,
        "properties": {
          "group": 'route',
          // Wider than the route (planned_routes draws width x2, good_roads_user
          // x1.5) so a great road stretch shows fully in its colour
          "width": 3,
          "highlighted": true,
          "color": i == index ? indexColour : colour,
        }
      });
    }
  }

  return features;
}

List<List<double>> dynamicToDouble({required List<dynamic> dynamicList}) {
  List<List<double>> newList = List<List<double>>.from(
    dynamicList.map(
      (xy) => List<double>.from(
        xy.map(
          (val) => val.toDouble(),
        ),
      ),
    ),
  );
  return newList;
}

/// pointsOfInterestToGeoJSON  returns a list of GeoJson Features

List<Map<String, dynamic>> pointsOfInterestToGeoJson(
    {List<PointOfInterest>? pointsOfInterest,
    String? colour,
    List<int>? exclude,
    rated = 0}) {
  pointsOfInterest ??= CurrentTripItem().pointsOfInterest;
  exclude ??= [12, 14, 17, 18, 19];
  List<Map<String, dynamic>> geoJson = [];
  if (pointsOfInterest.isNotEmpty) {
    try {
      for (int i = 0; i < pointsOfInterest.length; i++) {
        if (!exclude.contains(pointsOfInterest[i].type)) {
          geoJson.add(pointsOfInterest[i].toGeoJson(index: i));
        }
      }
    } catch (e) {
      developer.log('Error pointsOfInterestToGeoJson(): ${e.toString()}',
          name: 'error');
    }
  }
  return geoJson;
}

/// The user's position marker for MapService().showLocation(). bearing is the
/// direction of travel in degrees from north - the location layer rotates the
/// arrow by it.
List<Map<String, dynamic>> locationMarkerToGeoJson(
    {Point? location, double bearing = 0}) {
  location ??= CurrentTripItem().tripValues.position;
  if (location.x == 0 && location.y == 0) {
    return [];
  }
  List<Map<String, dynamic>> features = [
    {
      "type": "Feature",
      "geometry": {
        "type": "Point",
        "coordinates": [location.x, location.y],
        "group": "location"
      },
      "id": 1,
      "properties": {
        "group": 'location',
        "bearing": bearing,
        "item_type": "location_icon",
        "color": "#1e88e5"
      }
    },
  ];

  return features;
}

List<Map<String, dynamic>> followersToGeoJson(
    {List<Follower>? followers, Point? location, bool debugging = false}) {
  followers ??= CurrentTripItem().followers;
  location ??= CurrentTripItem().tripValues.position;
  List<Map<String, dynamic>> features = [];

  if (debugging) {
    features.add({
      "type": "Feature",
      "geometry": {
        "type": "Point",
        "coordinates": [location.x, location.y],
        "group": "location"
      },
      "id": 1,
      "properties": {
        "group": 'location',
        "icon": "circle",
        "bearing": 0,
        "item_type": "location_icon",
        "colour": "#1e88e5" //  "#1e88e5"
      }
    });
  }

  if (followers.isNotEmpty) {
    try {
      for (int i = 0; i < followers.length; i++) {
        // Hidden by the participant's track checkbox, or not reported yet
        if (!followers[i].track ||
            (followers[i].position[0] == 0 && followers[i].position[1] == 0)) {
          continue;
        }
        features.add(
          {
            "type": "Feature",
            "geometry": {"type": "Point", "coordinates": followers[i].position},
            "group": "follower",
            "id": i,
            "properties": {
              "group": 'follower',
              "icon": "follower",
              "bearing": 0,
              "item_type": "location_icon",
              "name":
                  ('${followers[i].forename} ${followers[i].surname}').trim(),
              "registration": followers[i].registration,
              "manufacturer": followers[i].manufacturer,
              "model": followers[i].model,
              "phone": followers[i].phoneNumber,
              "colour": colourIntToHex(index: followers[i].iconColour),
            }
          },
        );
      }
    } catch (e) {
      developer.log('Error pointsOfInterestToGeoJson(): ${e.toString()}',
          name: 'error');
    }
  }
  return features;
}

/// The stars for a rating - five empty ones if nobody has rated it yet. The
/// server counts no ratings as five stars, so a trip just published looked
/// top rated.
String unratedStars(dynamic rated, dynamic stars) =>
    (rated ?? 0) == 0 ? toStars(rating: 0) : '${stars ?? toStars(rating: 0)}';

String toStars({double rating = 5}) {
  int rated = rating.toInt();
  return '${'★' * rated}${'☆' * (5 - rated)}';
}

/// The number a waypoint's marker shows - revisits have no marker or number
/// of their own, so a revisit has its earlier waypoint's number
int markerNumber(List<Waypoint> waypoints, int index) {
  if (index < 0 || index >= waypoints.length) return 0;
  if (waypoints[index].revisit) {
    int first = waypoints
        .indexWhere((w) => !w.revisit && w.point == waypoints[index].point);
    if (first > -1) index = first;
  }
  return waypoints.take(index + 1).where((w) => !w.revisit).length;
}

List<Map<String, dynamic>> waypointsToGeoJson(
    {List<Waypoint>? waypoints,
    int index = -1,
    String? colour,
    String? indexColour,
    List? lastPoint}) {
  List<Map<String, dynamic>> features = [];

  try {
    waypoints ??= CurrentTripItem().routes.last.waypoints;
    lastPoint = lastPoint ?? [];
    colour = colour ??
        (CurrentTripItem().aiSuggestion
            ? Setup().aiRouteColourHex()
            : Setup().routeColourHex());
    indexColour = indexColour ?? Setup().highlightedColourHex();
    if (CurrentTripItem().routes.isNotEmpty) {
      for (int h = 0; h < CurrentTripItem().routes.length; h++) {
        waypoints = CurrentTripItem().routes[h].waypoints;
        // Revisits share an earlier waypoint's point and number, so they have
        // no marker and aren't counted. "id" stays the list index so tapping a
        // marker identifies the right waypoint.
        int number = 0;
        for (int i = 0; i < waypoints.length; i++) {
          if (waypoints[i].revisit) continue;
          number++;
          // A highlighted revisit (e.g. the end of a round trip as an
          // anchor) shows on the marker it shares
          Point point = waypoints[i].point;
          bool selected = waypoints.any((w) =>
              (w.selected ?? false) &&
              (identical(w, waypoints![i]) || (w.revisit && w.point == point)));
          features.add({
            "type": "Feature",
            "geometry": {
              "type": "Point",
              "coordinates": i == waypoints.length - 1 && lastPoint.isNotEmpty
                  ? lastPoint
                  : [waypoints[i].point.x, waypoints[i].point.y]
            },
            "id": i,
            "properties": {
              "group": 'waypoint',
              "trip-state-1": "manual",
              "trip-state-2": "editing",
              "trip-state-3": "goodRoadStart",
              "trip-state-4": "loaded",
              "number": number,
              // Highlights only mean something while editing - stops them
              // lingering after e.g. a save switches to TripState.loaded
              "color":
                  selected && CurrentTripItem().tripState == TripState.editing
                      ? indexColour
                      // Great road waypoints are route waypoints in its colour
                      : waypoints[i].isGoodRoad
                          ? Setup().goodRouteColourHex()
                          : colour,
            }
          });
        }
      }
    }
  } catch (e) {
    developer.log('Error geojson_helpers waypointsToGeoJson() :${e.toString}',
        name: 'error');
  }
  return features;
}

/// To use Waypoints have to ensure the filters _mapController.setFilter()
/// aren't stopping them rendering
///
List<Map<String, dynamic>> routeEndsToGeoJson({
  List<Route>? routes,
  int index = -1,
  String? colour,
}) {
  List<Map<String, dynamic>> features = [];
  colour = colour ?? Setup().routeColourHex();
  try {
    if (routes != null) {
      for (int i = 0; i < 2; i++) {
        features.add({
          "type": "Feature",
          "geometry": {
            "type": "Point",
            "coordinates":
                i == 0 ? routes.first.lines.first : routes.last.lines.last
          },
          "id": i,
          "properties": {
            "group": 'waypoint',
            "trip-state-1": "manual",
            "trip-state-2": "editing",
            "trip-state-3": "goodRoadStart",
            "trip-state-4": "loaded",
            "number": i + 1,
            "color": colour, //"#673ab7", //colour,
          }
        });
      }
    }
  } catch (e) {
    developer.log('Error geojson_helpers.dart routeEndsToJson(): ${e.toString}',
        name: 'error');
  }
  return features;
}

/// The marker number of the route waypoint at point (revisits aren't
/// counted), or 0 if no route waypoint is there
int routeWaypointNumber(Point point) {
  int number = 0;
  for (Route route in CurrentTripItem().routes) {
    for (Waypoint waypoint in route.waypoints) {
      if (waypoint.revisit) continue;
      number++;
      if (waypoint.point == point) return number;
    }
  }
  return 0;
}

List<Map<String, dynamic>> goodRoadWaypointsToGeoJson(
    {List<Waypoint>? waypoints,
    int index = -1,
    String? colour,
    String? indexColour,
    List? lastPoint}) {
  List<Map<String, dynamic>> features = [];

  try {
    waypoints ??= CurrentTripItem().goodRoads.last.waypoints;
    lastPoint = lastPoint ?? [];
    colour = colour ?? Setup().goodRouteColourHex();
    indexColour = indexColour ?? Setup().highlightedColourHex();
    if (CurrentTripItem().goodRoads.isNotEmpty) {
      for (int h = 0; h < CurrentTripItem().goodRoads.length; h++) {
        // One with a line is shown by its line - numbered dots along a road
        // marked on the route looked like more waypoints
        if (CurrentTripItem().goodRoads[h].lines.length > 1) continue;
        waypoints = CurrentTripItem().goodRoads[h].waypoints;
        for (int i = 0; i < waypoints.length; i++) {
          // Great roads made from the route are drawn by the route's own
          // markers (waypointsToGeoJson()) - only those off the route
          // (tracked, or saved before) need markers of their own
          if (routeWaypointNumber(waypoints[i].point) > 0) continue;
          features.add({
            "type": "Feature",
            "geometry": {
              "type": "Point",
              "coordinates": i == waypoints.length - 1 && lastPoint.isNotEmpty
                  ? lastPoint
                  : [waypoints[i].point.x, waypoints[i].point.y]
            },
            "id": i,
            "properties": {
              "group": 'good_road_waypoint',
              "item_type": "good_road",
              "trip-state-1": "manual",
              "trip-state-2": "editing",
              "trip-state-3": "goodRoadStart",
              "trip-state-4": "loaded",
              "number": i + 1,
              "color": i == index ? indexColour : colour,
            }
          });
        }
      }
    }
  } catch (e) {
    developer.log(
        'Error geojsonhelpers.dart goodRoadWayointsToGeoJson: ${e.toString}',
        name: 'error');
  }
  return features;
}

Point latLngToPoint({required LatLng latLng}) {
  return Point(latLng.longitude, latLng.latitude);
}

/// Metres from [target] to the nearest part of [line], a route's
double metresFromLine(List<List<double>> line, Point target) =>
    line.isEmpty ? double.infinity : _metresToLine(line, target);

/// The stretch of [line] between the places on it nearest [from] and [to],
/// whichever of them comes first along it. Where the line passes a place more
/// than once - out and back, or a loop - it's the two passes closest together.
/// Empty if that's under [shortest] metres.
List<List<double>> stretchOfLine(List<List<double>> line, Point from, Point to,
    {double shortest = 30}) {
  if (line.length < 2) return [];
  final double narrowing = cos(from.y * pi / 180);
  double metres(List<double> a, List<double> b) {
    final double dx = (b[0] - a[0]) * 111320 * narrowing;
    final double dy = (b[1] - a[1]) * 111320;
    return sqrt(dx * dx + dy * dy);
  }

  final List<double> along = [0];
  for (int i = 1; i < line.length; i++) {
    along.add(along.last + metres(line[i - 1], line[i]));
  }

  // Each pass of the line by [target]: where it's nearest, and how far along
  List<({int leg, List<double> point, double along})> passes(Point target) {
    final List<({int leg, List<double> point, double along, double away})>
        near = [];
    for (int i = 0; i + 1 < line.length; i++) {
      final List<double> a = line[i], b = line[i + 1];
      final double ax = (a[0] - target.x) * 111320 * narrowing,
          ay = (a[1] - target.y) * 111320,
          dx = (b[0] - a[0]) * 111320 * narrowing,
          dy = (b[1] - a[1]) * 111320;
      final double square = dx * dx + dy * dy;
      final double t =
          square == 0 ? 0 : (-(ax * dx + ay * dy) / square).clamp(0.0, 1.0);
      final List<double> point = [
        a[0] + t * (b[0] - a[0]),
        a[1] + t * (b[1] - a[1])
      ];
      near.add((
        leg: i,
        point: point,
        along: along[i] + t * (along[i + 1] - along[i]),
        away: sqrt(pow(ax + t * dx, 2) + pow(ay + t * dy, 2))
      ));
    }
    final double allowed = near.map((n) => n.away).reduce(min) + 15;
    final List<({int leg, List<double> point, double along})> found = [];
    ({int leg, List<double> point, double along, double away})? best;
    for (var place in near) {
      if (place.away <= allowed) {
        if (best == null || place.away < best.away) best = place;
      } else if (best != null) {
        found.add((leg: best.leg, point: best.point, along: best.along));
        best = null;
      }
    }
    if (best != null) {
      found.add((leg: best.leg, point: best.point, along: best.along));
    }
    return found;
  }

  var (start, end) = (passes(from).first, passes(to).first);
  for (var a in passes(from)) {
    for (var b in passes(to)) {
      // (a metre, so that out and back along one road takes the way out)
      if ((a.along - b.along).abs() < (start.along - end.along).abs() - 1) {
        (start, end) = (a, b);
      }
    }
  }
  if (start.along > end.along) (start, end) = (end, start);
  if (end.along - start.along < shortest) return [];
  return [
    start.point,
    for (int i = start.leg + 1; i <= end.leg; i++) [line[i][0], line[i][1]],
    end.point,
  ];
}
