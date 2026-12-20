// The website shown without leaving Drives.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:drives/classes/website_panel.dart';
import 'package:drives/classes/website_frame_stub.dart';
import 'package:drives/constants.dart';
import 'package:drives/services/website.dart';

void main() {
  test('the website is told Drives is showing it, keeping the place', () {
    expect(websiteForApp(Uri.parse('${urlDocs}my_trip/#follow')).toString(),
        '${urlDocs}my_trip/?app=drives#follow');
    expect(websiteForApp(Uri.parse('$urlWebsite?page=2')).queryParameters,
        {'page': '2', 'app': 'drives'});
  });

  test('with a trip on the map, it says the way back is to the plan', () {
    expect(websiteForApp(Uri.parse(urlWebsite), planning: true).queryParameters,
        {'app': 'drives', 'back': 'plan'});
  });

  Future<void> open(WidgetTester tester, {bool planning = false}) async {
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => TextButton(
                onPressed: () => showWebsitePanel(
                    context, websiteForApp(Uri.parse(urlWebsite)),
                    planning: planning),
                child: const Text('the app')))));
    await tester.tap(find.text('the app'));
    await tester.pumpAndSettle();
    expect(find.text('$urlWebsite?app=drives'), findsOneWidget);
  }

  /// A message from the website
  Future<void> says(WidgetTester tester, String message) async {
    tester.widget<WebsiteFrame>(find.byType(WebsiteFrame)).onMessage(message);
    await tester.pumpAndSettle();
  }

  testWidgets("the website's own button is the way back", (tester) async {
    await open(tester);
    await says(tester, 'ready');
    await tester.pump(WebsitePanel.patience);
    expect(find.text('Back to Drives'), findsNothing, reason: 'no bar');

    await says(tester, 'back');

    expect(find.byType(WebsitePanel), findsNothing);
    expect(find.text('the app'), findsOneWidget);
  });

  testWidgets('without that, the panel has its own bar', (tester) async {
    await open(tester, planning: true);
    expect(find.text('Back to plan'), findsNothing, reason: 'not straight off');
    await tester.pump(WebsitePanel.patience);

    await tester.tap(find.text('Back to plan'));
    await tester.pumpAndSettle();

    expect(find.byType(WebsitePanel), findsNothing);
  });

  testWidgets('the bar comes back for a page with no button', (tester) async {
    await open(tester);
    await says(tester, 'ready');
    await says(tester, 'loaded');
    await tester.pump(WebsitePanel.patience);
    await tester.pumpAndSettle();
    expect(find.text('Back to Drives'), findsOneWidget);

    await says(tester, 'ready');
    expect(find.text('Back to Drives'), findsNothing);
  });

  testWidgets("the browser's Back closes it, and the app stays where it was",
      (tester) async {
    final GoRouter router = GoRouter(initialLocation: '/shop', routes: [
      for (String page in ['/home', '/shop'])
        GoRoute(
            path: page,
            builder: (context, _) => TextButton(
                onPressed: () => showWebsitePanel(
                    context, websiteForApp(Uri.parse(urlWebsite))),
                child: Text('on $page'))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('on /shop'));
    await tester.pumpAndSettle();

    // what Back does: the browser hands the router the page before
    await router.routeInformationProvider
        .didPushRouteInformation(RouteInformation(uri: Uri.parse('/home')));
    await tester.pumpAndSettle();

    expect(find.byType(WebsitePanel), findsNothing);
    expect(find.text('on /shop'), findsOneWidget);
  });
}
