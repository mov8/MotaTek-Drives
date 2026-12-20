import 'package:flutter/foundation.dart';
import '/tiles/tiles.dart';
import 'package:flutter/material.dart';
import '/models/models.dart';
import '/classes/classes.dart';
import '/services/services.dart';
import '/helpers/helpers.dart';
import '/constants.dart';
import '/screens/vehicle_details.dart';
import '/theme.dart';

class InvitationsScreen extends StatefulWidget {
  /// The invitations in [state] - the API's, unless a test says otherwise
  final Future<List<EventInvitation>> Function({int state}) load;

  const InvitationsScreen(
      {super.key, setup, this.load = getInvitationsByUser});

  @override
  State<InvitationsScreen> createState() => _InvitationsScreenState();
}

class _InvitationsScreenState extends State<InvitationsScreen> {
  late Future<bool> dataloaded;

  List<EventInvitation> invitations = [];

  /// Answers not yet sent, by invitation: accepted (2) or declined (1) - the
  /// last one given
  final Map<String, int> _answers = {};
  List<String> overflowPrompts = [];
  List<void Function()> overflowMethods = [];
  List<Icon> overflowIcons = [];
  @override
  void initState() {
    super.initState();
    setOverflows();
    dataloaded = dataFromWeb();
  }

  Future<bool> dataFromWeb() async {
    invitations = await widget.load(state: 2);
    return true;
  }

  int _count(int state) => _answers.values.where((a) => a == state).length;

  String _counted(int state, String verb) => _count(state) == 0
      ? ''
      : 'You have $verb ${_count(state)} '
          'invitation${_count(state) > 1 ? 's' : ''}';

  String get _heading => _counted(1, 'declined').isNotEmpty
      ? _counted(1, 'declined')
      : _counted(2, 'accepted');

  String get _subHeading =>
      _counted(1, 'declined').isNotEmpty ? _counted(2, 'accepted') : '';

  void _answer(EventInvitation invitation, int state) => setState(() {
        invitation.accepted = state;
        _answers[invitation.id] = state;
      });

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return ScreensAppBarBottom(
        heading: "Events to which I've been invited",
        prompt: 'Swipe right to accept, left to decline.',
        updateHeading: _heading,
        updateSubHeading: _subHeading,
        update: _answers.isNotEmpty,
        overflowPrompts: overflowPrompts,
        overflowIcons: overflowIcons,
        overflowMethods: overflowMethods,
        showOverflow: true,
        showAction: _answers.isNotEmpty,
        updateMethod: (update) => _update(update: update),
        textColor: DrivesColours.current.ink,
        content: FutureBuilder<bool>(
          future: dataloaded,
          builder: (BuildContext context, snapshot) {
            if (snapshot.hasError) {
              debugPrint('Snapshot has error: ${snapshot.error}');
            } else if (snapshot.hasData) {
              return portraitView();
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
            throw ('Error - FutureBuilder introduce.dart');
          },
        ),
      );
    } else {}
    return Scaffold(
      backgroundColor: Colors.blue,
      appBar: ScreensAppBar(
        heading: 'Group drive invitations',
        prompt: 'Swipe right to accept, left to decline.',
        updateHeading: _heading,
        updateSubHeading: _subHeading,
        update: _answers.isNotEmpty,
        overflowPrompts: overflowPrompts,
        overflowIcons: overflowIcons,
        overflowMethods: overflowMethods,
        showOverflow: true,
        showAction: _answers.isNotEmpty,
        updateMethod: (update) => _update(update: update),
      ),
      body: FutureBuilder<bool>(
        future: dataloaded,
        builder: (BuildContext context, snapshot) {
          if (snapshot.hasError) {
            debugPrint('Snapshot has error: ${snapshot.error}');
          } else if (snapshot.hasData) {
            return portraitView();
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
          throw ('Error - FutureBuilder introduce.dart');
        },
      ),
    );
  }

  Future<void> _show(int state) async {
    final List<EventInvitation> found = await widget.load(state: state);
    if (mounted) setState(() => invitations = found);
  }

  Widget portraitView() {
    return Column(children: [
      if (invitations.isNotEmpty)
        Expanded(
          child: SizedBox(
            height: (MediaQuery.of(context).size.height -
                AppBar().preferredSize.height -
                kBottomNavigationBarHeight -
                20 * 0.93), // 200,
            child: ListView.builder(
              itemCount: invitations.length,
              itemBuilder: (context, index) {
                final EventInvitation invitation = invitations[index];
                return Dismissible(
                  // The same tile for the same invitation: a new key each
                  // time made it again, so it shut as soon as it opened
                  key: ValueKey(invitation.id),
                  confirmDismiss: (direction) async {
                    if (direction != DismissDirection.startToEnd) return true;
                    _answer(invitation, 2);
                    return false;
                  },
                  onDismissed: (direction) {
                    _answers[invitation.id] = 1;
                    setState(() => invitations.remove(invitation));
                  },
                  // a short swipe is enough - on a wide screen 40% of it
                  // was a long way to drag, and it sprang back
                  dismissThresholds: const {
                    DismissDirection.startToEnd: 0.2,
                    DismissDirection.endToStart: 0.3,
                  },
                  // what each way does
                  background: Container(
                    color: Colors.green.shade200,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.only(left: 20),
                    child: const Icon(Icons.thumb_up_outlined, size: 30),
                  ),
                  secondaryBackground: Container(
                    color: Colors.red.shade200,
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    child: const Icon(Icons.thumb_down_outlined, size: 30),
                  ),
                  child: GroupDriveInvitationTile(
                    eventInvitation: invitation,
                    onJoin: () => startDrive(invitation),
                    onDownload: () => saveDrive(invitation),
                    onRespond: (state) => _answer(invitation, state),
                  ),
                );
              },
            ),
          ),
        ),
      if (invitations.isEmpty)
        SizedBox(
          width: MediaQuery.of(context).size.width,
          height: MediaQuery.of(context).size.height - 200,
          child: Align(
            alignment: Alignment.center,
            child: Padding(
              padding: EdgeInsetsGeometry.fromLTRB(
                  0, (MediaQuery.of(context).size.height - 350) / 2, 0, 30),
              child: Column(
                children: [
                  Text(
                    "You haven't got any upcoming invitations.",
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    "Why not organise a trip yourself?",
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
        ),
    ]);
  }

  void setOverflows() {
    overflowPrompts = [
      'Show all invitations',
      'All excluding declined',
      'Only future invitations'
    ];
    overflowIcons = [
      Icon(Icons.checklist_outlined),
      Icon(Icons.remove_done_outlined),
      Icon(Icons.more_time_outlined)
    ];
    overflowMethods = [() => _show(0), () => _show(1), () => _show(2)];
  }

  /// The published trip, or null with a message if it couldn't be fetched
  Future<MyTripItem?> _fetch(EventInvitation invitation,
      {bool download = false}) async {
    final MyTripItem trip =
        await getMyTrip(invitation.driveId, download: download);
    if (!mounted) return null;
    if (trip.routes.isNotEmpty) return trip;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text("The trip couldn't be fetched - please try again")));
    return null;
  }

  /// The trip on the map, joined to the group drive - this page is over the
  /// map on a phone, in the SideDrawer on the web
  Future<void> startDrive(EventInvitation invitation) async {
    final MyTripItem? trip = await _fetch(invitation);
    if (trip == null || !mounted) return;
    // (this page goes from a phone's screen as the trip opens - the dialog
    // is on the app's own navigator)
    final BuildContext app = Navigator.of(context, rootNavigator: true).context;
    if (!kIsWeb) Navigator.of(context).popUntil((route) => route.isFirst);
    await openTripOnMap(trip);
    // their car is asked for before they join, so the others can pick it out
    // on the road
    await GroupDriveService().start(
        groupDriveId: invitation.groupDriveId,
        askCar: (me) async =>
            app.mounted && await vehicleDetailsDialog(app, me));
  }

  /// A copy of the trip on the map, to save as the user's own - as Published's
  /// Download does (this saved nothing)
  Future<void> saveDrive(EventInvitation invitation) async {
    final MyTripItem? trip = await _fetch(invitation, download: true);
    if (trip == null || !mounted) return;
    if (!kIsWeb) Navigator.of(context).popUntil((route) => route.isFirst);
    trip.uri = getUuid();
    trip.published = false;
    await openTripOnMap(trip);
    CurrentTripItem().markUnsaved();
    WidgetsBinding.instance.addPostFrameCallback((_) => MapService()
        .messageBoxController
        ?.message(message: Warning.tripDownloaded));
  }

  Future<void> _update({bool update = false}) async {
    if (update && _answers.isNotEmpty) {
      List<String> to(int state) => [
            for (var answer in _answers.entries)
              if (answer.value == state) answer.key
          ];
      final bool sent = await respondToInvitations(
          responses: {'accepted': to(2), 'refused': to(1)});
      if (!sent && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text("Your answer couldn't be sent - please try again")));
        return;
      }
    }
    if (mounted) setState(() => _answers.clear());
  }
}
