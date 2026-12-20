import 'package:drives/classes/create_trip_stack.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:hive_flutter/adapters.dart';
import '/helpers/log.dart' as developer;
import 'classes/classes.dart';
import '/services/services.dart'; // hide NavigationService;
import 'routes/routes.dart';
import 'models/models.dart';
import 'package:go_router/go_router.dart';
import '../constants.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import '/screens/login_screen.dart';
import '/screens/beta_welcome.dart';
import '/screens/import_export.dart';
import '/screens/main_drawer.dart';
import '/screens/dialogs.dart' show Utility;
import '/theme.dart';

/// Don't want these to be recreated on every build
/// The router's root navigator uses NavigationService().key, which screens
/// such as ScreensAppBarBottom and NavigationService().goBack() rely on. A
/// separate key here left that one unattached (currentContext null).
final GlobalKey<NavigatorState> rootNavigatorKey = NavigationService().key;
final splashBranchKey = GlobalKey<NavigatorState>(debugLabel: 'splash');
final homeBranchKey = GlobalKey<NavigatorState>(debugLabel: 'home');
final publishedBranchKey = GlobalKey<NavigatorState>(debugLabel: 'published');
final mapBranchKey = GlobalKey<NavigatorState>(debugLabel: 'trips');
final myTripsBranchKey = GlobalKey<NavigatorState>(debugLabel: 'myTrips');
final shopBranchKey = GlobalKey<NavigatorState>(debugLabel: 'shop');
final messagesBranchKey = GlobalKey<NavigatorState>(debugLabel: 'messages');
final loginBranchKey = GlobalKey<NavigatorState>(debugLabel: 'login');
final transferBranchKey = GlobalKey<NavigatorState>(debugLabel: 'transfer');
void main() {
  WidgetsBinding widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);
  runApp(const MyApp()); //);
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      // The browser tab's title (it replaces index.html's), as the website's
      title: 'MotaTek Drives',
      theme: drivesTheme(),
      routerConfig:
          appRouter, // Injects your clean browser navigation configuration
    );
  }
}

/// GoRouter simplifies the navigation. A StatefulSell.indexedStack requires a base page
/// BaseShellScreen() over which the other screens displayed in a Stack.
/// 3 Methods for navigating between screens:
///   1 context.go('/screen') Replaces the whole navigation stack - top-level navigation
///   2 context.push('/screen') Pushes onto the stack - can then use pop to go back
///   3 context.pushReplacement('/screen') for one-off transition ie. from login screen to home screen
/// c:\Users\james\Projects\Drives\releases\drives-web.tar.gz
/// docker exec root-api-1 python -m api.db.schema migrate
/// scp "C:/Users/james/Projects/Drives/releases/drives-web.tar.gz" root@64.227.34.217:/root/app/
/// mkdir -p /root/app/static/web && tar --no-same-owner -xzf /root/app/drives-web.tar.gz -C /root/app/static/web && rm /root/app/drives-web.tar.gz

/// A link to Explore - .../#/explore, the website's "Plan a drive". Published
/// and Explore are one page (both branches' route is /map: two pages would
/// each want the one map, and the second showed none), so the link goes to
/// /map and the page is set up in Explore's mode. Set by the redirect: the
/// address is /map long before the app has started.
bool exploreLink = false;

final GoRouter appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/home',
  redirect: (context, state) {
    if (state.uri.path != '/explore') return null;
    exploreLink = true;
    return '/map';
  },
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return BaseShellScreen(
          navigationShell: navigationShell,
          controller: MapService().baseShellController,
        );
      },
      branches: [
        StatefulShellBranch(
          navigatorKey: homeBranchKey,
          routes: [
            GoRoute(
              path: '/home',
              builder: (context, state) => const Home(),
            ),
          ],
        ),
        StatefulShellBranch(
          navigatorKey: publishedBranchKey,
          routes: [
            GoRoute(
              path: '/map',
              builder: (context, state) =>
                  const CreateTrip(mapType: 'published'),
            ),
          ],
        ),
        StatefulShellBranch(
          navigatorKey: mapBranchKey,
          routes: [
            GoRoute(
              path: '/map',
              builder: (context, state) => const CreateTrip(mapType: 'explore'),
            ),
          ],
        ),
        StatefulShellBranch(
          navigatorKey: myTripsBranchKey,
          routes: [
            GoRoute(
              path: '/myTrips',
              builder: (context, state) => const MyTrips(),
            ),
          ],
        ),
        StatefulShellBranch(
          navigatorKey: shopBranchKey,
          routes: [
            GoRoute(
              path: '/shop',
              builder: (context, state) => const Shop(),
            ),
          ],
        ),
        StatefulShellBranch(
          navigatorKey: messagesBranchKey,
          routes: [
            GoRoute(
              path: '/messages',
              builder: (context, state) => Messages(),
            ),
          ],
        )
      ],
    ),
    GoRoute(
      path: '/login',
      pageBuilder: (context, state) {
        return const MaterialPage(
          fullscreenDialog: true, // Native modal transition
          child: LoginScreen(), // Rebuilt fresh every time
        );
      },
    ),

    /// Below is an example of how to pass an object with go_router
    /// There are 3 ways to pass data between screens
    ///   1 passing a simple parameter
    ///   2 reading parameters from the url context.go('/screen?id=5&colour=black)
    ///   3 sending objects using the state.extra method see below
    /// https://verygood.ventures/blog/routing-best-practices-in-flutter/
    GoRoute(
      path: '/transfer',
      name: 'source',
      pageBuilder: (context, state) {
        if (state.extra != null) {
          final tripItem = state.extra! as MyTripItem;
          return MaterialPage(
              fullscreenDialog: true, child: ImportExport(tripItem: tripItem));
        } else {
          return const MaterialPage(
              fullscreenDialog: true, child: ImportExport());
        }
      },
    ),
  ],
);

class BaseShellController {
  _BaseShellScreen? _baseShellScreen;
  void _addState(_BaseShellScreen shellState) {
    try {
      _baseShellScreen = shellState;
    } catch (e) {
      developer.log('Error attaching BaseShellScreen state: ${e.toString()}',
          name: 'error');
    }
  }

  bool get isAttached => _baseShellScreen != null;

  /// Changes page from anywhere - the BottomNav on a phone, the WebAppBar
  /// on the web (e.g. loading a trip from My Trips opens it in Explore)
  void selectPage(int index) {
    if (kIsWeb) {
      _baseShellScreen?._webSelect(index);
    } else {
      MapService().bottomNavController?.selectPage(index);
    }
  }

  /// Web: puts the current page's content back in the SideDrawer, e.g.
  /// when the login screen shown there closes
  void refillSideDrawer() =>
      _baseShellScreen?._fillSideDrawer(NavigationService().page);
}

class BaseShellScreen extends StatefulWidget {
  final StatefulNavigationShell navigationShell;
  final BaseShellController? controller;
  const BaseShellScreen(
      {super.key, required this.navigationShell, this.controller});
  @override
  State<BaseShellScreen> createState() => _BaseShellScreen();
}

class _BaseShellScreen extends State<BaseShellScreen> {
  int currentPageIndex = 0;
  late List<Widget> destinations;
  late Future<bool> initialised;
  @override
  void initState() {
    super.initState();
    widget.controller!._addState(this);

    MapService().webAppBarController ??= WebAppBarController();
    MapService().sideDrawerController ??= SideDrawerController();
    MapService().statusBarController ??= StatusBarController();
    MapService().bottomDrawerController ??= BottomDrawerController();
    MapService().createTripStackController ??= CreateTripStackController();
    MapService().homeController ??= HomeController();
    MapService().myTripsController ??= MyTripsController();
    MapService().messagesController ??= MessagesController();
    MapService().shopController ??= ShopController();
    MapService().fabsController ??= FabsController();
    MapService().baseShellController ??= BaseShellController();
    MapService().bottomNavController ??= BottomNavController();
    MapService().createTripController ??= CreateTripController();
    MapService().persistentAppBarController ??= PersistentAppBarController();
    MapService().messageBoxController ??= MessageBoxController();
    initialised = initialise();
  }

  @override
  Widget build(BuildContext context) {
    MapService().createTripController ??= CreateTripController();
    if (kIsWeb) {
      return _webShell(context);
    }
    return Scaffold(
      appBar: PersistentAppBar(
          controller: MapService().persistentAppBarController!),
      // The one main drawer, opened by the app bar's burger. An edge swipe
      // mustn't open it over the maps (Published 1, Explore 2), where the
      // gesture belongs to the map.
      drawer: const MainDrawer(),
      drawerEnableOpenDragGesture:
          ![1, 2].contains(widget.navigationShell.currentIndex),
      body: _shellBody(),

      bottomNavigationBar: BottomNav(
          controller: MapService().bottomNavController,
          navigationShell: widget.navigationShell),
    );
  }

  /// The web version looks like a web page rather than a phone: the WebAppBar
  /// across the top instead of the app bar and BottomNav, and the SideDrawer
  /// over the left of the page. The SideDrawer holds the portrait screens and
  /// the trip data the BottomDrawer shows on a phone; Home and Shop show the
  /// selected summary tile's details to its right. The SideDrawer, WebAppBar
  /// and StatusBar sit outside the FutureBuilder as initialise() sets them up.
  Widget _webShell(BuildContext context) {
    return Scaffold(
      appBar: WebAppBar(
        context: context,
        appBarController: MapService().webAppBarController,
        sideDrawerController: MapService().sideDrawerController,
        statusBarController: MapService().statusBarController,
        homeController: MapService().homeController,
        onSelect: _webSelect,
        // the page showing - it's rebuilt as the page changes
        selected: NavigationService().page,
      ),
      body: Stack(
        children: [
          _shellBody(),
          SideDrawer(
            context: context,
            width: 0.4,
            maxWidth: 0.7,
            controller: MapService().sideDrawerController,
            webAppBarController: MapService().webAppBarController,
            // clear of the StatusBar below
            bottom: [1, 2].contains(widget.navigationShell.currentIndex)
                ? StatusBar.barHeight
                : 0,
          ),
          // The map pages' hints for the buttons under the mouse, and the
          // map's scale
          if ([1, 2].contains(widget.navigationShell.currentIndex))
            Align(
              alignment: Alignment.bottomLeft,
              child: StatusBar(controller: MapService().statusBarController),
            ),
        ],
      ),
    );
  }

  /// WebAppBar navigation. Published (1) and Explore (2) are the map page.
  /// Favourites (3) is My Trips, split like Home and Shop: the summaries in
  /// the SideDrawer, the selected trip's details to the right.
  /// Messages (5) too: the conversations in the SideDrawer, the selected
  /// one to the right.
  void _webSelect(int index) {
    // On a phone, the last page's drawer may have been put away to show what
    // was chosen in it - the new page's opens as usual (stepAside)
    MapService().sideDrawerController?.newPage();
    // The map pages start with the SideDrawer closed - the user opens it.
    // Closed now, before the page shows: their set-up (which also closes
    // it) waits for the map and the published trips, so the page appeared
    // with the last page's drawer open and then closed it.
    if ([1, 2].contains(index)) {
      MapService().sideDrawerController?.close(animate: false);
    }
    widget.navigationShell.goBranch(index,
        initialLocation: index == widget.navigationShell.currentIndex);
    NavigationService().selected(index);
    UnreadMessages.check();
    // Highlights the button when the page change didn't come from it
    MapService().webAppBarController?.changeButton(index);
    // Published and Explore are one branch, so changing between them doesn't
    // rebuild the shell - and the WebAppBar only shows its new page when it is
    if (mounted) setState(() {});
    // After the branch is built, so its page is attached
    WidgetsBinding.instance.addPostFrameCallback((_) => _fillSideDrawer(index));
  }

  /// Every visit refills the SideDrawer - the branch pages persist, so a
  /// page's own first-build setup only ran the first time it was shown
  Future<void> _fillSideDrawer(int index) async {
    try {
      switch (index) {
        case 0:
          MapService().homeController?.fillSideDrawer();
        case 3:
          MapService().myTripsController?.fillSideDrawer();
        case 4:
          MapService().shopController?.fillSideDrawer();
        case 5:
          MapService().messagesController?.fillSideDrawer();
        case 1 || 2:
          // Published and Explore set up the map too
          await MapService().showPage(index);
      }
    } catch (e) {
      developer.log('Error filling the SideDrawer for page $index: $e',
          name: 'error');
    }
  }

  Widget _shellBody() {
    return FutureBuilder<bool>(
        future: initialised,
        builder: (BuildContext context, snapshot) {
          if (snapshot.hasError) {
            developer.log('Snapshot error: ${snapshot.error}', name: 'error');
            return Center(
                child: Text(
                    'Error getting the data from the server - check the Internet'));
          } else if (snapshot.hasData) {
            return widget.navigationShell;
          } else {
            return const SizedBox(
              width: double.infinity,
              height: double.infinity,
              child: Align(
                alignment: Alignment.center,
                child: CircularProgressIndicator(),
              ),
            );
          }
        });
  }

  /// The page the app opened on - Explore from its link, which lands on
  /// Published's route, the map page they share
  int get _startPage => exploreLink && widget.navigationShell.currentIndex == 1
      ? 2
      : widget.navigationShell.currentIndex;

  /// initialise() loads the MapLibre style from the api, loads the data into Setup() using
  /// Setup().loaded, and initialises the Hive database, and initialises the web specific
  /// UI starting conditions through controllers. All this should happen when the
  /// Splash screen is displayed

  Future<bool> initialise() async {
    await MapService().loadStyle();
    if (kIsWeb) {
      MapService().webAppBarController?.showControls();
      MapService().sideDrawerController?.setFixed(fixed: true);
      MapService().sideDrawerController?.open();
      MapService().sideDrawerController?.setVisible(visible: true);
    }
    try {
      await Setup().loadToken();
      // The app bar was first drawn before this - without redrawing it, it
      // showed nobody logged in
      MapService().persistentAppBarController?.refresh();
      MapService().webAppBarController?.update();
      // The server has this device's notification subscription as it is now
      PushService().refresh();
      // The user's clubs - the club picker, and who may edit the pages
      ClubService().refresh();
      // The badge on Messages
      UnreadMessages.watch();
      // before loaded, which reads the user and the settings from it. (It
      // keeps its files in the app's documents folder, as it always has: the
      // folder passed here was still '' when this ran)
      await Hive.initFlutter();
      // The rest - refreshing the token, the user, the settings and the
      // position - carries on while the app starts
      Setup().loaded;
    } catch (e) {
      developer.log(
          'Main().initialise() Hive.initFlutter() error: ${e.toString()}',
          name: 'error');
    }
    // Beta testers register (or log in) before using the phone app
    if (betaBuild && !kIsWeb && Setup().jwt.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        rootNavigatorKey.currentState?.push(MaterialPageRoute(
            fullscreenDialog: true, builder: (_) => const BetaWelcome()));
      });
    }
    // A link straight to a page, e.g. the website's .../#/explore, or a
    // reload: the router has gone there, but nothing has set the page up,
    // and it's Home that takes the splash screen away
    if (kIsWeb && widget.navigationShell.currentIndex != 0) {
      FlutterNativeSplash.remove();
      int page = _startPage;
      WidgetsBinding.instance.addPostFrameCallback((_) => _webSelect(page));
    }
    return true;
  }
}

/// PersistentAppBar is to solve the problem of GoRouters StatefulBranch that makes the branch pages
/// persist. Changing the appBar UI is problematic so only solution was creating a persistent appBar
/// that mirrors the BottomNav. Now only the body of the pages are built for each page.

class PersistentAppBarController {
  _PersistentAppBarState? _persistentAppBarState;
  void _addState(_PersistentAppBarState navState) {
    try {
      _persistentAppBarState = navState;
    } catch (e) {
      developer.log('error attaching BottomNav().controller: ${e.toString}',
          name: 'error');
    }
  }

  bool _isAttached() => _persistentAppBarState != null;

  void update(String title) {
    if (_isAttached()) {
      _persistentAppBarState?.update(title);
    }
  }

  /// refresh() rebuilds the actions - e.g. the undo / redo buttons
  void refresh() {
    if (_isAttached()) {
      _persistentAppBarState?.refresh();
    }
  }

  /// Back handlers keyed by page (NavigationService().page)
  final Map<int, VoidCallback> _backHandlers = {};

  /// A summary page showing a detail page - e.g. a Messages thread - calls
  /// this so the app bar shows Back while that page is showing. Tapping Back
  /// calls onBack and returns to the burger. onBack null clears it.
  void setBack({required int page, VoidCallback? onBack}) {
    if (onBack == null) {
      _backHandlers.remove(page);
    } else {
      _backHandlers[page] = onBack;
    }
    refresh();
  }
}

class PersistentAppBar extends StatefulWidget implements PreferredSizeWidget {
  final PersistentAppBarController controller;
  final int page;
  final String heading;
  final String subheading;
  final Function(dynamic)? callback;
  const PersistentAppBar(
      {super.key,
      required this.controller,
      this.page = 0,
      this.heading = 'Heading',
      this.subheading = 'Subheading',
      this.callback});
  @override
  State<PersistentAppBar> createState() => _PersistentAppBarState();
  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}

class _PersistentAppBarState extends State<PersistentAppBar> {
  String _title = 'Drives community';
  @override
  void initState() {
    super.initState();
    widget.controller._addState(this);
  }

  void update(String title) {
    setState(() => _title = title.isNotEmpty ? title : _title);
  }

  /// Can be called by CurrentTripItem() while a frame is being built,
  /// so defer the rebuild to after the frame if necessary
  void refresh() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  /// The leading button is the burger (0), which opens the main drawer, or
  /// Back (1) when:
  ///   a page has set a back handler - a summary page showing a detail page
  ///   a trip is being created, edited, tracked or viewed on the map. The
  ///   chips switch it through MapService().leadingWidgetController
  /// This keeps it right when the page or trip changes.
  int _wantedLeadingWidget() {
    if (widget.controller._backHandlers.containsKey(NavigationService().page)) {
      return 1;
    }
    return NavigationService().page == 2 &&
            CurrentTripItem().tripState != TripState.none &&
            CurrentTripItem().tripValues.leadingWidget == 1
        ? 1
        : 0;
  }

  void _onLeadingTap(BuildContext context, int widgetId) {
    if (widgetId == 0) {
      Scaffold.of(context).openDrawer();
      return;
    }
    VoidCallback? onBack =
        widget.controller._backHandlers.remove(NavigationService().page);
    if (onBack != null) {
      onBack();
      MapService().leadingWidgetController.changeWidget(0);
      refresh();
    } else {
      _tripBack(context);
    }
  }

  /// Back from editing returns to viewing the trip, otherwise it clears the
  /// trip - so check first if that would lose an unsaved trip
  void _tripBack(BuildContext context) {
    CurrentTripItem trip = CurrentTripItem();
    if (trip.tripState != TripState.editing && trip.hasUnsavedChanges) {
      String current = trip.title.isEmpty
          ? 'The trip you are working on'
          : '"${trip.title}"';
      Utility().showOkCancelDialog(
          context: context,
          alertTitle: 'Discard unsaved trip?',
          alertMessage: "$current hasn't been saved. Going back will clear it.",
          okValue: 1,
          callback: (value) {
            if (value > -1) _leaveTrip();
          });
    } else {
      _leaveTrip();
    }
  }

  void _leaveTrip() {
    CurrentTripItem().onBackPressed();
    MapService().leadingWidgetController.changeWidget(0);
    MapService()
        .bottomDrawerController
        ?.setContent(content: BottomDrawerItems.none); // <-- closes the drawer
    CurrentTripItem().refreshMap(change: MapUpdates.updateAll);
    MapService().createTripStackController?.refresh();
    refresh();
  }

  /// 0 = none
  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      LeadingWidgetController leading = MapService().leadingWidgetController;
      int wanted = _wantedLeadingWidget();
      if (leading.isAttached && leading.widgetId != wanted) {
        leading.changeWidget(wanted);
      }
    });
    return AppBar(
      backgroundColor: Colors.blue,
      automaticallyImplyLeading: false,
      // Builder gives a context below the shell Scaffold for openDrawer()
      leading: Builder(
        builder: (context) => LeadingWidget(
          controller: MapService().leadingWidgetController,
          onMenuTap: (widgetId) => _onLeadingTap(context, widgetId),
        ),
      ), // IconButton(
      title: Text(
        // a trip on Explore is named, in place of the app's own title
        CurrentTripItem().barTitle.isEmpty
            ? _title
            : CurrentTripItem().barTitle,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 20,
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
      ),
      iconTheme: const IconThemeData(color: Colors.white),
      actions: [
        // Undo / redo waypoints when creating or editing a trip on the map
        if (NavigationService().page == 2)
          ...CurrentTripItem().getActions(
            context: context,
            onUpdate: (_) {
              MapService().createTripStackController?.refresh();
              refresh();
            },
          ),
        if (syncOffered && widget.page == 2)
          IconButton(
            onPressed: () {
              context.push('/transfer');
            },
            icon: Icon(
              Icons.import_export_outlined,
              size: 35,
            ),
          ),
        // Messages: add a contact
        if (NavigationService().page == 5)
          ...?MapService().messagesController?.actions(),
        const HelpButton(size: 35), // this page's documentation
        IconButton(
          onPressed: () => {
            if (Setup().jwt.isEmpty) {context.push('/login')},
          },
          icon: Icon(
            Setup().jwt.isEmpty
                ? Icons.no_accounts_outlined
                : Icons.account_circle_outlined,
            size: 35,
          ),
        )
      ],
    );
  }
}

class BottomNavController {
  _BottomNavState? _bottomNavState;
  void _addState(_BottomNavState navState) {
    try {
      _bottomNavState = navState;
    } catch (e) {
      developer.log('error attaching BottomNav().controller: ${e.toString}',
          name: 'error');
    }
  }

  bool _isAttached() => _bottomNavState != null;

  void update() {
    if (_isAttached()) {
      _bottomNavState?.update();
    }
  }

  void setHighlight(int value) {
    if (_isAttached()) {
      _bottomNavState!.setHighlight(value);
    }
  }

  /// Switch to a bottom nav page from code, e.g. to the map after loading a trip
  void selectPage(int index) {
    if (_isAttached()) {
      _bottomNavState!.selectPage(index);
    }
  }
}

class BottomNav extends StatefulWidget {
  StatefulNavigationShell navigationShell;
  BottomNavController? controller;
  BottomNav({super.key, this.controller, required this.navigationShell});
  @override
  State<BottomNav> createState() => _BottomNavState();
}

class _BottomNavState extends State<BottomNav> {
  late final List<Widget> destinations;
  late int currentPageIndex;
  @override
  initState() {
    super.initState();
    widget.controller?._addState(this);
    destinations = [
      for (int i = 0; i < 6; i++) _navigationDestination(index: i)
    ];
    currentPageIndex = 0;
  }

  void update() {
    setState(() => {});
  }

  void setHighlight(int value) {
    currentPageIndex = value;
  }

  /// Switches to a branch's existing page, as tapping its destination does.
  /// Don't context.push() a branch's route instead - that builds a second
  /// copy of the page, and the map page's MapLibreMap has a GlobalKey.
  void selectPage(int index) {
    widget.navigationShell.goBranch(index,
        initialLocation: index == widget.navigationShell.currentIndex);
    int titleIndex = index; // > 1 ? ++index : index;
    MapService().persistentAppBarController?.update(_titles[titleIndex]);
    NavigationService().selected(index);
    UnreadMessages.check();
    // The branch pages persist, so My Trips re-reads the saved trips each
    // time it's shown - e.g. one just saved on the map
    if (index == 3) {
      MapService().myTripsController?.refresh();
    }
    // Messages fetches what's arrived since it was last shown
    if (index == 5) {
      MapService().messagesController?.refresh();
    }
    // Published and Explore share the one map page - switch its mode, or
    // Explore keeps showing what Published loaded
    if ([1, 2].contains(index)) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => MapService().showPage(index));
    }
    setState(() => currentPageIndex = index);
  }

  final List<String> _titles = [
    'Drives community',
    'Published trips',
    'Explore',
    'My favourites',
    'Marketplace',
    'Messages'
  ];

  @override
  Widget build(BuildContext context) {
    return NavigationBar(
      selectedIndex: currentPageIndex,
      onDestinationSelected: (int index) => selectPage(index),
      surfaceTintColor: DrivesColours.current.brand,
      indicatorColor: DrivesColours.current.brand,
      labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>(
        (Set<WidgetState> states) {
          // If the tab is currently selected:
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: Colors.blue,
            );
          }
          // Unselected tabs: the colour of their icons
          return TextStyle(
            fontSize: 10,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          );
        },
      ),
      destinations: destinations,
    );
  }

  NavigationDestination _navigationDestination({required int index}) {
    // Messages (5) shows how many are waiting to be read
    Widget icon(IconData data) =>
        index == 5 ? UnreadBadge(child: Icon(data)) : Icon(data);
    return NavigationDestination(
      icon: icon(routeNavIcons[index]),
      selectedIcon: icon(routeNavIconsSelected[index]),
      label: routeNavLabels[index],
    );
  }
}
