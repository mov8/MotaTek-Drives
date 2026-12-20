import 'package:flutter/foundation.dart';
import 'dart:async';
import '/helpers/log.dart' as developer;
import '/screens/messages_summary.dart';
import 'package:flutter/material.dart';
import '/models/other_models.dart';
import '/classes/classes.dart';
import '/screens/screens.dart';
import '/services/services.dart';
import 'package:socket_io_client/socket_io_client.dart' as sio;
import '/constants.dart';
import '/theme.dart';
import 'package:go_router/go_router.dart';

/// Messages route supports 3 message views:
/// 1 Summary - the user and group messages are mixed
/// 2 Group messages
/// 3 User messages
/// Messages initiates with the Summary View
/// it changes the view by changing the body: content Widget
///

class MessagesController {
  _MessagesState? _messagesState;

  void _addState(_MessagesState messagesState) {
    _messagesState = messagesState;
  }

  bool get isAttached => _messagesState != null;

  void showDetails(tileIndex) => _messagesState!.showDetails(tileIndex);

  /// Web: the conversations in the SideDrawer (or, logged out, the message)
  void fillSideDrawer() => _messagesState?.refresh();

  /// Fetches what's arrived - each time the page is shown, as it stays built
  void refresh() => _messagesState?.refresh();

  /// Web: shows a conversation to the right of the SideDrawer
  void select(int index) => _messagesState?.select(index);

  /// The app bar's buttons on the Messages page, on both platforms
  List<Widget> actions({Color colour = Colors.white}) =>
      _messagesState?.actions(colour: colour) ?? [];
}

class Messages extends StatefulWidget {
  int index;
  Function(int)? onSelect;
  Function? onBackClick;
  MessagesController? controller;
  WebAppBarController? webAppBarController;
  Messages({
    super.key,
    this.index = -1,
    this.controller,
    this.webAppBarController,
    this.onSelect,
    this.onBackClick,
  });
  @override
  State<Messages> createState() => _MessagesState();
}

class _MessagesState extends State<Messages> {
  final GlobalKey _scaffoldKey = GlobalKey();
  // The conversations, or the selected conversation's messages
  late Future<bool> _dataLoaded;
  List<MailItem> _mailItems = [];
  List<Message> _messages = [];
  late int _tileSelected; // = -1;
  bool _addContact = false;
  bool _unreachable = false; // the server couldn't be reached
  // The message being written, and the conversation it's for
  final TextEditingController _draft = TextEditingController();
  String _draftFor = '';
  bool _sending = false;
  // Web: the browser asks about notifications only when something is clicked
  bool _offerNotifications = false;
  String _announced = ''; // the token the connection was announced with
  String _loadedFor = ''; // whose messages these are
  AppLifecycleListener? _lifecycle;

  /// The conversations - or none, noting the server couldn't be reached
  Future<void> _loadConversations() async {
    List<MailItem>? items = await getMessagesByGroup();
    _unreachable = items == null;
    _mailItems = items ?? [];
  }

  sio.Socket socket = sio.io(urlBase, <String, dynamic>{
    // sio.Socket socket = sio.io('http://192.168.1.10:5000', <String, dynamic>{
    'transports': ['websocket'], // Specify WebSocket transport
    'autoConnect': false, // Prevent auto-connection
  });
  @override
  void initState() {
    super.initState();
    (widget.controller ?? MapService().messagesController)?._addState(this);
    _tileSelected = widget.index;
    socket.onError(
        (data) => developer.log('Error: ${data.toString()}', name: 'error'));
    // (again after every reconnection, so the server knows who this is)
    socket.onConnect((_) => _announce());
    socket.on('message_from_group', (_) => _received());
    socket.on('user_message', (_) => _received());
    _connect();
    // The connection is let go while Drives is in the background, or its tab
    // is hidden - holding it, the server thought the messages had been seen,
    // and sent no notification. Coming back fetches whatever arrived.
    void away() => socket.disconnect();
    void back() => NavigationService().page == 5 ? refresh() : _connect();
    // (a browser tab is only ever hidden - it isn't paused)
    _lifecycle = kIsWeb
        ? AppLifecycleListener(onHide: away, onShow: back)
        : AppLifecycleListener(onPause: away, onResume: back);
    _loadedFor = Setup().user.email;
    _dataLoaded = getMessages();
    // Web: the first visit fills the SideDrawer once the page is built - the
    // shell's fillSideDrawer() came before there was a page to ask
    if (kIsWeb) WidgetsBinding.instance.addPostFrameCallback((_) => refresh());
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    // Closes the connection - it was left open on leaving Messages
    socket.dispose();
    _draft.dispose();
    super.dispose();
  }

  /// Connects, as whoever is logged in now - the page may have been built
  /// before they logged in, or while someone else was
  void _connect() {
    try {
      if (Setup().jwt.isEmpty || _announced != Setup().jwt) {
        if (socket.connected) socket.disconnect();
      }
      if (Setup().jwt.isNotEmpty && !socket.connected) socket.connect();
    } catch (e) {
      developer.log('error connecting to socket.io: ${e.toString()}',
          name: 'error');
    }
  }

  /// Tells the server who this connection is, so messages reach it
  void _announce() {
    if (Setup().jwt.isEmpty) return;
    _announced = Setup().jwt;
    socket.emit('user_connect', {'token': _announced});
  }

  /// A message has just arrived. With the page showing it's fetched (which
  /// marks it read) - otherwise showing the page fetches it
  void _received() {
    if (!mounted) return;
    NavigationService().page == 5 ? refresh() : UnreadMessages.check();
  }

  MailItem? get _openItem =>
      _tileSelected > -1 && _tileSelected < _mailItems.length
          ? _mailItems[_tileSelected]
          : null;

  String _key(MailItem item) =>
      item.isGroup ? 'group ${item.id}' : 'user ${item.id}';

  Future<List<Message>> _fetch(MailItem item) =>
      item.isGroup ? getGroupMessages(item.id) : getUserMessages(item.id);

  /// Fetches the conversations, and the open one's messages, without
  /// clearing the page while it does - what's being written stays put
  Future<void> _reload() async {
    if (!mounted) return;
    _connect();
    if (Setup().jwt.isEmpty || _loadedFor != Setup().user.email) {
      // logged out, or in as someone else: none of this is theirs
      _loadedFor = Setup().user.email;
      _leaveThread();
      _mailItems = [];
      if (Setup().jwt.isEmpty) {
        setState(() {});
        return;
      }
    }
    MailItem? open = _openItem;
    List<MailItem>? items = await getMessagesByGroup();
    if (!mounted) return;
    if (items == null) {
      // keep what's showing, if anything is
      setState(() => _unreachable = _mailItems.isEmpty);
      return;
    }
    int selected = -1;
    List<Message> messages = [];
    if (open != null) {
      selected = items.indexWhere((item) => _key(item) == _key(open));
      if (selected < 0) {
        // a contact just added: the server lists them once there's a message
        items.add(open);
        selected = items.length - 1;
      }
      messages = await _fetch(open);
      if (!mounted) return;
    }
    // another conversation was chosen meanwhile - it's loading itself
    if (_openItem != open) return;
    setState(() {
      _unreachable = false;
      _mailItems = items;
      _tileSelected = selected;
      _messages = messages;
    });
    UnreadMessages.check(); // opening a conversation reads it
  }

  /// Back to the conversations
  void _leaveThread() {
    _tileSelected = -1;
    _messages = [];
    _draft.clear();
    _draftFor = '';
    if (!kIsWeb) {
      MapService().persistentAppBarController?.setBack(page: 5);
    }
  }

  void showDetails(int tileIndex) {}

  Future<bool> getMessages() async {
    if (Setup().jwt.isEmpty) return true; // the invitation to log in
    MailItem? item = _openItem;
    if (item == null) {
      await _loadConversations();
      return true;
    }
    try {
      List<Message> messages = await _fetch(item);
      if (_openItem == item) _messages = messages;
      UnreadMessages.check(); // they're read now
      return true;
    } catch (e) {
      developer.log('Error messages.dart getMessages() ${e.toString()}',
          name: 'error');
      return false;
    }
  }

  /// Sends what's been written. It shows as sent only once the server says
  /// it has it - otherwise it stays in the box, with why
  Future<void> _send() async {
    MailItem? item = _openItem;
    String text = _draft.text.trim();
    if (item == null || text.isEmpty || _sending) return;
    setState(() => _sending = true);
    String problem = await _deliver(item, text);
    if (!mounted) return;
    setState(() => _sending = false);
    if (problem.isEmpty) {
      if (_draftFor == _key(item) && _draft.text.trim() == text) {
        _draft.clear();
      }
    } else {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(problem)));
    }
    await refresh(); // the conversation as the server has it
  }

  /// '' once the server has the message, otherwise what to tell the user
  Future<String> _deliver(MailItem item, String text) async {
    _connect();
    // (sent while unconnected, it would be held, and might go much later)
    for (int i = 0; i < 50 && !socket.connected; i++) {
      await Future.delayed(const Duration(milliseconds: 100));
    }
    if (!socket.connected) {
      return "Not sent - Drives can't be reached. Check your connection and "
          'try again.';
    }
    Completer<dynamic> reply = Completer<dynamic>();
    socket.emitWithAck(item.isGroup ? 'group_message' : 'user_message', {
      'token': Setup().jwt,
      'message': text,
      if (item.isGroup) 'group_id': item.id else 'user_email': item.email,
    }, ack: ([dynamic answer]) {
      if (!reply.isCompleted) reply.complete(answer);
    });
    dynamic answer = await reply.future
        .timeout(const Duration(seconds: 10), onTimeout: () => null);
    if (answer is Map && answer['ok'] == true) return '';
    if (answer is Map && answer['error'] != null) {
      return 'Not sent - ${answer['error']}';
    }
    return "Drives didn't confirm that was sent - check the conversation "
        'before sending it again.';
  }

  /// Logged out: an invitation to log in - the whole screen on a phone, the
  /// whole SideDrawer on the web
  Widget _loggedOutView() {
    return PageEmptyView(
      icon: Icons.forum_outlined,
      heading: 'Keep in touch',
      lines: const [
        'Message another Drives user, or a whole group driving together.',
        'Log in to use Messages.',
      ],
      buttonLabel: 'Log in',
      onButton: () => kIsWeb
          ? MapService()
              .sideDrawerController
              ?.setContent(content: BottomDrawerItems.login)
          : context.push('/login'),
    );
  }

  /// Logged in, with no conversations yet: a way to start one - the whole
  /// screen on a phone, the page beside the SideDrawer on the web (a
  /// phone-sized window's drawer, which covers the page)
  Widget _noConversationsView() {
    return PageEmptyView(
      icon: Icons.forum_outlined,
      heading: 'No messages yet',
      lines: const [
        'Message one person, or a whole group driving together.',
        'Add a contact to start a conversation.',
      ],
      buttonLabel: 'Add a contact',
      onButton: () {
        _addContact = true;
        kIsWeb ? sideBarItems() : setState(() {});
      },
    );
  }

  /// Web, with no conversations to list: a tile in place of their summaries -
  /// the image and message are on the page, as on Favourites
  Widget _stateTile(String heading, String line) {
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.only(top: tileGap / 2),
        child: SizedBox(
          width: double.infinity,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(heading,
                      style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Colors.black)),
                  Text(line,
                      style:
                          const TextStyle(fontSize: 18, color: Colors.black)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Web: why there are no conversations to list, if there aren't - what the
  /// page shows, and the drawer's tile - or null
  ({Widget view, String heading, String line})? _nothingToList() {
    if (Setup().jwt.isEmpty) {
      return (
        view: _loggedOutView(),
        heading: 'Not logged in',
        line: 'log in to see your conversations'
      );
    }
    if (_mailItems.isNotEmpty) return null;
    if (_unreachable) {
      return (
        view: _unreachableView(),
        heading: 'No connection',
        line: "your conversations can't be shown"
      );
    }
    return (
      view: _noConversationsView(),
      heading: 'No messages yet',
      line: 'conversations are listed here'
    );
  }

  /// Web: whether the page beside the drawer shows - not in a phone-sized
  /// window, where the drawer covers it
  bool get _pageShows => MediaQuery.of(context).size.width >= compactWebWidth;

  /// The server couldn't be reached: say so, with a way to try again - the
  /// whole screen on a phone, the whole SideDrawer on the web
  Widget _unreachableView() {
    return PageEmptyView(
      icon: Icons.cloud_off_outlined,
      heading: "Can't reach Drives just now",
      lines: const [
        'Check your connection - the Drives server may also be down for a '
            'moment.',
        'Your messages will be here when Drives can be reached.',
      ],
      buttonLabel: 'Try again',
      onButton: () {
        if (kIsWeb) {
          refresh();
        } else {
          setState(() {
            _dataLoaded = getMessages();
          });
        }
      },
    );
  }

  Widget _getPortraitBody() {
    if (Setup().jwt.isEmpty) {
      return _loggedOutView();
    }
    if (_unreachable && _tileSelected == -1) return _unreachableView();
    if (_mailItems.isEmpty && !_addContact) return _noConversationsView();
    if (_openItem != null) return _thread();
    // Scrolls - the keyboard takes half the screen
    return SingleChildScrollView(
      child: MessagesSummaryForm(
        mailItems: _mailItems,
        onTap: (index) => onSummaryTileTap(index: index),
        onNewContact: () => setState(() => _addContact = false),
        addContact: _addContact,
      ),
    );
  }

  Widget _thread() {
    MailItem item = _openItem!;
    return MessageThread(
      key: ValueKey(_key(item)),
      messages: _messages,
      name: item.name,
      isGroup: item.isGroup,
      controller: _draft,
      sending: _sending,
      onSend: _send,
      autofocus: item.sent == 0 && item.received == 0,
    );
  }

  /// Opens a conversation - what was being written to another is dropped
  void _open(int index) {
    _tileSelected = index;
    _messages = []; // not the last one's, while these load
    String key = _openItem == null ? '' : _key(_openItem!);
    if (key != _draftFor) _draft.clear();
    _draftFor = key;
    _dataLoaded = getMessages();
  }

  /// If a summary tile is tapped we want to change the WebAppBarContent to reflect the tile
  /// selected, and the content in the Side Drawer. For some reason if a setState() is called
  /// then the Side Drawer becomes inactive, after the MessagesDetail is shown.
  onSummaryTileTap({required int index}) {
    if (kIsWeb) {
      select(index);
    } else {
      // The app bar shows Back while the thread is showing
      MapService().persistentAppBarController?.setBack(
            page: NavigationService().page,
            onBack: () {
              if (!mounted) return;
              setState(() => _tileSelected = -1);
              _refreshAppBar();
              refresh(); // the counts have changed
            },
          );
      // Load the conversation's messages - the summaries are already here
      setState(() => _open(index));
      _refreshAppBar();
    }
  }

  /// Each time the page is shown: fetches what's arrived - the user may have
  /// logged in, or been sent messages, since the page was built
  Future<void> refresh() async {
    await _reload();
    if (!mounted || !kIsWeb) {
      if (mounted) _refreshAppBar();
      return;
    }
    _offerNotifications = await PushService().canOffer;
    if (!mounted) return;
    // Like the other pages, the first conversation shows straight away
    if (_mailItems.isNotEmpty && _openItem == null) {
      select(0);
      return;
    }
    _refreshAppBar();
    await sideBarItems();
  }

  /// The phone's app bar button: add a contact - with the conversations, so
  /// only while they're showing. The web's is at the top of the SideDrawer
  /// (sideBarItems()).
  List<Widget> actions({Color colour = Colors.white}) {
    if (Setup().jwt.isEmpty) return [];
    return [
      if (!kIsWeb && _openItem == null)
        HelpTip(
          helpKey: 'bar.addContact',
          child: IconButton(
            icon: Icon(Icons.person_add_outlined, size: 30, color: colour),
            onPressed: () => setState(() => _addContact = true),
          ),
        ),
    ];
  }

  void _refreshAppBar() => kIsWeb
      ? MapService().webAppBarController?.update()
      : MapService().persistentAppBarController?.refresh();

  /// Web: loads the conversation and shows it to the right
  void select(int index) {
    setState(() => _open(index));
    _refreshAppBar();
    sideBarItems(); // highlights the conversation
  }

  /// Web: a browser only asks about notifications when something's clicked,
  /// so they can't simply be on, as on a phone
  Widget _notificationOffer() {
    Future<void> answer(bool on) async {
      String problem = '';
      if (on) {
        problem = await PushService().enable();
      } else {
        await PushService().disable(); // and don't ask again
      }
      if (!mounted) return;
      if (problem.isNotEmpty) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(problem)));
      }
      _offerNotifications = await PushService().canOffer;
      await sideBarItems();
    }

    return ListTile(
      leading: const Icon(Icons.notifications_on_outlined),
      title: const Text('Be told about new messages'),
      subtitle: Wrap(spacing: 8, children: [
        FilledButton(
            onPressed: () => answer(true), child: const Text('Turn on')),
        TextButton(
            onPressed: () => answer(false), child: const Text('No thanks')),
      ]),
    );
  }

  /// Web: the conversations fill the SideDrawer, with a button to add a
  /// contact - or, logged out, the image and invitation to log in
  Future<void> sideBarItems() async {
    if (!kIsWeb || !mounted || NavigationService().page != 5) return;
    if (_tileSelected == -1) await _dataLoaded; // the conversations
    final nothing = _nothingToList();
    // (a contact being added is typed into the list)
    final bool adding = _addContact && Setup().jwt.isNotEmpty && !_unreachable;
    // a phone-sized window's drawer covers the page, so it has it all
    final bool all = nothing != null && !adding && !_pageShows;
    // The drawer's top bar: its name, and what adds to the list - as on the
    // other screens in it
    final Widget top = ListTile(
      title: const Text('Messages',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      trailing: Setup().jwt.isEmpty || _unreachable
          ? null
          : HelpTip(
              helpKey: 'bar.addContact',
              child: FilledButton.tonalIcon(
                onPressed: () {
                  _addContact = true;
                  sideBarItems();
                },
                icon: const Icon(Icons.person_add_outlined),
                label: const Text('Add contact'),
              ),
            ),
    );
    final Widget content = all
        ? nothing.view
        : Container(
            color: Colors.white,
            child: Column(children: [
              top,
              if (_offerNotifications) _notificationOffer(),
              Expanded(
                child: nothing != null && !adding
                    ? _stateTile(nothing.heading, nothing.line)
                    : SingleChildScrollView(
                        child: MessagesSummaryForm(
                          mailItems: _mailItems,
                          selected: _tileSelected,
                          onTap: (index) {
                            select(index);
                            // compact: show the conversation
                            MapService().sideDrawerController?.stepAside();
                          },
                          onNewContact: () {
                            _addContact = false;
                            sideBarItems();
                          },
                          addContact: _addContact,
                        ),
                      ),
              ),
            ]),
          );
    MapService().sideDrawerController!.open();
    MapService().sideDrawerController!.setContent(
        content: BottomDrawerItems.messages, drawerItems: [content]);
    MapService().sideDrawerController!.setFixed(fixed: true);
    MapService().sideDrawerController!.setVisible(visible: true);
  }

  /// Web: the selected conversation, to the right of the SideDrawer - or,
  /// with none to list, why
  Widget _webDetails() {
    final Widget? page = _pageShows ? _nothingToList()?.view : null;
    if (page == null && (Setup().jwt.isEmpty || _openItem == null)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(webPageLeft(context) + 10, 5, 10, 5),
      child: page == null
          ? _thread()
          : ClipRRect(borderRadius: BorderRadius.circular(10), child: page),
    );
  }

  onDetailBackTap() {
    if (kIsWeb && widget.onBackClick != null) {
      widget.onBackClick!();
    }
  }

  Map<String, String> getHeadings() {
    Map<String, String> headings = {
      'heading': 'Drives Messaging',
      'subheading': 'Chat with groups or individuals'
    };
    if (_tileSelected > -1) {
      if (_mailItems[_tileSelected].isGroup) {
        headings['heading'] =
            'Group message - ${_mailItems[_tileSelected].name}';
        headings['subheading'] =
            'messages received: ${_mailItems[_tileSelected].received} - sent ${_mailItems[_tileSelected].sent}';
      } else {
        headings['heading'] =
            'User message - ${_mailItems[_tileSelected].name}';
        headings['subheading'] =
            'unread messages: ${_mailItems[_tileSelected].unreadMessages}';
      }
    }

    return headings;
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      // The conversations are in the SideDrawer (sideBarItems())
      return Scaffold(
        backgroundColor: Colors.blue,
        body: FutureBuilder<bool>(
          future: _dataLoaded,
          builder: (BuildContext context, snapshot) => snapshot.hasData
              ? _webDetails()
              : const Center(child: CircularProgressIndicator()),
        ),
      );
    } else {
      return Scaffold(
        backgroundColor: Colors.blue,
        key: _scaffoldKey,
        // The main drawer is on the shell Scaffold in main.dart
        //     appBar: PersistentAppBar(
        //         controller: MapService().persistentAppBarController!, page: 5),

        body: FutureBuilder<bool>(
          future: _dataLoaded,
          builder: (BuildContext context, snapshot) {
            if (snapshot.hasError) {
              debugPrint('Snapshot error: ${snapshot.error}');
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
            throw ('Error - FutureBuilder in main.dart');
          },
        ),
      );
    }
  }
}
