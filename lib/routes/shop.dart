import '/helpers/log.dart' as developer;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import '/constants.dart';
import '/models/other_models.dart';
import '/services/services.dart' hide getPosition;
import '/helpers/helpers.dart';
import '/classes/page_empty_view.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '/theme.dart';

class ShopController {
  _ShopState? _shopState;
  void _addState(_ShopState shopState) {
    _shopState = shopState;
  }

  bool get isAttached => _shopState != null;

  /// The id the server has for the item shown - '' for the welcome, which
  /// isn't on the server yet
  String get currentUri => _shopState!.currentUri;

  void update(Map<String, dynamic> data) {
    if (isAttached) {
      _shopState?.updateData(data);
    }
  }

  int get index => _shopState!._index;
  String getMarkdown() => _shopState!.mdData;
  MdStyleSheet getStyle() => _shopState!._styleSheet;

  /// Web: puts the summary tiles back in the SideDrawer on returning to Shop
  /// - or on closing the Markdown editor, when the page goes back to the
  /// published item it showed
  void fillSideDrawer() {
    _shopState?.showItem();
    _shopState?.sideBarItems(force: true);
  }

  /// The pages shown changed - logging in or out, or joining or leaving a
  /// club (ClubService)
  void reload() => _shopState?.reload();

  /// An item was published from the editor: the page's items are fetched
  /// again, so returning to the page shows it as published
  Future<void> refreshItems({String? select}) async =>
      await _shopState?.refreshItems(select: select);
}

class Shop extends StatefulWidget {
  const Shop({super.key});
  @override
  State<Shop> createState() => _ShopState();
}

class _ShopState extends State<Shop> {
  final GlobalKey _scaffoldKey = GlobalKey();
  final ItemScrollController _itemScrollController = ItemScrollController();
  late MdStyleSheet _styleSheet;
  List<ShopItem> shopItems = [];

  final List<Widget> _sideBarContents = [];
  int _index = 0;
  late Future<bool> _dataLoaded;
  bool _sideDrawerLoaded = false;

  List<Map<String, dynamic>> _images = [];

  /// _handleExternalScroll executes the scrolling of the page content triggered by
  /// the SideDrawer. The ItemScrollController sits in this, the target object. MapService()
  /// just holds the index as a ValueNotifier. It exposes a method - requestScroll(index) that is
  /// used by the SideDrawer to send the required position to scroll to. Being a ValueNotifier the
  /// value is picked up here as the receiver, and the controller scrolls to the required target.
  /// SideDrawer().scroll() --> MapService().requestScroll() --> ShopPage()._handleExternalScroll()

  void _handleExternalScroll() {
    final index = MapService().scrollToSideDrawerIndex.value;
    if (index != null && _itemScrollController.isAttached) {
      _itemScrollController.scrollTo(
        index: index,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  @override
  void initState() {
    super.initState();
    MapService().scrollToSideDrawerIndex.addListener(_handleExternalScroll);
    _styleSheet = MdStyleSheet();
    if (MapService().shopController != null) {
      MapService().shopController!._addState(this);
    }
    _dataLoaded = _getShopData();
  }

  @override
  void dispose() {
    _sideBarContents.clear();
    MapService().scrollToSideDrawerIndex.removeListener(_handleExternalScroll);
    super.dispose();
  }

  /// _getShopData() used to trigger FutureBuilder
  /// Has to be used in the initState() and the result used
  /// in the FutureBuilder
  /// It's going to see if the server is up, and if so copy all the
  /// shop_page items into a local SQLite cache. The shop_tile will
  /// read the data from the cache saving network traffic and ensuring
  /// seamless use when off-lime. It also allows the shop_page to be
  /// displayed before the user has logged in.
  /// Once the user logs in it will check that all the shop_item entries
  /// are up to date and will synchronise the cache with the API data.

  Future<bool> _getShopData() async {
    try {
      List<Map<String, dynamic>> items = await getMarkdownItems(type: 'shop');
      for (int i = 0; i < items.length; i++) {
        shopItems.add(ShopItem.fromMap(map: items[i]));
      }
      _notice = shopItems.isEmpty;
      _published = shopItems.isNotEmpty;
      if (shopItems.isNotEmpty) {
        mdData = shopItems[0].markdown;
        _styleSheet = MdStyleSheet.fromJson(json: shopItems[0].style);
      } else {
        mdData = _noOffers;
        // A tile for the drawer, as Home has its welcome - without one the
        // drawer showed the page's picture as well
        shopItems = [
          ShopItem(
              heading: 'No offers just now',
              subheading: 'please check back soon',
              markdown: _noOffers,
              style: _styleSheet.toJson())
        ];
      }
    } catch (e) {
      developer.log('Error Shop()_getShopData() : ${e.toString()}',
          name: 'error');
      mdData = _unreachable;
      _notice = true;
      // a tile in the drawer too, rather than "no offers"
      shopItems = [
        ShopItem(
            heading: "Can't reach Drives",
            subheading: 'just now - check your connection',
            markdown: _unreachable,
            style: _styleSheet.toJson())
      ];
    }
    return true;
  }

  String mdData = '';

  /// Nothing published to show - the page has words of its own (the welcome,
  /// no offers, or can't reach Drives), shown on a card under an icon
  bool _notice = false;

  /// The server couldn't be reached - so the page says so, rather than
  /// staying blank
  static const String _unreachable = '''

# Can't reach Drives just now

---

Check your connection - or the Drives server may be down for a moment.
This page fills in when Drives can be reached again.
''';

  /// Shop with no offers - on Drives' own pages or a club's
  static const String _noOffers = '''

# Shop

---

There are no offers in the shop just now.

The shop is where businesses, clubs and events for motorists offer things that'll make your trips even better. Please check back soon.
''';

  String mdData2 = '''

# Drives Free Trip Planning App
--- 

Name  | Favorite Color
------------- | -------------
Rooney  | Red
Fred  | Blue
Lisa  | Yellow
Kyle  | Maroon
Sammy  | Blue
  
> blockquote  

>[!INFO]  
>Callout  

  ---

# My New Blog Post

### What I did today!
#### *December 25, 2020*
Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod tempor incididunt ut labore et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat. Duis aute irure dolor in reprehenderit in voluptate velit esse cillum dolore eu fugiat nulla pariatur. Excepteur sint occaecat cupidatat non proident, sunt in culpa qui officia deserunt mollit anim id est laborum.

---

# My Second post about new code!
**Check out this code snippet**

``` dart 
main() {
  var poemLines = lines(poem);
  print(yell(poemLines.first));

  // functions are first-class
  var whisper = (String str) => str.toLowerCase();
  print(poemLines.map(whisper).last);
}
```
''';

  /// The item chosen in the drawer, as published - on closing the Markdown
  /// editor, which left its last text on the page
  void showItem() {
    if (!mounted || shopItems.isEmpty) return;
    ShopItem item = shopItems[_index.clamp(0, shopItems.length - 1)];
    setState(() {
      mdData = item.markdown;
      try {
        _styleSheet = MdStyleSheet.fromJson(json: item.style);
      } catch (_) {}
      _notice = !_published;
    });
  }

  /// Whether what's shown came from the server (not no offers or can't
  /// reach Drives, which are on a card)
  bool _published = false;

  String get currentUri => shopItems.isEmpty
      ? ''
      : shopItems[_index.clamp(0, shopItems.length - 1)].url;

  /// The drawer's arrow sends the item's style as published (a map); the
  /// editor sends a stylesheet
  MdStyleSheet _asStyleSheet(dynamic style) => style is MdStyleSheet
      ? style
      : style is Map<String, dynamic>
          ? MdStyleSheet.fromJson(json: style)
          : _styleSheet;

  void updateData(Map<String, dynamic> data) {
    try {
      setState(() {
        _index = data['index'] ?? _index;
        mdData = data['data'] ?? '';
        _notice = false; // what's being written, as it'll be published
        _styleSheet = _asStyleSheet(data['style']);
        _images = data['images'] ?? _images;
      });
    } catch (e) {
      developer.log('Shop().updateData() error: ${e.toString()}',
          name: 'error');
    }
  }

  /// Fetches the items again without touching the page or the drawer (the
  /// editor may be open there) - the item being shown stays selected
  Future<void> refreshItems({String? select}) async {
    final String shown = select ?? currentUri;
    final List<Map<String, dynamic>> maps =
        await getMarkdownItems(type: 'shop');
    if (!mounted || maps.isEmpty) return;
    final fresh = [for (final map in maps) ShopItem.fromMap(map: map)];
    final int at = fresh.indexWhere((item) => item.url == shown);
    shopItems = fresh;
    _published = true;
    _index = at < 0 ? 0 : at;
  }

  Future<void> reload() async {
    if (!mounted) return;
    setState(() {
      shopItems = [];
      _dataLoaded = _getShopData();
    });
    await _dataLoaded;
    sideBarItems(force: true);
  }

  Widget _getPortraitBody() {
    double leftPadding = kIsWeb ? webPageLeft(context) : 0;
    return _page(leftPadding);
  }

  Widget _page(double leftPadding) {
    Widget page = MarkdownBody(
      data: tidyMarkdown(mdData),
      extensionSet: md.ExtensionSet.gitHubFlavored,
      builders: {
        /// shortcode is the parser name in ShortcodeSyntax()
        'shortcode': SpaceShortcodeBuilder(),
      },
      inlineSyntaxes: [ShortcodeSyntax()],
      imageBuilder: (Uri uri, String? title, String? alt) =>
          imageBuilder(uri, title, alt),
      styleSheet:
          _notice ? noticeStyleSheet(context) : _styleSheet.markdownStyleSheet,
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(leftPadding + 10, 5, 10, 5), //   all(8.0),
      child: ClipRRect(
        borderRadius: BorderRadiusGeometry.all(Radius.circular(10.0)),
        child: Container(
          color: DrivesColours.current.panel,
          child: _notice
              ? PageNotice(
                  icon: mdData == _unreachable
                      ? Icons.cloud_off_outlined
                      : Icons.storefront_outlined,
                  child: page)
              : Padding(
                  // a margin from the drawer
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 5),
                  child: SingleChildScrollView(child: page),
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    WakelockPlus.enable();

    /// Ensure the Side Drawer is populated AFTER this screen is built.
    WidgetsBinding.instance.addPostFrameCallback((_) => sideBarItems());
    return Scaffold(
      backgroundColor: Colors.blue,
      key: _scaffoldKey,
      // The main drawer is on the shell Scaffold in main.dart
      //    appBar: kIsWeb

      body: FutureBuilder<bool>(
        future: _dataLoaded,
        builder: (BuildContext context, snapshot) {
          if (snapshot.hasError) {
            debugPrint('Snapshot error: ${snapshot.error}');
            return Center(
                child: Text(
                    'Error getting the data from the server - check the Internet'));
          } else if (snapshot.hasData) {
            return _getPortraitBody();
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
        },
      ),
    );
  }

  /// force refills it when returning to Shop - otherwise only the first
  /// build fills it, as build() calls this on every rebuild, and each
  /// rebuild put the summaries back over Edit Shop page's editor
  void sideBarItems({bool force = false}) async {
    await _dataLoaded;
    // Even with no items - otherwise the last page's summaries stayed
    if (kIsWeb && mounted && (force || !_sideDrawerLoaded)) {
      _sideDrawerLoaded = true;
      MapService().sideDrawerController!.open();
      MapService()
          .sideDrawerController!
          .setContent(content: BottomDrawerItems.shop, drawerItems: shopItems);
      MapService().sideDrawerController!.setFixed(fixed: true);
      MapService().sideDrawerController!.setVisible(visible: true);
    }
  }
}
