import '/classes/send_email_dialog.dart';
import '/models/email_item.dart';
import 'package:drives/routes/create_trip.dart';
import 'package:drives/routes/home.dart';
import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import '../models/models.dart';
import '../services/services.dart';
import '/helpers/log.dart' as developer;
import 'classes.dart';
import '../constants.dart';
import '../services/website.dart';
import '../helpers/version_helpers.dart';

/// There is a bit of a design inconsistency between the way the Web app and mobile app does. In the
/// mobile app all six screens are separate routes, so the bottom nav does a simple route load for each.
/// In the Web app Published, Explore, Favourites, Shop and Messages are all the single Explore Route
/// with the Published, Favourites, Shop and Messages being injected into the SideDrawer where they can
/// keep their Mobile aspect ratio.

class WebAppBarController {
  _WebAppBarState? _webAppBarState;

  void _addState(_WebAppBarState webAppBarState) {
    _webAppBarState = webAppBarState;
  }

  void showControls() {
    if (_webAppBarState != null) {
      _webAppBarState!.showControls();
    }
  }

  void update() {
    if (_webAppBarState != null) {
      _webAppBarState!.update();
    }
  }

  bool get isAttached => _webAppBarState != null;
  void changeButton(int id) {
    assert(isAttached, 'Controller must be attached to widget');
    try {
      _webAppBarState?.changeButton(id);
    } catch (e) {
      debugPrint('Error changing button: ${e.toString()}');
    }
  }

  int get buttonIndex => _webAppBarState!._selected;
}

class WebAppBar extends StatefulWidget implements PreferredSizeWidget {
  final BuildContext context;
  final LeadingWidgetController? controller;
  final CreateTripController?
      tripController; // <-- Changes the data for CreateTrips
  final WebAppBarController? appBarController;
  final SideDrawerController? sideDrawerController;
  final StatusBarController? statusBarController;
  final HomeController? homeController;
  final Function(int)? onSelect;

  final int selected;

  WebAppBar({
    super.key,
    required this.context,
    this.controller,
    this.appBarController,
    this.tripController,
    this.sideDrawerController,
    this.statusBarController,
    this.homeController,
    this.selected = 0,
    this.onSelect,
  });

  @override
  State<WebAppBar> createState() => _WebAppBarState();

  /// One row, as the website's menu bar - and the line under it
  static const double barHeight = 64;

  /// PreferredSize interface must have the following
  @override
  Size get preferredSize => const Size.fromHeight(barHeight + 1);
}

class _WebAppBarState extends State<WebAppBar> {
  String _version = '';

  late int _selected;
  bool _showControls = false;
  bool _menuExists = false;
  final GlobalKey _menuButtonKey = GlobalKey();

  /// Narrower than this the six page links don't fit, so there's one button
  /// with a menu of them
  static const double _linksWidth = 1080;

  /// Narrower than this the link to the website is in the overflow menu
  static const double _websiteLinkWidth = 1220;

  /// The website's menu bar colours (modern.css)
  static const Color _ink = Color(0xFF0F172A); // --ink
  static const Color _text = Color(0xFF334155); // --text
  static const Color _muted = Color(0xFF64748B); // --muted
  static const Color _line = Color(0xFFE2E8F0); // --line
  static const Color _linkInk = Color(0xFF1565C0); // --brand
  static const Color _linkTint = Color(0xFFEAF3FD); // --brand-tint
  static const Color _accent = Color(0xFFFF9800); // --accent, the main button

  @override
  void initState() {
    super.initState();
    versionLine().then((version) => _version = version);
    if (widget.appBarController != null) {
      widget.appBarController!._addState(this);
    }
    _selected = widget.selected;
  }

  void changeButton(int value) {
    setState(() => _selected = value);
  }

  void showControls() {
    setState(() => _showControls = true);
  }

  void update() {
    setState(() {});
  }

  double get _width => MediaQuery.of(context).size.width;

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false,
      iconTheme: const IconThemeData(color: _text),
      shape: const Border(bottom: BorderSide(color: _line)),
      toolbarHeight: WebAppBar.barHeight,
      titleSpacing: 0,
      centerTitle: false,
      title: !_showControls
          ? Padding(
              padding: const EdgeInsets.only(left: 20), child: _brand(context))
          : _width < _linksWidth
              ? _compactControls(context)
              : _controls(context),
    );
  }

  /// The website's brand - the logo, and its name if [named]. It goes Home.
  Widget _brand(BuildContext context, {bool named = true}) {
    return InkWell(
      onTap: () => navigate(context, 0),
      borderRadius: BorderRadius.circular(999),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipOval(
            child: Image.asset('assets/images/logo.png', width: 36, height: 36),
          ),
          if (named) ...[
            const SizedBox(width: 10),
            const Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: 'Drives'),
                  TextSpan(
                    text: '  by MotaTek',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: _muted),
                  ),
                ],
              ),
              style: TextStyle(
                  fontSize: 20, fontWeight: FontWeight.w700, color: _ink),
            ),
          ],
        ],
      ),
    );
  }

  /// The name of the trip on Explore - nothing otherwise
  Widget _tripName() {
    final String name = CurrentTripItem().barTitle;
    if (name.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Tooltip(
        message: name, // all of a long one
        child: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
              fontSize: 17, fontWeight: FontWeight.w600, color: _ink),
        ),
      ),
    );
  }

  /// The page's own buttons and its help
  List<Widget> _pageActions(BuildContext context) => [
        ...CurrentTripItem().getActions(
            context: context, colour: _text, unavailable: Colors.black26),
        const HelpButton(size: 26, colour: _text), // its documentation
      ];

  /// Brand on the left; the pages, then the buttons, on the right
  Widget _controls(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
      child: Row(
        children: [
          _brand(context),
          // the trip on Explore is named, in the space between
          Expanded(child: _tripName()),
          for (int i = 0; i < routeNavLabels.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              // what the page is for - its help's summary
              child: HelpTip(
                helpKey: 'page.${HelpService.mainPages[i]}',
                child: _pageLink(context, i),
              ),
            ),
          if (_width >= _websiteLinkWidth) ...[
            const SizedBox(width: 6),
            TextButton(
              onPressed: _openWebsite,
              style: _linkStyle(selected: false),
              child: const Text('Website'),
            ),
          ],
          const SizedBox(
              height: 28, child: VerticalDivider(width: 25, color: _line)),
          ..._pageActions(context),
          const SizedBox(width: 6),
          _account(),
          const SizedBox(width: 2),
          HelpTip(helpKey: 'bar.menu', child: _menuButton(context)),
        ],
      ),
    );
  }

  Widget _menuButton(BuildContext context) => IconButton(
        key: _menuButtonKey,
        icon: const Icon(Icons.more_vert, color: _text),
        onPressed: () => _showCustomMenu(context),
      );

  /// Logged out, the website's main button, to log in. Logged in, the user's
  /// initials, which open their details. (A crossed-out person looked like
  /// something wrong.)
  Widget _account() {
    final bool loggedIn = Setup().jwt.isNotEmpty;
    final String initials = [Setup().user.forename, Setup().user.surname]
        .map((name) => name.trim())
        .where((name) => name.isNotEmpty)
        .map((name) => name[0].toUpperCase())
        .join();
    return HelpTip(
      helpKey: 'bar.account',
      child: loggedIn
          ? IconButton(
              // The phone's screens, in the SideDrawer like the other forms
              onPressed: () =>
                  setSideDrawerContent(content: BottomDrawerItems.register),
              icon: CircleAvatar(
                radius: 17,
                backgroundColor: _linkInk,
                child: initials.isEmpty
                    ? const Icon(Icons.person, size: 20, color: Colors.white)
                    : Text(initials,
                        style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Colors.white)),
              ),
            )
          : FilledButton(
              onPressed: () =>
                  setSideDrawerContent(content: BottomDrawerItems.login),
              style: FilledButton.styleFrom(
                backgroundColor: _accent,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                minimumSize: Size.zero,
                visualDensity: VisualDensity.standard,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              child: const Text('Log in'),
            ),
    );
  }

  void _openWebsite() => openWebsite(context, Uri.parse(urlWebsite));

  /// A page button styled as the website's menu links: flat text in a
  /// rounded pill, tinted when the mouse is over it, and the page you're on
  /// pale with blue text
  ButtonStyle _linkStyle({required bool selected}) => TextButton.styleFrom(
        foregroundColor: selected ? _linkInk : _text,
        backgroundColor: selected ? _linkTint : Colors.transparent,
        overlayColor: _linkInk,
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        minimumSize: Size.zero,
        // the web's desktop density took 8px off the padding
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: TextStyle(
          fontSize: 15,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
        ),
      );

  Widget _pageLink(BuildContext context, int i) {
    Widget link = TextButton(
      onPressed: () => navigate(context, i),
      style: _linkStyle(selected: _selected == i),
      child: Text(routeNavLabels[i]),
    );
    // Messages (5) shows how many are waiting to be read
    return i == 5 ? UnreadBadge(child: link) : link;
  }

  /// A narrow window (_linksWidth): the logo, then one button showing the
  /// page, which opens a menu of them (_showPageMenu), then the page's
  /// actions and help, the account and the overflow menu.
  Widget _compactControls(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: Row(
        children: [
          // (a phone has no room for the name)
          _brand(context, named: _width >= compactWebWidth),
          const SizedBox(width: 8),
          // (the badge: Messages is in this button's menu)
          UnreadBadge(
            child: TextButton(
              key: _pageButtonKey,
              onPressed: () => _showPageMenu(context),
              style: _linkStyle(selected: true).copyWith(
                  padding: const WidgetStatePropertyAll(
                      EdgeInsets.fromLTRB(14, 8, 6, 8))),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(routeNavLabels[_selected]),
                  const Icon(Icons.arrow_drop_down, color: _linkInk),
                ],
              ),
            ),
          ),
          // (a phone has no room for the trip's name)
          Expanded(
              child: _width < compactWebWidth
                  ? const SizedBox.shrink()
                  : _tripName()),
          // The page's actions - scrolling sideways if there are more
          // than fit
          Flexible(
            child: Align(
              widthFactor: 1,
              alignment: Alignment.centerRight,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                reverse: true,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: _pageActions(context),
                ),
              ),
            ),
          ),
          _account(),
          _menuButton(context),
        ],
      ),
    );
  }

  final GlobalKey _pageButtonKey = GlobalKey();

  /// Compact: the menu of the six pages, under the page button
  Future<void> _showPageMenu(BuildContext context) async {
    final RenderBox button =
        _pageButtonKey.currentContext!.findRenderObject() as RenderBox;
    final RenderBox overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox;
    final RelativeRect position = RelativeRect.fromRect(
      Rect.fromPoints(
        button.localToGlobal(Offset(0, button.size.height), ancestor: overlay),
        button.localToGlobal(button.size.bottomRight(Offset.zero),
            ancestor: overlay),
      ),
      Offset.zero & overlay.size,
    );
    // The page changes once the menu has closed - changing it from the item's
    // onTap, with the menu still open, threw (the router rebuilt its pages
    // under the menu) and left the menu open
    final int? page = await showMenu<int>(
      context: context,
      position: position,
      menuPadding: EdgeInsets.zero,
      items: [
        for (int i = 0; i < routeNavLabels.length; i++)
          PopupMenuItem<int>(
            value: i,
            padding: EdgeInsets.zero,
            child: _overMap(
              Row(
                children: [
                  Icon(
                    _selected == i
                        ? routeNavIconsSelected[i]
                        : routeNavIcons[i],
                    color: _selected == i ? Colors.blue : Colors.black87,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    routeNavLabels[i],
                    style: TextStyle(
                      fontWeight:
                          _selected == i ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                  if (i == 5) ...[
                    const SizedBox(width: 14),
                    const UnreadBadge(child: SizedBox(width: 8, height: 16)),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
    if (page != null && mounted) navigate(this.context, page);
  }

  /// Gets the menu to overcome the Navigator issue when using a Static Stack architecture
  /// The Navigator belongs to the lowest Static layer, so pop-ups have problems finding a
  /// canvas to paint on. This represents the first fix.
  /// todo follow the new solution of adding a Global key for the upper overlaid UI elements
  /// as implemented for the side drawer.
  /// getPopupMenuItems() creates the list of PopupMenuItems from the data.

  void _showCustomMenu(BuildContext context) async {
    if (!_menuExists) {
      _menuExists = true;
      if (!_menuExists || _menuExists) {
        // 1. Find the position of the button on the screen
        final RenderBox button =
            _menuButtonKey.currentContext!.findRenderObject() as RenderBox;
        // The WebAppBar is inside the router's navigator now, so its own
        // context finds the overlay - the old uiKey belonged to the old shell
        final RenderBox overlay =
            Overlay.of(context).context.findRenderObject() as RenderBox;
        final RelativeRect position = RelativeRect.fromRect(
          Rect.fromPoints(
            button.localToGlobal(Offset.zero, ancestor: overlay),
            button.localToGlobal(
                button.size.bottomRight(Offset.zero), // .zero),
                ancestor: overlay),
          ),
          Offset.zero & overlay.size,
        );
        // 2. Use showMenu with the ROOT navigator's context
        await showMenu<String>(
          constraints: BoxConstraints(minWidth: 250),
          // the items fill the menu, so the map underneath gets none of the
          // mouse (see _overMap())
          menuPadding: EdgeInsets.zero,
          context: context,
          position: position,
          items: getPopupMenuItems(),
        );
        _menuExists = false;
      }
    }
  }

  /// Opens a menu option in the SideDrawer. An editor shows its changes on
  /// its page, so that page first - shown, and its drawer filled - then the
  /// editor.
  Future<void> _openOption(Map option) async {
    // the documentation is the website's, shown as its other pages are
    if (option['key'] == 'docs') {
      _menuExists = false;
      // after the menu has closed
      await Future.delayed(const Duration(milliseconds: 300));
      if (mounted) await openWebsite(context, Uri.parse(urlDocs));
      return;
    }
    if (option['key'] == 'emails') return _chooseEmailKind();
    if (option['key'] == 'sendEmail') {
      _menuExists = false;
      await Future.delayed(const Duration(milliseconds: 300));
      if (mounted) await showSendGeneralEmail(context);
      return;
    }
    int? page = switch (option['key']) {
      'markdownHome' => 0,
      'markdownShop' => 4,
      _ => null,
    };
    if (page != null && NavigationService().page != page) {
      MapService().baseShellController?.selectPage(page);
      bool attached() => page == 0
          ? MapService().homeController?.isAttached ?? false
          : MapService().shopController?.isAttached ?? false;
      for (int i = 0; i < 30 && !attached(); i++) {
        await Future.delayed(const Duration(milliseconds: 100));
      }
      await Future.delayed(const Duration(milliseconds: 600));
    }
    setSideDrawerContent(content: option['drawer']);
  }

  /// "Edit / add emails": which kind, then the editor for it
  Future<void> _chooseEmailKind() async {
    _menuExists = false;
    // after the menu has closed
    await Future.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    final BottomDrawerItems? content = await showMenu<BottomDrawerItems>(
      context: context,
      position: RelativeRect.fromLTRB(
          MediaQuery.sizeOf(context).width, kToolbarHeight, 0, 0),
      items: [
        for (final (content, kind) in [
          (BottomDrawerItems.emailGeneral, EmailKind.general),
          (BottomDrawerItems.emailGroup, EmailKind.group),
          (BottomDrawerItems.emailDrive, EmailKind.drive),
        ])
          PopupMenuItem(
            value: content,
            padding: EdgeInsets.zero,
            child: _overMap(Text(kind.title)),
          ),
      ],
    );
    if (content != null) await setSideDrawerContent(content: content);
  }

  /// The overflow menu: the drawerOptions with an icon. MotaTek staff also
  /// get the control panel (and removing trips and users); whoever looks
  /// after the pages shown - a club's admin, or MotaTek staff for Drives'
  /// own - gets Edit Home page, Edit Shop page and the emails, from any page.
  List<PopupMenuEntry<String>> getPopupMenuItems() {
    _menuExists = true;
    bool staff = Setup().user.type >= 3;
    List<PopupMenuEntry<String>> menuItems = drawerOptions
        .where((map) {
          if ((map['iconData'] ?? '') == '') return false;
          if (['deleteTrips', 'deleteUser', 'console'].contains(map['key'])) {
            return staff;
          }
          if (['markdownHome', 'markdownShop', 'emails', 'sendEmail']
              .contains(map['key'])) {
            return ClubService().canEditPages;
          }
          // Until how clubs work is settled (after the NEC show)
          if (map['key'] == 'clubs') return false;
          return true;
        })
        .map<PopupMenuEntry<String>>(
          (e) => PopupMenuItem(
            onTap: () => _openOption(e),
            value: e['key'],
            padding: EdgeInsets.zero,
            child: _overMap(
              HelpTip(
                helpKey: 'menu.${e['key']}',
                child: Row(
                  key: Key('pmi${e['key']}'),
                  children: [
                    e['iconData'],
                    SizedBox(
                      width: 10,
                    ),
                    Text(drawerOptionText(e)),
                  ],
                ),
              ),
            ),
          ),
        )
        .toList();

    if (_width < _websiteLinkWidth) {
      menuItems.add(PopupMenuItem(
        onTap: _openWebsite,
        value: 'website',
        padding: EdgeInsets.zero,
        child: _overMap(
          const Row(children: [
            Icon(Icons.public, size: 30),
            SizedBox(width: 10),
            Text('motatek.com website'),
          ]),
        ),
      ));
    }
    // which version this is, at the foot - not something to choose
    if (_version.isNotEmpty) {
      menuItems.add(PopupMenuItem(
        enabled: false,
        padding: EdgeInsets.zero,
        child: _overMap(Text(_version, style: const TextStyle(fontSize: 13))),
      ));
    }
    return menuItems;
  }

  /// A menu item over the map: the whole item takes the mouse, as the
  /// SideDrawer does - the map underneath moved, and showed its hints, as
  /// the mouse went over the menu
  Widget _overMap(Widget child) => PointerInterceptor(
        child: Container(
          constraints: const BoxConstraints(
              minWidth: 250, minHeight: kMinInteractiveDimension),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: AlignmentDirectional.centerStart,
          child: child,
        ),
      );

  /// navigate changes the pages for the app note:
  ///   The only real page changes are:
  ///   - Home
  ///   - Explore
  ///   - Shop
  ///   all the other pages in the web version are handled by the side drawer
  ///   navigate uses the NavigationService() singleton that holds the whole app's
  ///   context. This is important, because the persistent widgets WebAppBar() and
  ///   SideDrawer() are created before the main navigation is defined.
  void navigate(BuildContext context, int index) {
    _menuExists = false;

    // The SideDrawer collapses on the map pages, where the map matters;
    // elsewhere it holds the page's summaries and stays open
    MapService().sideDrawerController!.setFixed(fixed: ![1, 2].contains(index));
    // (the shell sets up the page once it's built - _webSelect, by onSelect)
    if (widget.onSelect != null) {
      widget.onSelect!(index);
    }

    setState(() => _selected = index);
    return;
  }

  Future<void> setSideDrawerContent(
      {required BottomDrawerItems content, List<Widget>? drawerData}) async {
    drawerData ??= [];
    _menuExists = false;
    try {
      widget.sideDrawerController!.remember(); // open or shut, to go back to
      if (widget.sideDrawerController!.isFixed) {
        widget.sideDrawerController!.setVisible(visible: false);
        await Future.delayed(Duration(milliseconds: 500));
        widget.sideDrawerController!
            .setContent(content: content, drawerItems: drawerData);
        await Future.delayed(Duration(milliseconds: 500));
        widget.sideDrawerController!.setVisible(visible: true);
      } else {
        widget.sideDrawerController!.close();
        await Future.delayed(Duration(milliseconds: 500));
        widget.sideDrawerController!
            .setContent(content: content, drawerItems: drawerData);
        await Future.delayed(Duration(milliseconds: 500));
        widget.sideDrawerController!.open();
      }
    } catch (e) {
      developer.log('Error PopupMenuButton.onSelect(): ${e.toString()}',
          name: 'error');
    }
  }
}
