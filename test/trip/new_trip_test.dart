import 'package:drives/classes/classes.dart';
import 'package:flutter_test/flutter_test.dart';

/// A trip made after another was saved or opened was saved over it: trips are
/// stored by uri, and clearing left the last one's there (testing, 2026-12-05)
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test("clearing a trip leaves nothing of who it was", () {
    CurrentTripItem trip = CurrentTripItem()
      ..uri = 'first-trip'
      ..added = '1/12/2026'
      ..publishedUri = 'published'
      ..author = 'Someone';

    trip.clearAll();

    expect(trip.uri, isEmpty);
    expect(trip.added, isEmpty);
    expect(trip.publishedUri, isEmpty);
    expect(trip.author, isEmpty);
  });
}
