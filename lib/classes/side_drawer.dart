import '/models/email_item.dart';
import '/services/settings_sync.dart';
import 'dart:math';
import 'package:drives/screens/screens.dart';
import '../routes/my_trips.dart';
import '../classes/classes.dart';
import '../tiles/tiles.dart';
import '../services/services.dart';
import 'package:flutter/material.dart' hide Route;
import 'package:audioplayers/audioplayers.dart';
import 'package:universal_io/universal_io.dart';
import '../constants.dart';
import '/helpers/log.dart' as developer;
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import '/theme.dart';
import '/classes/chip_shortcuts.dart';

/// The Map pages SideDrawer is to allow the following data
/// Trip details on planning and saving
/// Display of waypoints and points of interest

class SideDrawerController {
  _SideDrawerState? _sideDrawerState;

  void _addState(_SideDrawerState sideDrawerState) {
    _sideDrawerState = sideDrawerState;
  }

  /// animate: false closes it at once - e.g. when switching to a map page,
  /// so the page doesn't appear with the drawer open and then close it
  void close({bool animate = true}) {
    try {
      _sideDrawerState?.close(animate: animate);
    } catch (e) {
      debugPrint("Can't close side drawer: ${e.toString()}");
    }
  }

  void refresh() {
    try {
      _sideDrawerState?.refresh();
    } catch (e) {
      debugPrint("Can't refresh side drawer: ${e.toString()}");
    }
  }

  /// Published: opens the drawer at a trip's tile, expanded - e.g. when its
  /// label on the map is tapped
  void showTrip(String uri) => _sideDrawerState?.showTrip(uri);

  void scrollTo({int index = -1}) {
    try {
      _sideDrawerState?.scrollTo(index: index);
    } catch (e) {
      debugPrint("Can't scroll to tile[$index] - ${e.toString()}");
    }
  }

  void open({width = 0}) {
    try {
      _sideDrawerState?.open(width);
    } catch (e) {
      developer.log("Can't open side drawer: ${e.toString()}", name: 'error');
    }
  }

  /// setContent() the controller method for inserting the data into the SideDrawer
  /// May have been also achieved through calling setState() in the parent Screen with
  /// the data to be displayed in the SideDrawer but using a Controller is more flexible:
  /// 1 The list list of published drives for Great Drives
  /// 2 The CurrentTripItem() for My Trip

  ///
  /// The trip being planned: [openPointOfInterest] is the one to open for
  /// its details - just added - and [openHeader] opens the trip's details.
  Future<void> setContent({
    required BottomDrawerItems content,
    List? drawerItems,
    int openPointOfInterest = -1,
    bool openHeader = false,
  }) async {
    drawerItems ??= [];

    if (content != BottomDrawerItems.none || drawerItems.isNotEmpty) {
      try {
        _sideDrawerState?.setContent(
          content: content,
          drawerItems: drawerItems,
          openPointOfInterest: openPointOfInterest,
          openHeader: openHeader,
        );
      } catch (e) {
        developer.log(
            'Error trying to write to the SideDrawer: ${e.toString()}',
            name: 'error');
      }
    } else {
      _sideDrawerState?.close();
    }
  }

  BottomDrawerItems get content =>
      _sideDrawerState?._content ?? BottomDrawerItems.none;

  bool get changed => _sideDrawerState!._changed;

  /// The X at the top of a screen in the drawer - the one way back to what it
  /// held before: it slides (or fades) away and that comes back, open or shut
  /// as it was
  Future<void> restore() async {
    if (_sideDrawerState == null) {
      MapService().baseShellController?.refillSideDrawer();
    } else {
      await _sideDrawerState!.restore();
    }
  }

  /// Before the drawer's put away to bring in another screen (the overflow
  /// menu): whether it was open, for restore()
  void remember() => _sideDrawerState?.remember();

  double getWidth() {
    return _sideDrawerState?.width ?? 0;
  }

  /// How much of the map the drawer leaves out, for fitting things into the
  /// rest: its width - but none when compact (compactWebWidth), where an
  /// open drawer covers the whole map, so the map fits the whole window for
  /// when the drawer is put away
  double get coverWidth {
    _SideDrawerState? state = _sideDrawerState;
    if (state == null || state._compact) return 0;
    return state.width;
  }

  /// Compact (compactWebWidth): the drawer covers the page, so choosing
  /// something in it - Home's article, a trip in Favourites, a conversation -
  /// puts it away to show the page. The page refilling the drawer doesn't
  /// open it again: its handle does, or going to another page (newPage).
  /// Does nothing on a wider window, where the page shows beside the drawer.
  void stepAside() => _sideDrawerState?.stepAside();

  /// A new page is showing - its drawer opens as usual again (stepAside), and
  /// there's nothing of the last page's to go back to
  void newPage() => _sideDrawerState?.newPage();

  int itemsCount() {
    return _sideDrawerState?._tiles.length ?? 0;
  }

  void setFixed({bool fixed = false}) {
    if (_sideDrawerState != null) {
      _sideDrawerState?._fixed = fixed;
    }
  }

  void setVisible({bool visible = true}) {
    if (_sideDrawerState != null) {
      _sideDrawerState?.changeVisibility(visible);
    }
  }

  bool get isAttached => _sideDrawerState != null;

  /// Web: details to the right of the drawer, for the screen in it - e.g.
  /// the clubs console's selected club - the way Home and the other pages
  /// show theirs. Null clears them; so does other content in the drawer.
  void setDetails(Widget? details) => _sideDrawerState?.setDetails(details);

  bool get isOpen => (_sideDrawerState?.width ?? 0) > 20;

  bool get isFixed => _sideDrawerState!._fixed;

  void setWidth(width) {
    try {
      _sideDrawerState?.setWidth(width: width);
    } catch (e) {
      developer.log("Can't close side drawer: ${e.toString()}", name: 'error');
    }
  }
}

class SideDrawer extends StatefulWidget {
  final Function(double)? onChangeWidth;
  final Function(bool)? onOpened;
  final Function(BottomDrawerItems, int)? onUpdate;
  final GlobalKey? globalKey;
  final BuildContext context;
  final double maxWidth;
  final double width;
  final double closedTop;
  final double dividerWidth;

  /// Kept clear at the bottom - the StatusBar on the map pages, which hid
  /// the bottom of the drawer, e.g. a form's buttons
  final double bottom;
  final CurrentTripItem? content;
  SideDrawerController? controller;
  WebAppBarController? webAppBarController;
  final ImageRepository? imageRepository;
  MapLibreMapController? _mapController;

  SideDrawer(
      {super.key,
      required this.context,
      this.controller,
      this.webAppBarController,
      this.globalKey,
      this.maxWidth = 0,
      this.width = 0,
      this.closedTop = 0,
      this.onChangeWidth,
      this.onOpened,
      this.onUpdate,
      this.dividerWidth = 30,
      this.bottom = 0,
      this.content,
      this.imageRepository,
      MapLibreMapController? mapController})
      : _mapController = mapController;

  MapLibreMapController get mapController => _mapController!;

  set mapController(MapLibreMapController controller) =>
      _mapController = controller;

  @override
  State<SideDrawer> createState() => _SideDrawerState();
}

class _SideDrawerState extends State<SideDrawer> with TickerProviderStateMixin {
  double width = 0;
  double contentSide = 0;
  double _mapWidth = 600;
  double _maxWidth = 400;
  double _openWidth = 200;
  int delay = 500;
  bool refreshList = true;

  /// What restore() goes back to, the latest last
  final List<({BottomDrawerItems content, List drawerItems, bool open})> _back =
      [];
  bool? _wasOpen; // remember()
  bool _restoring = false;

  final GlobalKey _animatedContainerKey = GlobalKey();
  final GlobalKey _scrollKey = GlobalKey(); // the tile open for its details
  final PointOfInterestController _pointOfInterestController =
      PointOfInterestController();
  final TripHeaderController _tripHeaderController = TripHeaderController();
  final ItemScrollController _itemScrollController = ItemScrollController();

  BottomDrawerItems _content = BottomDrawerItems.none;
  final Directions _directions = Directions();

  late final ImageRepository imageRepository;

  bool _changed = false;
  List? _drawerItems;

  bool _fixed = true; // going to start on the Home screen
  bool _visible = true;

  /// A phone-sized window (compactWebWidth): the drawer opens over the whole
  /// page, and always has its handle
  bool get _compact => _mapWidth < compactWebWidth;

  /// Compact: put away to show the page (stepAside) - open() leaves it shut
  bool _steppedAside = false;

  /// The width it opens to: the whole window when compact, or the share of
  /// it the shell asks for (SideDrawer.width)
  double get _openWidthNow => _compact
      ? _mapWidth
      : _mapWidth * (widget.width > 0 ? widget.width : 0.4);

  /// Stays shut when compact and put away to show the page (stepAside)
  bool get _keepShut => _compact && _steppedAside;

  void stepAside() {
    if (!_compact || !mounted) return;
    _steppedAside = true;
    delay = 500;
    close();
  }

  @override
  void initState() {
    super.initState;
    if (widget.controller != null) {
      widget.controller!._addState(this);
    }
    imageRepository = widget.imageRepository ?? ImageRepository();
    // The window's width before the first build sets it, in case the drawer
    // is opened first
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isNotEmpty) {
      _mapWidth = views.first.physicalSize.width / views.first.devicePixelRatio;
    }
  }

  void close({bool animate = true}) {
    if (mounted) {
      if (!animate) delay = 1;
      setState(() => width = 0);
      MapService().webAppBarController?.update(); // its caption
      MapService().createTripStackController?.refresh(); // the chips move
    }
  }

  void refresh() {
    if (mounted) {
      refreshList = true;
      setState(() {}); // setContentSide());
    }
  }

  void remember() => _wasOpen = width > 0;

  void newPage() {
    _steppedAside = false;
    _back.clear();
    _wasOpen = null;
  }

  /// Opened over something else, and left with their X (restore): the menu's
  /// screens...
  static const Set<BottomDrawerItems> _menuScreens = {
    BottomDrawerItems.settings,
    BottomDrawerItems.register,
    BottomDrawerItems.myGroups,
    BottomDrawerItems.groups,
    BottomDrawerItems.clubs,
    BottomDrawerItems.invite,
    BottomDrawerItems.myEvents,
    BottomDrawerItems.events,
    BottomDrawerItems.login,
    BottomDrawerItems.transfer,
    BottomDrawerItems.markdownHome,
    BottomDrawerItems.markdownShop,
    BottomDrawerItems.emailGeneral,
    BottomDrawerItems.emailGroup,
    BottomDrawerItems.emailDrive,
    BottomDrawerItems.deleteTrips,
    BottomDrawerItems.deleteUser,
    BottomDrawerItems.console,
    BottomDrawerItems.feedback,
  };

  /// ...and those a chip opens over the trip, which have their X put above
  /// them here (_closeBar), with their name if they haven't one of their own
  static const Map<BottomDrawerItems, String> _chipScreens = {
    BottomDrawerItems.maneuvers: 'Steps',
    BottomDrawerItems.group: 'Group',
    BottomDrawerItems.tripMessages: 'Group messages',
    BottomDrawerItems.planner: '',
  };

  /// Notes what's showing, as [content] is about to take its place. From one
  /// menu screen to another there's nothing to note: the X goes back to what
  /// was there before the menu was used.
  void _noteForRestore(BottomDrawerItems content) {
    final bool over =
        _menuScreens.contains(content) || _chipScreens.containsKey(content);
    if (!over) {
      _back.clear(); // the page's own content
    } else if (!_restoring && content != _content) {
      final int already = _back.indexWhere((was) => was.content == content);
      if (already > -1) {
        _back.removeRange(already, _back.length);
      } else if (!_menuScreens.contains(_content)) {
        _back.add((
          content: _content,
          drawerItems: _drawerItems ?? [],
          open: _wasOpen ?? width > 0,
        ));
      }
    }
    _wasOpen = null;
  }

  Future<void> restore() async {
    if (_restoring || !mounted) return;
    _restoring = true;
    try {
      final was = _back.isEmpty ? null : _back.removeLast();
      const Duration slide = Duration(milliseconds: 500);
      if (_fixed) {
        // Beside a page's summaries it fades, and the page fills it afresh
        setState(() => _visible = false);
        await Future.delayed(slide);
        MapService().baseShellController?.refillSideDrawer();
        await Future.delayed(const Duration(milliseconds: 100));
        if (mounted) setState(() => _visible = true);
      } else {
        // Over the map it slides away, as it arrived
        close();
        await Future.delayed(slide);
        if (!mounted) return;
        if (was == null || was.content == BottomDrawerItems.none) {
          setState(() {
            _content = BottomDrawerItems.none;
            _tiles = [];
            _singleForm = false;
            _details = null;
          });
          MapService().webAppBarController?.update();
        } else {
          // the published trip that was open opens again
          if (was.content == BottomDrawerItems.drives) {
            _openTripUri = MapService().openPublishedTrip;
          }
          await setContent(content: was.content, drawerItems: was.drawerItems);
        }
        if (was?.open ?? false) open(0);
      }
    } finally {
      _restoring = false;
    }
  }

  Widget _closeBar(String title) => Row(children: [
        IconButton(
          icon: Icon(Icons.close, color: DrivesColours.current.ink),
          tooltip: 'Close',
          onPressed: restore,
        ),
        Text(title,
            style: TextStyle(
                color: DrivesColours.current.ink,
                fontSize: 20,
                fontWeight: FontWeight.bold)),
      ]);

  void changeVisibility(bool visible) {
    if (!_keepShut) width = _openWidthNow;
    setState(() => _visible = visible);
  }

  void scrollTo({int index = -1}) {
    if (index > -1) {
      _itemScrollController.scrollTo(
          index: index,
          duration: Duration(milliseconds: 500),
          curve: Curves.easeInOutCubic);
    }
  }

  /// setContent() uses BottomDrawerItems enum to determine how to shred the the CurrentTripItem() data.
  /// The data is displayed in a ListView. Can't use ListView.builder, as that causes problems scrolling
  /// to a GlobalKey, for a tile that the builder may have disposed of.
  /// The CurrentTripItem() data has to be shredded every time the side drawer gets rebuilt, as the
  /// the initiallyExpanded property is set when the tile is created.

  List<Widget> _tiles = [];

  /// Screens that take the whole page, wherever they're opened: the drawer
  /// and what's beside it on blue, with no handle - their X leaves them
  static const Set<BottomDrawerItems> _pageScreens = {
    BottomDrawerItems.emailGeneral,
    BottomDrawerItems.emailGroup,
    BottomDrawerItems.emailDrive,
  };
  bool get _wholePage => _pageScreens.contains(_content);

  /// Contents that are a single full screen (a Scaffold) rather than a list
  /// of tiles. They fill the drawer - in the scrolling list a Scaffold has
  /// no height to lay out in.
  static const Set<BottomDrawerItems> _formContents = {
    BottomDrawerItems.settings,
    BottomDrawerItems.register,
    BottomDrawerItems.myGroups,
    BottomDrawerItems.groups,
    BottomDrawerItems.clubs,
    BottomDrawerItems.invite,
    BottomDrawerItems.myEvents,
    BottomDrawerItems.events,
    BottomDrawerItems.login,
    BottomDrawerItems.transfer,
    BottomDrawerItems.markdownHome,
    BottomDrawerItems.markdownShop,
    BottomDrawerItems.emailGeneral,
    BottomDrawerItems.emailGroup,
    BottomDrawerItems.emailDrive,
    BottomDrawerItems.messages,
    BottomDrawerItems.deleteTrips,
    BottomDrawerItems.deleteUser,
    BottomDrawerItems.console,
    BottomDrawerItems.feedback,
  };
  bool _singleForm = false;

  int _openPointOfInterest = -1;
  bool _openHeader = false;
  Widget? _details; // to the right of the drawer (setDetails)

  void setDetails(Widget? details) {
    if (mounted) setState(() => _details = details);
  }

  Future<void> setContent({
    required BottomDrawerItems content,
    List? drawerItems,
    int openPointOfInterest = -1,
    bool openHeader = false,
  }) async {
    drawerItems ??= [];
    try {
      if (content != _content) {
        _details = null; // they were the last screen's
        // Something else to show - e.g. a menu option - so the drawer opens
        // again, though put away to show the page (stepAside). The page
        // refilling its own content keeps it shut.
        _steppedAside = false;
      }
      _noteForRestore(content);
      _content = content;
      _openPointOfInterest = openPointOfInterest;
      _openHeader = openHeader;
      _drawerItems = drawerItems;
      switch (content) {
        case BottomDrawerItems.home:
          try {
            _tiles = shredMarkdownItems('home');
          } catch (e) {
            developer.log('error shredding homeItems: ${e.toString()}',
                name: 'error');
          }
          break;
        case BottomDrawerItems.trip:
          _tiles = shredCurrentTripItemData();
          break;
        case BottomDrawerItems.group:
          _tiles = groupTiles(); // a group drive's participants
          break;
        case BottomDrawerItems.tripMessages:
          _tiles = tripMessageTiles();
          break;
        case BottomDrawerItems.maneuvers:
          _tiles = shredManeuvers();
          break;
        case BottomDrawerItems.planner:
          _tiles = [const PlannerPanel()];
          break;
        case BottomDrawerItems.drives:
          _tiles = shredTrips();
          break;
        case BottomDrawerItems.favourites:
          _tiles = shredFavourites();
          break;
        case BottomDrawerItems.settings:
          _tiles = [
            ScreensAppBarBottom(
              heading: 'App settings',
              textColor: DrivesColours.current.ink,
              // saves what's been changed, as the drawer's handle does
              leadingButton: IconButton(
                icon: Icon(Icons.close, color: DrivesColours.current.ink),
                tooltip: 'Close',
                onPressed: () {
                  if (_changed) saveSettings();
                  restore();
                },
              ),
              content: SetupView(
                onChange: (value) {
                  _changed = true;
                },
              ),
            )
          ];
          break;
        case BottomDrawerItems.register:
          _tiles = [SignupForm()];
          break;
        case BottomDrawerItems.myGroups:
          _tiles = [GroupForm()];
          break;
        case BottomDrawerItems.groups:
          _tiles = [MyGroupsForm()];
          break;
        case BottomDrawerItems.clubs:
          _tiles = [const ClubsForm()];
          break;
        case BottomDrawerItems.invite:
          _tiles = [IntroduceForm()];
          break;
        case BottomDrawerItems.myEvents:
          _tiles = [GroupDriveForm()];
          break;
        case BottomDrawerItems.events:
          _tiles = [InvitationsScreen()];
          break;
        case BottomDrawerItems.markdownHome:
          try {
            _tiles = [
              MarkdownForm(
                  key: ValueKey('home'), markdownData: {}, dataType: 'home'),
            ];
          } catch (e) {
            developer.log('SideDrawer().setContent() error: ${e.toString()}',
                name: 'error');
          }
          break;
        case BottomDrawerItems.shop:
          _tiles = shredMarkdownItems('shop');
          break;
        case BottomDrawerItems.markdownShop:
          try {
            _tiles = [
              MarkdownForm(
                  key: ValueKey('shop'), markdownData: {}, dataType: 'shop'),
            ];
          } catch (e) {
            developer.log('SideDrawer().setContent() error: ${e.toString()}',
                name: 'error');
          }
          break;
        case BottomDrawerItems.emailGeneral:
        case BottomDrawerItems.emailGroup:
        case BottomDrawerItems.emailDrive:
          final EmailKind kind = switch (content) {
            BottomDrawerItems.emailGroup => EmailKind.group,
            BottomDrawerItems.emailDrive => EmailKind.drive,
            _ => EmailKind.general,
          };
          _tiles = [
            MarkdownForm(
                key: ValueKey(kind.dataType),
                markdownData: {},
                dataType: kind.dataType),
          ];
          break;
        case BottomDrawerItems.deleteTrips:
          _tiles = [const DeleteTripsForm()];
          break;
        case BottomDrawerItems.deleteUser:
          _tiles = [const DeleteUserForm()];
          break;
        case BottomDrawerItems.console:
          _tiles = [const ConsoleForm()];
          break;
        case BottomDrawerItems.feedback:
          _tiles = [const FeedbackForm()];
          break;
        case BottomDrawerItems.transfer:
          // Built by MyTripTile - synchronising a trip with the phone
          _tiles = List<Widget>.from(_drawerItems!);
          break;
        case BottomDrawerItems.login:
          // Closing puts the page's own content back, and the WebAppBar
          // shows the logged-in icon
          _tiles = [
            LoginScreen(onClose: () {
              MapService().webAppBarController?.update();
              restore();
            })
          ];
          break;
        case BottomDrawerItems.messages:
          // Built by the Messages page - the conversations, or logged out
          // the invitation to log in (Messages.sideBarItems())
          _tiles = List<Widget>.from(_drawerItems!);
          break;
        default:
          _tiles = shredCurrentTripItemData();
          break;
      }
      // so does a page's image and message when it has nothing to show
      _singleForm = _formContents.contains(content) ||
          (_tiles.length == 1 && _tiles.first is PageEmptyView);
      refreshList = true;
      // Show the new content - without this it only appeared when something
      // else rebuilt the drawer, so e.g. Home's tiles stayed on other pages
      if (mounted) setState(() {});
      // The WebAppBar's caption describes what's in the drawer
      MapService().webAppBarController?.update();
    } catch (e) {
      developer.log('Error setting SideDrawer setContent(): ${e.toString()}',
          name: 'error');
    }
  }

  String _openTripUri = ''; // the published trip whose tile is open

  void showTrip(String uri) {
    if (_content != BottomDrawerItems.drives) return;
    int index = (_drawerItems ?? []).indexWhere((trip) => trip.uri == uri);
    if (index < 0) return;
    _openTripUri = uri;
    setState(() {
      _tiles = shredTrips();
      _steppedAside = false; // its label was tapped - show the trip
      width = _openWidthNow;
      _visible = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => scrollTo(index: index));
  }

  List<Widget> shredTrips() {
    List<Widget> tiles = [];

    if (_drawerItems!.isNotEmpty) {
      for (int i = 0; i < _drawerItems!.length; i++) {
        tiles.add(
          TripTile(
            // A new tile when it opens - expanded only takes effect then
            key: ValueKey(
                '${_drawerItems![i].uri}${_drawerItems![i].uri == _openTripUri}'),
            index: i,
            tripItem: _drawerItems![i],
            expanded: _drawerItems![i].uri == _openTripUri,
            imageRepository: imageRepository,
          ),
        );
      }
    }
    return tiles;
  }

  /// My Trips: a summary of each saved trip, whose arrow shows the trip's
  /// details to the right (like Home and Shop) - or, with no trips, the
  /// image and message filling the drawer
  List<Widget> shredFavourites() {
    // No trips: a tile in place of their summaries, as Home has its welcome -
    // the image and message are on the page
    if ((_drawerItems ?? []).isEmpty) {
      return [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No saved trips yet',
                  style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.black),
                ),
                const Text(
                  'saved trips are listed here',
                  style: TextStyle(fontSize: 22, color: Colors.black),
                ),
              ],
            ),
          ),
        ),
      ];
    }
    int selected = MapService().myTripsController?.selected ?? -1;
    return [
      for (int i = 0; i < _drawerItems!.length; i++)
        MyTripTile(
          view: MyTripTileView.summary,
          index: i,
          myTripItem: _drawerItems![i],
          selected: i == selected,
          onSelect: () {
            MapService().myTripsController?.select(i);
            stepAside(); // compact: show the trip's details
          },
          onDeleteTrip: (_) {},
          imageRepository: imageRepository,
        ),
    ];
  }

  List<Widget> shredManeuvers() {
    List<Widget> tiles = [];
    _tiles.clear();
    for (int i = 0; i < CurrentTripItem().maneuvers.length; i++) {
      try {
        tiles.add(
          Card(
            key: Key('mc_$i'),
            child: ManeuverTile(
                index: i,
                maneuver: CurrentTripItem().maneuvers[i],
                routes: CurrentTripItem().routes,
                onLongPress: maneuverLongPress),
          ),
        );
      } catch (e) {
        developer.log('Error preparing maneuvers cards: ${e.toString()}',
            name: 'error');
      }
    }
    return tiles;
  }

  void maneuverLongPress(int index) async {
    CurrentTripItem().mapController!.animateCamera(
        CameraUpdate.newLatLng(
          LatLng(
            CurrentTripItem().maneuvers[index].point.y.toDouble(),
            CurrentTripItem().maneuvers[index].point.x.toDouble(),
          ),
        ),
        duration: Duration(milliseconds: 300));

    final String fileName = await getSpeech(
        text:
            'Stop the car you idiot, I want to get out', //CurrentTripItem().maneuvers[index].modifier,
        fileName: 'text.mp3');
    if (fileName.isNotEmpty) {
      final bool exists = await File(fileName).exists();
      if (exists) {
        debugPrint('File size: ${File(fileName).lengthSync}');
        DeviceFileSource source = DeviceFileSource(fileName);
        try {
          final player = AudioPlayer(); //..setReleaseMode(ReleaseMode.stop);
          player.play(source); //(source);
        } catch (e) {
          debugPrint('Error : ${e.toString()}');
        }
      }
    }
    setState(() => _directions.currentIndex = index);
    return;
  }

  /// The shop's admin can drag its tiles up and down (Home's are always
  /// newest first). Not for the placeholders, which aren't on the server.
  bool get _canReorder =>
      _content == BottomDrawerItems.shop &&
      ClubService().canEditPages &&
      (_drawerItems ?? []).length > 1 &&
      _drawerItems!.every((item) => item.url.isNotEmpty);

  /// A tile dragged to a new place: the items follow, the page keeps
  /// showing the item it showed, and the server keeps the order
  void _reorder(int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex--;
    final controller = MapService().shopController;
    final shown = _drawerItems![controller?.index ?? 0];
    final item = _drawerItems!.removeAt(oldIndex);
    _drawerItems!.insert(newIndex, item);
    setState(() => _tiles = shredMarkdownItems('shop'));
    controller?.update({
      'data': shown.markdown,
      'style': shown.style,
      'index': _drawerItems!.indexOf(shown),
    });
    postShopOrder([for (final i in _drawerItems!) i.url]).then((saved) {
      if (!saved && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text("The shop's order couldn't be saved")));
      }
    });
  }

  List<Widget> shredMarkdownItems(String type) {
    List<Widget> tiles = [];
    final controller;

    controller = type == 'home'
        ? MapService().homeController
        : MapService().shopController;

    // Nothing to show - the image and message fill the drawer
    if (_drawerItems!.isEmpty) {
      return [
        type == 'home'
            ? const PageEmptyView(
                icon: Icons.home_outlined,
                heading: 'Welcome to Drives',
                lines: [
                  'News and articles about great trips will appear here.',
                  'Use Explore to plan a trip, or see the trips other drivers '
                      'have Published.',
                ],
              )
            : const PageEmptyView(
                icon: Icons.storefront_outlined,
                heading: 'No offers just now',
                lines: [
                  'Offers from businesses, clubs and motoring events will '
                      'appear here.',
                ],
              ),
      ];
    }

    for (int i = 0; i < _drawerItems!.length; i++) {
      tiles.add(
        Card(
          child: Padding(
            padding: EdgeInsetsGeometry.fromLTRB(5, 5, 5, 5),
            child: Row(children: [
              Expanded(
                flex: 11,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _drawerItems![i].heading,
                      style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: Colors.black),
                    ),
                    Text(
                      _drawerItems![i].subheading,
                      style: TextStyle(fontSize: 22, color: Colors.black),
                    ),
                    Text(
                      _drawerItems![i].author,
                      style: TextStyle(fontSize: 16, color: Colors.black),
                    ),
                    Text(
                      _drawerItems![i].added,
                      style: TextStyle(fontSize: 16, color: Colors.black),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 1,
                child: Column(
                  children: [
                    SizedBox(),
                    IconButton(
                      onPressed: () {
                        // the tiles are built once, so they're built again
                        // for the arrow to show which one is open
                        setState(() {
                          controller!.update(
                            {
                              'data': _drawerItems![i].markdown,
                              'style': _drawerItems![i].style,
                              'index': i,
                            },
                          );
                          _tiles = shredMarkdownItems(type);
                        });
                        stepAside(); // compact: show the article
                      },
                      icon: Icon(
                        Icons.arrow_circle_right_outlined,
                        size: 40,
                        color:
                            controller!.index == i ? Colors.blue : Colors.black,
                      ),
                    ),
                    // the shop's admin drags the tiles into the order
                    // the shop shows them in
                    if (_canReorder)
                      ReorderableDragStartListener(
                        index: i,
                        child: const MouseRegion(
                          cursor: SystemMouseCursors.grab,
                          child: Icon(Icons.drag_handle,
                              size: 30, color: Colors.black54),
                        ),
                      ),
                  ],
                ),
              ),
            ]),
          ),
        ),
      );
    }

    return tiles;
  }

  List<Widget> shredCurrentTripItemData() {
    if (_content != BottomDrawerItems.trip) return [];
    if (_openPointOfInterest >= 0 || _openHeader) {
      // Scroll to the tile that's open for its details
      int index = _openHeader ? 0 : tripPlanTileIndex(_openPointOfInterest);
      WidgetsBinding.instance
          .addPostFrameCallback((_) => scrollTo(index: index));
    }
    return tripPlanTiles(
      openPointOfInterest: _openPointOfInterest,
      openHeader: _openHeader,
      openKey: _scrollKey,
      headerController: _tripHeaderController,
      pointOfInterestController: _pointOfInterestController,
      imageRepository: imageRepository,
      onHeaderUpdate: headingComplete,
      onPointOfInterestUpdate: pointOfInterestComplete,
      onDelete: pointOfInterestDelete,
    );
  }

  void pointOfInterestDelete(int index, int lIndex) {
    CurrentTripItem().removePointOfInterest(index);
    setState(() => _tiles.removeAt(lIndex));
    // Like the BottomDrawer - closes once only the trip's details are left
    if (_tiles.length < 2) close();
  }

  void headingComplete(bool complete) {
    close();
  }

  void pointOfInterestComplete(bool complete) async {
    CurrentTripItem()
        .refreshMap(change: MapUpdates.pointsOfInterest)
        .then((_) => close());
  }

  void open(newWidth) async {
    // Compact and put away to show the page: the page refilling the drawer
    // mustn't open it over what was chosen (stepAside)
    if (_keepShut) return;
    newWidth = _openWidthNow;
    _visible = true;
    bool changed = newWidth != width; //  false;
    try {
      delay = 500;
      width = newWidth;
    } catch (e) {
      developer.log('Error side_drawer.open(): ${e.toString()}', name: 'error');
    }
    try {
      if (mounted && changed) {
        setState(() {});
        // The chips move clear of the drawer
        MapService().createTripStackController?.refresh();
      }
    } catch (e) {
      developer.log('Error side_drawer.open(): ${e.toString()}', name: 'error');
    }
  }

  void setWidth({double width = 0}) {
    width = width;
  }

  Point widgetPosition({required GlobalKey<State<StatefulWidget>> key}) {
    Point pos = Point(0, 0);
    final bnKeyContext = key.currentContext;
    if (bnKeyContext != null) {
      final box = bnKeyContext.findRenderObject() as RenderBox;
      pos = Point(
          box.localToGlobal(Offset.zero).dx, box.localToGlobal(Offset.zero).dy);
    }
    return pos;
  }

  void setContentSide({double offset = 0}) {
    return;
  }

/*
  Following two functions are useful for understanding rebuild problems - don't delete

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    developer.log("DRAWER: Dependencies changed (likely MediaQuery/Keyboard)",
        name: '_keyboard_');
  }

  @override
  void didUpdateWidget(covariant SideDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    developer.log("DRAWER: Parent pushed new widget instance",
        name: '_keyboard_');
  }
*/

  @override
  Widget build(BuildContext context) {
    double dividerWidth = 35;
    _mapWidth = MediaQuery.of(context).size.width;
    // Compact (a phone): it opens over the whole page
    _maxWidth = _compact ? _mapWidth : _mapWidth * widget.maxWidth;
    _openWidth = _openWidthNow;
    // Compact: the handle even beside a page's summaries (fixed), to put
    // the drawer away and see the page
    bool handle = (!_fixed && !_wholePage) || _compact;
    // Below the WebAppBar - the whole window height cut off the bottom of
    // the drawer, e.g. a form's buttons - and above the StatusBar
    double mapHeight = MediaQuery.of(context).size.height -
        (Scaffold.maybeOf(context)?.appBarMaxHeight ?? 0) -
        widget.bottom;

    /// Ensure a fresh set of tiles is generated to ensure the initiallyExpanded value is
    /// set to reflect the completeness of the tile's content.
    /// The flag refreshList ensures that the list is only re-built when the data has changed
    /// otherwise as Flutter calls rebuild that haven't been initiated with a setState(), and that
    /// causes problems with the focus calling the keyboard. It is only set when the controller.refresh()
    /// or controller.setContent() are called.

    double leftPadding = (_fixed || _wholePage) && !_compact ? 10 : 0;
    return FocusScope(
      child: Align(
        alignment: Alignment.bottomLeft,
        // nothing painted (nor catching the mouse) unless it's a whole page
        child: CustomPaint(
          painter: _wholePage && width > 10 ? const _Backdrop() : null,
          child: Padding(
            padding:
                EdgeInsetsGeometry.fromLTRB(leftPadding, 0, 0, widget.bottom),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedContainer(
                  alignment: AlignmentDirectional(0, 0),
                  key: _animatedContainerKey,
                  duration: Duration(milliseconds: delay),
                  curve: Curves.easeOut, // fastOutSlowIn,
                  width: width >= dividerWidth ? width - dividerWidth : 0,
                  height: mapHeight,
                  onEnd: () async {
                    if (widget.onOpened != null) {
                      widget.onOpened!(width > 10);
                    }
                  },
                  // put away, its chips' keys are off
                  child: ShortcutsScope(
                    enabled: width > dividerWidth,
                    child: PointerInterceptor(
                      child: AnimatedOpacity(
                        opacity: _visible ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 500),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(0, 1, 0, 1),
                          child: Container(
                            width:
                                width > dividerWidth ? width - dividerWidth : 0,
                            child: Card(
                              margin: const EdgeInsets.all(4),
                              elevation: 7,
                              shadowColor:
                                  const Color.fromARGB(255, 99, 98, 98),
                              // a full-drawer image keeps the rounded corners
                              clipBehavior: Clip.antiAlias,
                              child: SingleChildScrollView(
                                physics: NeverScrollableScrollPhysics(),
                                child: Container(
                                  width: width,
                                  height: mapHeight,
                                  color: DrivesColours.current.panel,
                                  child: _chipScreens.containsKey(_content)
                                      ? Column(children: [
                                          _closeBar(_chipScreens[_content]!),
                                          Expanded(
                                              child: ScrollablePositionedList
                                                  .builder(
                                                      itemScrollController:
                                                          _itemScrollController,
                                                      itemCount: _tiles.length,
                                                      itemBuilder:
                                                          (navContext, index) =>
                                                              _tiles[index])),
                                        ])
                                      : _singleForm && _tiles.isNotEmpty
                                          ? _tiles.first
                                          : _canReorder
                                              ? ReorderableListView.builder(
                                                  buildDefaultDragHandles:
                                                      false,
                                                  itemCount: _tiles.length,
                                                  onReorder: _reorder,
                                                  itemBuilder: (navContext,
                                                          index) =>
                                                      KeyedSubtree(
                                                          key: ValueKey(
                                                              _drawerItems![
                                                                      index]
                                                                  .url),
                                                          child: _tiles[index]),
                                                )
                                              : ScrollablePositionedList
                                                  .builder(
                                                      itemScrollController:
                                                          _itemScrollController,
                                                      itemCount: _tiles.length,
                                                      itemBuilder:
                                                          (navContext, index) =>
                                                              _tiles[index]),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (handle) ...[
                  GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    child: AbsorbPointer(
                      child: Container(
                        color: const Color.fromARGB(30, 71, 71, 71),
                        width: dividerWidth,
                        height: mapHeight,
                        child: Padding(
                          padding: EdgeInsetsGeometry.fromLTRB(0, 0, 0, 0),
                          // Points the way the drawer will go - right to open,
                          // left to close. It follows the width, so it can't
                          // get out of step however the drawer was moved.
                          child: AnimatedRotation(
                            turns: width > 20 ? 0.5 : 0,
                            duration: const Duration(milliseconds: 300),
                            child: Icon(
                              Icons.arrow_circle_right_outlined,
                              size: dividerWidth,
                              color: DrivesColours.current.brand,
                            ),
                          ),
                        ),
                      ),
                    ),
                    onTap: () {
                      setContentSide();
                      _pointOfInterestController.dismissKeyboard();
                      delay = 500;
                      if (widget.onOpened != null) {
                        widget.onOpened!(width > 10);
                      }
                      // Opened by hand - it stays open as the page refills it
                      if (width <= 10) _steppedAside = false;
                      setState(() => width = width > 10 ? 0 : _openWidth);
                      // The chips move clear of the drawer
                      MapService().createTripStackController?.refresh();
                    },
                    onHorizontalDragEnd: (_) =>
                        MapService().createTripStackController?.refresh(),
                    onHorizontalDragUpdate: (DragUpdateDetails details) {
                      if (delay > 1) setContentSide();
                      if (details.delta.dx > 0) _steppedAside = false;
                      setState(() {
                        delay = 1;
                        width = width + details.delta.dx < _maxWidth
                            ? width + details.delta.dx
                            : _maxWidth;
                        if (widget.onChangeWidth != null) {
                          widget.onChangeWidth!(width);
                        }
                      });
                    },
                  ),
                ],
                // The drawer screen's details, over the page to the right
                if ((_details != null || _wholePage) && width > 10)
                  Expanded(
                    child: PointerInterceptor(
                      child: Container(
                        height: mapHeight,
                        color: Colors.blue,
                        padding: const EdgeInsets.fromLTRB(10, 1, 10, 1),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            color: DrivesColours.current.panel,
                            child: _details,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Backdrop extends CustomPainter {
  const _Backdrop();

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawRect(Offset.zero & size, Paint()..color = Colors.blue);

  @override
  bool shouldRepaint(_Backdrop oldDelegate) => false;
}
