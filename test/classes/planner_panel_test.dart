import 'package:drives/classes/my_trip_item.dart';
import 'package:drives/classes/planner_panel.dart';
import 'package:drives/models/models.dart';
import 'package:drives/services/planner_service.dart';
import 'package:drives/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('before a request is written', () {
    Future<void> showPanel(WidgetTester tester) async {
      PlannerService().status = PlannerStatus.idle;
      await tester.pumpWidget(MaterialApp(
          theme: drivesTheme(),
          home: const Scaffold(
              body: SingleChildScrollView(child: PlannerPanel()))));
      await tester.pump();
    }

    tearDown(() => Setup().jwt = '');

    testWidgets('it starts and finishes where they are until they choose',
        (tester) async {
      Setup().jwt = 'a token';
      PlannerService().refused(200);
      await showPanel(tester);
      expect(find.text('Current location'), findsNWidgets(2));
      // a town chosen to start from: the finish follows it
      PlannerService()
          .chooseStart({'id': 'osm:1', 'name': 'Boston', 'county': 'Lincs'});
      await tester.pump();
      expect(find.text('Boston, Lincs'), findsOneWidget);
      expect(find.text('Same as the start'), findsOneWidget);
      PlannerService().startPlace = null;
    });

    testWidgets('someone not logged in is told first', (tester) async {
      Setup().jwt = '';
      await showPanel(tester);
      expect(find.text('Log in to use Auto-route'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Log in'), findsOneWidget);
      // start, finish, hours, miles and the request
      List<TextField> boxes =
          tester.widgetList<TextField>(find.byType(TextField)).toList();
      expect(boxes.length, 5);
      expect(boxes.every((box) => box.enabled == false), isTrue);
      FilledButton plan = tester.widget(find.byWidgetPredicate(
          (widget) => widget is FilledButton && widget.onPressed == null));
      expect(plan.onPressed, isNull);
    });

    test('a token the server has refused means logging in again', () {
      Setup().jwt = 'expired';
      PlannerService planner = PlannerService();
      expect(planner.needsLogin, isFalse);
      planner.refused(401);
      expect(planner.needsLogin, isTrue);
      expect(planner.canPlan, isFalse);
      planner.refused(200);
      expect(planner.needsLogin, isFalse);
    });
  });

  test('what the API is sent for a place chosen', () {
    expect(PlannerService.placeToSend({'id': 'osm:1', 'name': 'Boston'}),
        {'id': 'osm:1'});
    expect(PlannerService.placeToSend({'here': true, 'lat': 53.0}),
        {'here': true});
    expect(PlannerService.placeToSend({'loop': true}), {'loop': true});
    expect(PlannerService.placeToSend('Skegness'), 'Skegness');
    expect(PlannerService.placeToSend(null), isNull);
  });

  testWidgets(
      "the suggested trip's words can be changed there, and another of its "
      'places chosen to stop at', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    addTearDown(tester.view.resetPhysicalSize);
    CurrentTripItem trip = CurrentTripItem()
      ..aiSuggestion = true
      ..title = 'Fens loop'
      ..subTitle = 'A quiet loop'
      ..body = 'Leave Boston on the B road.';
    addTearDown(CurrentTripItem.reset);
    PlannerService planner = PlannerService();
    planner.status = PlannerStatus.done;
    planner.fields = {'interests': [], 'stops': []};
    Map<String, dynamic> pub(String id, String name, double along) => {
          'id': id,
          'name': name,
          'kind': 'pub',
          'what': 'pub',
          'lat': 53.0,
          'lng': -0.1,
          'along': along,
        };
    planner.result = {
      'trip': {
        'title': 'Fens loop',
        'minutes': 60,
        'km': 50,
        'stops': [pub('a', 'Blue Bell Inn', 0.4)],
        'choices': [pub('b', 'The Chequers', 0.5)],
      }
    };
    await tester.pumpWidget(MaterialApp(
        theme: drivesTheme(),
        home: const Scaffold(
            body: SingleChildScrollView(child: PlannerPanel()))));
    await tester.pump();

    await tester.enterText(
        find.byKey(const Key('tripDetails')), 'Take the lanes to Langrick.');
    expect(trip.body, 'Take the lanes to Langrick.');
    // Auto-route wrote its own
    expect(find.text('Write it for me'), findsNothing);

    await tester.ensureVisible(find.text('Or stop instead (1)'));
    await tester.tap(find.text('Or stop instead (1)'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('The Chequers'));
    await tester.tap(find.text('The Chequers'));
    await tester.pumpAndSettle();
    expect(find.text('Stop here instead of Blue Bell Inn'), findsOneWidget);
    // words changed by Auto-route show in the fields
    trip.body = 'Rewritten for another stop.';
    planner.refused(200);
    planner.clearRefusal();
    await tester.pump();
    expect(find.text('Rewritten for another stop.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    planner.result = null;
    planner.status = PlannerStatus.idle;
  });

  testWidgets(
      'a plan shows its overview and what was asked for; each '
      "stop's story and sources open when wanted", (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    addTearDown(tester.view.resetPhysicalSize);
    PlannerService planner = PlannerService();
    planner.status = PlannerStatus.done;
    planner.fields = {'interests': [], 'stops': []};
    planner.result = {
      'trip': {
        'title': 'Fens, Castles and Dambusters',
        'summary': 'A quiet-road loop north west of Boston.',
        'guide': 'Leave Boston on the B road through Langrick.\n\n'
            'Look up to see the airmen\'s signatures on the ceiling.',
        'road_types': {'motorway': 0, 'a_road': 10, 'b_road': 26, 'minor': 41},
        'a_roads': 13,
        'checks': [
          {'wanted': 'About 1 h 30 min', 'got': '1 h 24 min', 'ok': true},
          {
            'wanted': 'A pub about halfway',
            'got': 'Blue Bell Inn, about 40 min in',
            'ok': true
          },
          {
            'wanted': 'Through Gibralta Point',
            'got': 'not on this route',
            'ok': false
          },
        ],
        'minutes': 84,
        'km': 77,
        'stops': [
          {
            'name': 'Blue Bell Inn',
            'kind': 'pub',
            'what': 'pub',
            'source': 'osm',
            'lat': 53.1,
            'lng': -0.2,
            'why': "The Dambusters' local",
            'along': 0.47,
            'story': 'It was the local of 617 Squadron.',
            'sources': [
              {
                'url':
                    'https://www.visitlincolnshire.com/food-drink/blue-bell-inn/',
                'title': 'Blue Bell Inn'
              }
            ],
          },
          // nothing was found: no story, and nothing the worse for it
          {
            'name': 'Old Mill',
            'kind': 'windmill',
            'what': 'windmill',
            'source': 'osm',
            'why': 'On the way',
            'story': '',
            'sources': [],
          },
        ],
        'choices': [],
      }
    };
    await tester.pumpWidget(MaterialApp(
        theme: drivesTheme(),
        home: const Scaffold(
            body: SingleChildScrollView(child: PlannerPanel()))));
    await tester.pump();

    // the overview: is it the sort of drive they want?
    expect(find.text('Fens, Castles and Dambusters'), findsOneWidget);
    expect(find.text('What you asked for'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsNWidgets(2));
    expect(find.byIcon(Icons.cancel_outlined), findsOneWidget);
    expect(find.textContaining('not on this route', findRichText: true),
        findsOneWidget);
    // each stop in a line or two
    expect(find.text('Blue Bell Inn'), findsOneWidget);
    expect(find.text('pub · about 39 min in'), findsOneWidget);
    expect(find.text('Old Mill'), findsOneWidget);
    // the details wait to be opened
    expect(find.text('It was the local of 617 Squadron.'), findsNothing);
    expect(find.textContaining('B road through Langrick'), findsNothing);

    // where it starts and ends, and a way to another route
    expect(find.text('Current location'), findsOneWidget);
    expect(find.text('Same as the start'), findsOneWidget);
    expect(find.text('Try another route'), findsOneWidget);

    await tester.ensureVisible(find.text('Blue Bell Inn'));
    await tester.tap(find.text('Blue Bell Inn'));
    await tester.pumpAndSettle();
    expect(find.text('It was the local of 617 Squadron.'), findsOneWidget);
    expect(find.text('Source: visitlincolnshire.com'), findsOneWidget);
    expect(find.text("Chosen because: The Dambusters' local"), findsOneWidget);

    expect(tester.takeException(), isNull);
  });
}
