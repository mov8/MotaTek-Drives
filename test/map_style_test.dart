import 'dart:convert';
import 'dart:math';

import 'package:drives/classes/classes.dart';
import 'package:drives/helpers/geojson_helpers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;

/// What the app changes in the server's map style
void main() {
  String style(List<String> ids) => jsonEncode({
        'version': 8,
        'layers': [
          for (String id in ids) {'id': id, 'type': 'symbol'}
        ],
      });

  List<String> order(String style) =>
      [for (Map layer in jsonDecode(style)['layers']) layer['id'] as String];

  test('waypoint markers are drawn under every shield', () {
    String fixed = waypointsBelowShields(style([
      'roads',
      'route-marker-layer',
      'way-marker-layer',
      'good-road-way-marker-layer',
      'point-of-interest-shield-layer',
      'location-icon',
    ]));
    expect(order(fixed), [
      'roads',
      'way-marker-layer',
      'good-road-way-marker-layer',
      'route-marker-layer',
      'point-of-interest-shield-layer',
      'location-icon',
    ]);
  });

  test("the markers are always drawn, and don't hide the shields", () {
    String fixed = waypointsBelowShields(
        style(['way-marker-layer', 'point-of-interest-shield-layer']));
    Map marker = (jsonDecode(fixed)['layers'] as List)
        .firstWhere((layer) => layer['id'] == 'way-marker-layer');
    expect(marker['layout'], {
      'icon-allow-overlap': true,
      'icon-ignore-placement': true,
      'text-ignore-placement': true,
      'text-allow-overlap': true,
    });
  });

  test('a style without the layers is left alone', () {
    String plain = style(['roads']);
    expect(waypointsBelowShields(plain), plain);
  });

  test("a style that isn't JSON is passed on as it is", () {
    expect(waypointsBelowShields(''), '');
    expect(waypointsBelowShields('not json'), 'not json');
  });

  // Published (testing, 2026-11-05)
  Map<String, dynamic> server() => {
        'version': 8,
        'sources': {
          'motatek_uk': {'type': 'vector'},
          'published-data': {'type': 'geojson'},
        },
        'layers': [
          {'id': 'roads', 'type': 'line', 'source': 'motatek_uk'},
          {
            'id': 'planned_routes_highlighted',
            'type': 'line',
            'source': 'published-data',
            'layout': {'visibility': 'visible'}
          },
          {
            'id': 'published_good_roads',
            'type': 'line',
            'source': 'good-road-data',
            'filter': [
              '==',
              ['get', 'group'],
              'line'
            ],
          },
          {
            'id': 'planned_routes',
            'type': 'line',
            'source': 'route-data',
          },
          {
            'id': 'route-marker-layer',
            'type': 'symbol',
            'source': 'published-data',
            'layout': {
              'text-font': ['Noto Sans Regular']
            },
          },
          {
            'id': 'point-of-interest-shield-layer',
            'type': 'symbol',
            'source': 'point-of-interest-data',
            'minzoom': 8
          },
          {
            'id': 'way-marker-layer',
            'type': 'symbol',
            'source': 'waypoint-data',
            'minzoom': 8
          },
        ],
      };
  Map layer(Map style, String id) =>
      (style['layers'] as List).firstWhere((l) => l['id'] == id);

  test("trips' lines have round ends; the map's own roads are left alone", () {
    Map fixed = jsonDecode(appStyle(jsonEncode(server())));
    expect(layer(fixed, 'planned_routes_highlighted')['layout'],
        {'visibility': 'visible', 'line-cap': 'round', 'line-join': 'round'});
    expect(layer(fixed, 'roads')['layout'], isNull);
  });

  test("a trip's label keeps little space clear, so it isn't pushed off", () {
    Map fixed = jsonDecode(appStyle(jsonEncode(server())));
    expect(layer(fixed, 'route-marker-layer')['layout']['icon-padding'], 4);
    expect(layer(fixed, 'route-marker-layer')['layout']['text-font'],
        ['Noto Sans Regular']);
  });

  test("only a trip's shield is labelled, not its line", () {
    Map fixed = jsonDecode(appStyle(jsonEncode(server())));
    expect(layer(fixed, 'route-marker-layer')['filter'], [
      '==',
      ['get', 'group'],
      'shield'
    ]);
  });

  test('no published trip glows until one is picked out', () {
    Map fixed = jsonDecode(appStyle(jsonEncode({
      'sources': {},
      'layers': [
        {'id': 'good_roads_highlighted', 'type': 'line'}
      ]
    })));
    expect(layer(fixed, 'good_roads_highlighted')['filter'],
        publishedHighlightFilter(const [], 'line'));
  });

  test("labels' text suits their colour - none of it a fixed colour", () {
    Map fixed = jsonDecode(appStyle(jsonEncode({
      'sources': {},
      'layers': [
        {
          'id': 'route-marker-layer',
          'type': 'symbol',
          'layout': {'text-font': []}
        },
        {
          'id': 'point-of-interest-shield-layer',
          'type': 'symbol',
          'layout': {
            'text-field': [
              'format',
              ['get', 'name'],
              {'font-scale': 1.2, 'text-color': '#0B0247'},
              ['get', 'rating'],
              {'text-color': '#FFD700'},
            ]
          }
        },
      ]
    })));
    for (String id in [
      'route-marker-layer',
      publishedHighlightLabel,
      'point-of-interest-shield-layer'
    ]) {
      expect(layer(fixed, id)['paint']['text-color'], labelTextColour,
          reason: id);
    }
    List name =
        layer(fixed, 'point-of-interest-shield-layer')['layout']['text-field'];
    expect(name[2], {'font-scale': 1.2});
    expect(name[4], {'text-color': '#FFD700'}, reason: 'the stars stay gold');
  });

  test(
      "an opened published trip has its own source, and its waypoints show "
      "from zoom 10", () {
    Map fixed = jsonDecode(appStyle(jsonEncode(server())));
    expect(fixed['sources'][publishedTripSource]['type'], 'geojson');
    Map waypoints = layer(fixed, publishedTripWaypoints);
    expect(waypoints['source'], publishedTripSource);
    expect(waypoints['minzoom'], 10);
    expect(layer(fixed, publishedTripPointsOfInterest)['source'],
        publishedTripSource);
    // Explore's own layers are untouched
    expect(layer(fixed, 'way-marker-layer')['source'], 'waypoint-data');
    expect(order(jsonEncode(fixed)).indexOf(publishedTripWaypoints),
        lessThan(order(jsonEncode(fixed)).indexOf('route-marker-layer')));
  });

  test(
      "published great roads and points of interest have their own source, "
      "under the trip being planned", () {
    Map fixed = jsonDecode(appStyle(jsonEncode(server())));
    expect(fixed['sources'][publishedPlacesSource]['type'], 'geojson');
    Map line = layer(fixed, publishedGreatRoads);
    expect(line['source'], publishedPlacesSource);
    expect(line['layout']['line-cap'], 'round');
    expect(layer(fixed, publishedPlaces)['source'], publishedPlacesSource);
    List<String> ids = order(jsonEncode(fixed));
    expect(ids.indexOf(publishedGreatRoads),
        lessThan(ids.indexOf('planned_routes')));
    expect(ids.indexOf(publishedPlaces),
        lessThan(ids.indexOf('point-of-interest-shield-layer')));
    expect(ids.indexOf(publishedPlaces),
        greaterThan(ids.indexOf('way-marker-layer')));
    // the trip's own great roads keep theirs
    expect(layer(fixed, 'published_good_roads')['source'], 'good-road-data');
  });

  test("the roads' lines and the points of interest, not parts of trips", () {
    Map point(String type, String name) => {
          'type': 'Feature',
          'geometry': {
            'type': 'Point',
            'coordinates': [0, 52]
          },
          'properties': {'type': type, 'name': name},
        };
    List features = publishedPlacesToGeoJson([
      {
        'type': 'Feature',
        'properties': {'group': 'line'}
      },
      {
        'type': 'Feature',
        'properties': {'group': 'shield', 'name': 'Along the road'}
      },
    ], [
      point('13', 'Great road'),
      point('3', 'Windmill'),
      point('12', 'Waypoint'),
      point('17', 'Start'),
      point('18', 'End'),
    ]);
    // the road's line, its shield, and the windmill - the great road's own
    // point of interest is the shield already
    expect([for (Map f in features) f['properties']['name']],
        [null, 'Along the road', 'Windmill']);
    expect([for (Map f in features) f['properties']['group']],
        ['line', 'point_of_interest', 'point_of_interest']);
  });

  test("a great road has one shield for the view, the one nearest its middle",
      () {
    Map<String, dynamic> road(List points) => {
          'type': 'Feature',
          'geometry': {'type': 'MultiPoint', 'coordinates': points},
          'properties': {'group': 'point_of_interest'},
        };
    Map<String, dynamic> windmill = {
      'type': 'Feature',
      'geometry': {'type': 'Point', 'coordinates': [0.5, 52.5]},
      'properties': {'group': 'point_of_interest'},
    };
    List<Map<String, dynamic>> shown = shieldsForView([
      road([
        [0.1, 52.1],
        [0.4, 52.4],
        [0.6, 52.6],
        [3.0, 53.0]
      ]),
      road([
        [5.0, 54.0]
      ]), // out of view
      windmill,
    ], south: 52, west: 0, north: 53, east: 1);
    expect(shown.length, 2);
    expect(shown[0]['geometry'],
        {'type': 'Point', 'coordinates': [0.4, 52.4]});
    expect(shown[1], windmill);
  });

  test(
      "the trip under the crosshair has its own label layer, always drawn, "
      "over the others", () {
    Map fixed = jsonDecode(appStyle(jsonEncode(server())));
    Map label = layer(fixed, publishedHighlightLabel);
    expect(label['source'], publishedHighlightSource,
        reason: 'it is put at the crosshair, not at the start');
    expect(fixed['sources'][publishedHighlightSource]['type'], 'geojson');
    expect(label.containsKey('minzoom'), isFalse);
    expect(label['layout']['icon-allow-overlap'], isTrue);
    expect(label['layout']['text-allow-overlap'], isTrue);
    List<String> ids = order(jsonEncode(fixed));
    expect(ids.indexOf(publishedHighlightLabel),
        ids.indexOf('route-marker-layer') + 1);
    // the others' labels leave it out, so it isn't drawn twice
    expect(jsonEncode(publishedLabelsFilter(['a'])), contains('"!"'));
    expect(publishedHighlightFilter(['a'], 'line')[2], [
      'in',
      ['get', 'uri'],
      [
        'literal',
        ['a']
      ]
    ]);
  });

  test("the picked out trip's route is drawn over the others, edged", () {
    Map fixed = jsonDecode(appStyle(jsonEncode({
      'sources': {},
      'layers': [
        {'id': 'planned_routes_highlighted', 'type': 'line'},
        {'id': 'route-marker-layer', 'type': 'symbol'},
      ]
    })));
    List<String> ids = order(jsonEncode(fixed));
    int routes = ids.indexOf('planned_routes_highlighted');
    expect(ids.sublist(routes + 1, routes + 4), publishedHighlightLineLayers);
    for (String id in publishedHighlightLineLayers) {
      expect(layer(fixed, id)['source'], 'published-data');
      expect(layer(fixed, id)['filter'],
          publishedHighlightFilter(const [], 'line'),
          reason: 'none until one is picked out');
    }
    expect(layer(fixed, publishedHighlightLine)['paint']['line-color'],
        ['get', 'color']);
  });

  test("a published trip's waypoints are numbered; a revisit has no marker",
      () {
    MyTripItem trip = MyTripItem(title: 't', subTitle: '')
      ..routes = [
        Route(waypoints: [
          Waypoint(point: const Point(0, 0)),
          Waypoint(point: const Point(1, 0)),
          Waypoint(point: const Point(0, 0), revisit: true),
        ])
      ];
    List features = publishedTripToGeoJson(trip)['features'];
    expect([for (Map f in features) f['properties']['number']], [1, 2]);
  });

  // The Status Bar names waypoints by the numbers on their markers
  test("a revisit has the number of the waypoint it goes back to", () {
    List<Waypoint> round = [
      Waypoint(point: const Point(0, 0)),
      Waypoint(point: const Point(1, 0)),
      Waypoint(point: const Point(1, 1)),
      Waypoint(point: const Point(0, 0), revisit: true), // back to the start
    ];
    expect([for (int i = 0; i < 4; i++) markerNumber(round, i)], [1, 2, 3, 1]);
    expect(markerNumber(round, 9), 0);
  });

  test('the waypoint under the crosshair is found from where they are', () {
    // At zoom 12 a pixel is this many degrees of longitude
    const double pixel = 360 / (512 * 4096);
    List<Waypoint> waypoints = [
      Waypoint(point: const Point(1, 0)),
      Waypoint(point: const Point(1 + 40 * pixel, 0)),
      Waypoint(point: const Point(1, 0), revisit: true),
    ];
    int under(double pixelsEast) => waypointUnder(
        waypoints: waypoints,
        target: LatLng(0, 1 + pixelsEast * pixel),
        zoom: 12);

    expect(under(0), 0, reason: 'not its revisit, which has no marker');
    expect(under(15), 0);
    expect(under(20), -1, reason: 'between the two');
    expect(under(37), 1);
  });

  test('which end of a route the crosshair is beyond', () {
    ({bool start, bool end}) at(List<List<double>> line, num x, num y) =>
        beyondEnds(waypoints: const [], line: line, target: Point(x, y));

    // North, then east
    const List<List<double>> open = [
      [0, 0],
      [0, 0.1],
      [0.1, 0.1]
    ];
    expect(at(open, 0, -0.02), (start: true, end: false));
    expect(at(open, 0.12, 0.1), (start: false, end: true));
    expect(at(open, -0.02, 0.04), (start: false, end: false),
        reason: 'beside the first leg, though nearer its start than its end');

    // A round trip: up, across and back
    const List<List<double>> round = [
      [0, 0],
      [0, 0.1],
      [0.1, 0.1],
      [0, 0]
    ];
    expect(at(round, 0, -0.03), (start: true, end: true));
    expect(at(round, -0.02, 0.04), (start: false, end: false),
        reason: 'was offered Extend end');

    // A horseshoe: its ends are 1km apart - not a round trip
    const List<List<double>> horseshoe = [
      [0, 0],
      [0, 0.1],
      [0.01, 0.1],
      [0.01, 0]
    ];
    expect(at(horseshoe, 0.004, -0.02), (start: true, end: false),
        reason: 'beyond both, but nearer the start');
  });

  test('which leg Insert waypoint breaks into', () {
    // A round trip from 0,0 up to 0,0.1: out by the west, home by the east
    final List<Waypoint> waypoints = [
      Waypoint(point: const Point(0, 0)),
      Waypoint(point: const Point(0, 0.1)),
      Waypoint(point: const Point(0, 0), revisit: true),
    ];
    const List<List<double>> line = [
      [0, 0],
      [-0.02, 0.05],
      [0, 0.1],
      [0.02, 0.05],
      [0, 0]
    ];
    int leg(num x, num y, [List<List<double>> drawn = line]) =>
        insertionLeg(waypoints: waypoints, line: drawn, target: Point(x, y));

    expect(leg(-0.025, 0.05), 0, reason: 'the way out');
    expect(leg(0.025, 0.05), 1,
        reason: 'the way home - both legs join the same two places');
    expect(leg(0.025, 0.05, const []), 0, reason: 'nothing drawn to go by');
  });
}
