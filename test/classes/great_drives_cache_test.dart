import 'package:drives/classes/great_drives_cache.dart';
import 'package:drives/helpers/geojson_helpers.dart';
import 'package:drives/models/other_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

/// Published's list of trips (testing, 2026-11-06): it listed every trip
/// fetched for the area round the view, and kept trips that had gone out of
/// view until the zoom changed level
void main() {
  // A trip as the API sends it: its line, and its labels along it
  List trip(String id, double west, double south, double east, double north,
          {int rated = 0}) =>
      [
        {
          'id': id,
          'group': 'line',
          'geometry': {
            'type': 'LineString',
            'coordinates': [
              [west, south],
              [east, north]
            ]
          },
          'properties': {
            'group': 'line',
            'min_lon': west,
            'min_lat': south,
            'max_lon': east,
            'max_lat': north,
          },
        },
        for (int i = 0; i < 2; i++)
          {
            'id': id,
            'group': 'shield',
            'geometry': {
              'type': 'MultiPoint',
              'coordinates': [
                [west, south],
                [east, north]
              ]
            },
            'properties': {
              'group': 'shield',
              'title': 'Trip $id',
              'distance': 20,
              'rated': rated,
              'rating': '★★★★★',
              'downloads': 0,
            },
          },
      ];

  LatLngBounds view(double west, double south, double east, double north) =>
      LatLngBounds(
          southwest: LatLng(south, west), northeast: LatLng(north, east));

  DrivesRequest cache() => DrivesRequest(onUpdated: (_) {})
    ..read([
      ...trip('fen', 0.0, 52.6, 0.4, 52.8),
      ...trip('dales', -2.2, 54.1, -1.8, 54.3, rated: 3),
    ]);

  test('newest first, whatever order they come in', () {
    List dated(String id, String published) {
      List features = trip(id, -1, 51, -0.9, 51.1);
      for (Map feature in features) {
        feature['properties']['published'] = published;
      }
      return features;
    }

    DrivesRequest drives = DrivesRequest(onUpdated: (_) {})
      ..read([
        ...dated('old', '30/11/2026'),
        ...dated('new', '02/12/2026'),
        ...dated('older', '28/12/2025'),
      ]);
    expect([for (var t in drives.inView(view(-2, 50, 0, 52))) t.uri],
        ['new', 'old', 'older']);
  });

  test("published trips are in the user's colour for them, line and label", () {
    List features = trip('fen', 0.0, 52.6, 0.4, 52.8);
    features.first['properties']['color'] = '#673ab7'; // as the API sends
    DrivesRequest(onUpdated: (_) {}).read(features);

    expect(features.first['properties']['color'],
        Setup().publishedTripColourHex());
    expect(
        features[1]['properties']['color'], Setup().publishedTripColourHex());
  });

  test('only the trips in view are listed - once each', () {
    DrivesRequest drives = cache();
    expect([for (var t in drives.inView(view(-0.5, 52.4, 0.6, 53.0))) t.uri],
        ['fen']);
    expect([for (var t in drives.inView(view(-3, 51, 1, 55))) t.uri],
        ['fen', 'dales']);
    expect(drives.inView(view(-5, 50, -4, 51)), isEmpty);
  });

  test('a trip whose details are open stays listed out of view', () {
    DrivesRequest drives = cache()..openTrip = 'dales';
    expect([for (var t in drives.inView(view(-0.5, 52.4, 0.6, 53.0))) t.uri],
        ['fen', 'dales']);
  });

  test('a trip nobody has rated shows empty stars, not five', () {
    DrivesRequest drives = cache();
    List trips = drives.inView(view(-3, 51, 1, 55));
    expect(trips[0].score, '☆☆☆☆☆');
    expect(trips[1].score, '★★★★★'); // rated - the server's stars
    expect(unratedStars(0, '★★★★★'), '☆☆☆☆☆');
    expect(unratedStars(null, null), '☆☆☆☆☆');
    expect(unratedStars(2, '★★★☆☆'), '★★★☆☆');
  });

  group('the trip under the crosshair', () {
    // At zoom 12 a pixel is this many degrees of longitude
    const double pixel = 360 / (512 * 4096);

    // Two trips along the equator, [gap] pixels apart, that start far to the
    // west of the view
    DrivesRequest roads({double gap = 40}) => DrivesRequest(onUpdated: (_) {})
      ..read([
        ...trip('south', -2, 0, 2, 0),
        ...trip('north', -2, gap * pixel, 2, gap * pixel),
      ]);

    PickedTrip? at(DrivesRequest drives, double pixelsNorth,
            {String current = ''}) =>
        drives.tripAt(LatLng(pixelsNorth * pixel, 1), 12, current: current);

    test('is the one its route is under, however far off it starts', () {
      expect(at(roads(), 3)?.uri, 'south');
      expect(at(roads(), 36)?.uri, 'north');
    });

    test('its label is on the route at the crosshair, not at its start', () {
      PickedTrip picked = at(roads(), 5)!;
      expect(picked.point[0], closeTo(1, 1e-9));
      expect(picked.point[1], closeTo(0, 1e-9));
      expect(picked.label['geometry'],
          {'type': 'Point', 'coordinates': picked.point});
      expect(picked.label['properties']['title'], 'Trip south');
    });

    test("the trip's own label stays at its start", () {
      DrivesRequest drives = roads();
      PickedTrip picked = at(drives, 0)!;
      expect(picked.label, isNot(same(drives.tripAt(const LatLng(0, 1), 12))));
      expect(drives.inView(view(0, -1, 3, 1)).first.startPoint, [-2, 0]);
    });

    test('none, with no route near the crosshair', () {
      expect(at(roads(), 20), isNull);
    });

    test('the nearest of two - but on a shared road it stays as it was', () {
      DrivesRequest close = roads(gap: 8);
      expect(at(close, 7)?.uri, 'north');
      DrivesRequest shared = roads(gap: 1);
      expect(at(shared, 1, current: 'south')?.uri, 'south');
      expect(at(shared, 0, current: 'north')?.uri, 'north');
    });
  });

  test('labels of trips that start together are moved apart', () {
    // Three trips from the same place, going different ways
    DrivesRequest drives = DrivesRequest(onUpdated: (_) {});
    List features = [
      ...trip('east', 0, 52, 1, 52),
      ...trip('north', 0, 52, 0, 53),
      ...trip('west', 0, 52, -1, 52),
    ];
    drives.read(features);
    List<List> labels() => [
          for (var feature in features)
            // a trip's second label is dropped, and stays as it was
            if (feature['geometry']['type'] == 'Point')
              feature['geometry']['coordinates']
        ];
    expect(labels(), everyElement([0, 52]));

    LatLngBounds shown = view(-1.5, 51.5, 1.5, 53.5);
    expect(drives.placeLabels(shown, 9), isTrue);
    expect(labels()[0], [0, 52]);
    expect(labels()[1][1], greaterThan(52.1), reason: 'up its own route');
    expect(labels()[2][0], lessThan(-0.1), reason: 'along its own route');
    expect(drives.placeLabels(shown, 9), isFalse, reason: 'no change');
  });

  test("an open trip's label is found on the part of it in view", () {
    DrivesRequest drives = DrivesRequest(onUpdated: (_) {})
      ..read(trip('east', 0, 52, 1, 52));

    expect(drives.labelOf('east', view(-0.5, 51.9, 0.5, 52.1))?.point, [0, 52]);
    List<double> along =
        drives.labelOf('east', view(0.4, 51.9, 0.6, 52.1))!.point;
    expect(along[0], closeTo(0.5, 0.02));
    expect(drives.labelOf('none', view(0, 0, 1, 1)), isNull);
  });
}
