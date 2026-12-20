import 'package:drives/helpers/edit_helpers.dart';
import 'package:flutter/foundation.dart';
import '/constants.dart';
import '/tiles/tiles.dart';
import 'package:flutter/material.dart';
import '/classes/classes.dart';
import '/models/models.dart';
import '/services/services.dart';
import '/helpers/helpers.dart';
import '/screens/vehicle_details.dart';
import '/theme.dart';
import '/helpers/email_helpers.dart';
import '/models/email_item.dart';
import '/services/email_service.dart';

class GroupDriveForm extends StatefulWidget {
  const GroupDriveForm({super.key, setup});
  @override
  State<GroupDriveForm> createState() => _GroupDriveFormState();
}

class _GroupDriveFormState extends State<GroupDriveForm>
    with TickerProviderStateMixin {
  late Future<bool> _dataLoaded;
  late List<GroupDriveByGroup> _groups;
  late List<GroupEvent> _trips;
  late TabController _tController;
  bool _showingDialog = false;
  bool _showingAll = false; // past drives too

  bool _changed = false;
  List<Map<String, dynamic>> _changes = [];
  int toInvite = 0;

  List<GroupMember> allMembers = [];
  List<MyTripItem> _myTripItems = [];

  List<String> _overflowPrompts = [];
  List<VoidCallback> _overflowMethods = [];
  List<Icon> _overflowIcons = [];

  @override
  void initState() {
    super.initState();
    _tController = TabController(length: 2, vsync: this);
    _overflowPrompts = ['Show all drives', 'Only future drives'];
    _overflowMethods = [() => _setAdding(true), () => _setAdding(false)];
    _overflowIcons = [
      Icon(Icons.checklist_outlined),
      Icon(Icons.more_time_outlined)
    ];
    _dataLoaded = loadData();
  }

  @override
  void dispose() {
    _tController.dispose();
    super.dispose();
  }

  Future<bool> loadData() async {
    DateTime today = DateTime.now();
    _myTripItems = await loadSavedTrips();
    _trips = await getMembersByDrive(
        startDate: DateTime(today.year, today.month, today.day));
    _groups = await getMembersByGroup();
    return true;
  }

  /// All the drives ever organised, or those from today on
  Future<void> _setAdding(bool all) async {
    _showingAll = all;
    DateTime today = DateTime.now();
    _trips = await getMembersByDrive(
        startDate: all
            ? DateTime(2000, 01, 01)
            : DateTime(today.year, today.month, today.day));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return ScreensAppBarBottom(
        heading: "Events I've organised",
        prompt: "Events I've organised",
        overflowPrompts: _overflowPrompts,
        overflowIcons: _overflowIcons,
        overflowMethods: _overflowMethods,
        showOverflow: true,
        update: _changed == true,
        textColor: DrivesColours.current.ink,
        showAction: _changed == true,
        updateMethod: (update) => checkInvitations(update),
        content: FutureBuilder<bool>(
          future: _dataLoaded,
          builder: (BuildContext context, snapshot) {
            if (snapshot.hasError) {
              debugPrint('Snapshot has error: ${snapshot.error}');
            } else if (snapshot.hasData) {
              return portraitView(); //portraitViews(_action);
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
            throw ('Error - FutureBuilder group.dart');
          },
        ),
      );
    } else {
      return Scaffold(
        backgroundColor: Colors.blue,
        resizeToAvoidBottomInset: false, // stop keyboard overflows
        appBar: ScreensAppBar(
          heading: "Events I've organised",
          prompt: 'Your group events, and organising a new one.',
          overflowPrompts: _overflowPrompts,
          overflowIcons: _overflowIcons,
          overflowMethods: _overflowMethods,
          showOverflow: true,
          update: _changed == true,
          showAction: _changed == true,
          updateMethod: (update) => checkInvitations(update),
        ),
        body: FutureBuilder<bool>(
          future: _dataLoaded,
          builder: (BuildContext context, snapshot) {
            if (snapshot.hasError) {
              debugPrint('Snapshot has error: ${snapshot.error}');
            } else if (snapshot.hasData) {
              return portraitView(); //portraitViews(_action);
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
            throw ('Error - FutureBuilder group.dart');
          },
        ),
      );
    }
  }

  Widget portraitView() {
    Color textColor = kIsWeb ? Colors.black : Colors.white;
    return Column(
      children: [
        if (!_showingDialog)
          TabBar(
            controller: _tController,
            labelStyle:
                const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            unselectedLabelStyle: const TextStyle(fontSize: 16),
            indicatorWeight: 4,
            indicatorSize: TabBarIndicatorSize.tab,
            // white on the phone's blue page (blue grey couldn't be read on
            // it, nor could a blue indicator be seen)
            labelColor: textColor,
            unselectedLabelColor: textColor.withValues(alpha: 0.85),
            indicatorColor: kIsWeb ? DrivesColours.current.brand : textColor,
            tabs: const [
              Tab(
                  icon: Icon(Icons.event_available_outlined, size: 35),
                  text: 'Organised Events'),
              Tab(
                  icon: Icon(Icons.edit_calendar_outlined, size: 35),
                  text: 'Organise New Event'),
            ],
          ),
        // The tabs fill what's left - a height worked out from the screen
        // ran off the bottom of the web's SideDrawer
        Expanded(
          child: TabBarView(
            controller: _tController,
            children: [
              organised(),
              GroupDriveAddTile(
                index: 1,
                myTripItems: _myTripItems,
                groupDrivers: _groups,
                onSelectTrip: (value) {
                  debugPrint('Value: ${value.toString()}');
                  _changes = value;
                  setState(() => _changed = value.isNotEmpty);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget organised() {
    // The events are on white cards on both platforms
    const Color textColor = Colors.black;
    return _trips.isNotEmpty
        ? ListView.builder(
            itemCount: _trips.length,
            itemBuilder: (context, index) => RrExpansionTile(
              context: context,
              child: ExpansionTile(
                backgroundColor: Colors.white,
                // its own tile when the list is filtered
                key: ValueKey(_trips[index].eventId),
                title: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _trips[index].eventName,
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: textColor),
                    ),
                    Text(
                      'On ${dateFormatDoc.format(DateTime.parse(_trips[index].eventDate))}',
                      style: TextStyle(fontSize: 14),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 4),
                      child: FilledButton.icon(
                        icon: const Icon(Icons.directions_car),
                        label: const Text('Join drive'),
                        onPressed: () => startDrive(index),
                      ),
                    ),
                  ],
                ),
                children: [
                  ListView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    // This tells the ListView to calculate its full height based on its children.
                    // WARNING: This is bad for performance on very long lists!
                    shrinkWrap: true,
                    itemCount: _trips[index].invitees.length,
                    itemBuilder: (context, mIndex) => Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 0.0, vertical: 5.0),
                      child: Padding(
                        padding: EdgeInsetsGeometry.fromLTRB(5, 0, 5, 0),
                        child: ListTile(
                          leading: Icon(inviteIcons[int.parse(
                              _trips[index].invitees[mIndex]['state'])]),
                          title: Text(
                              '${_trips[index].invitees[mIndex]['forename']} ${_trips[index].invitees[mIndex]['surname']}',
                              style: TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.bold)),
                          subtitle: Text(
                              '${_trips[index].invitees[mIndex]['email']}    ${_trips[index].invitees[mIndex]['phone']}'),
                          tileColor: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
        : NoGroupEvents(
            hasTrips: _myTripItems.isNotEmpty,
            hasGroups: _groups.isNotEmpty,
            textColor: textColor);
  }

  /// The trip on the map, joined to the group drive - this page is over the
  /// map on a phone, in the SideDrawer on the web
  startDrive(int index) async {
    final GroupEvent event = _trips[index];
    MyTripItem gotTrip = await getMyTrip(event.driveId);
    if (!mounted) return;
    if (gotTrip.routes.isEmpty) {
      return _say("The trip couldn't be fetched - please try again");
    }
    // (this page goes from a phone's screen as the trip opens - the dialog
    // is on the app's own navigator)
    final BuildContext app = Navigator.of(context, rootNavigator: true).context;
    if (!kIsWeb) Navigator.of(context).popUntil((route) => route.isFirst);
    await openTripOnMap(gotTrip);
    // (these are the events this user organised, so they lead the drive -
    // and the others look for their car too)
    await GroupDriveService().start(
        groupDriveId: event.eventId,
        leading: true,
        askCar: (me) async =>
            app.mounted && await vehicleDetailsDialog(app, me));
  }

  Widget newTrip() {
    return Text('NewTrip');
  }

  Future<bool> loadMyTrips() async {
    _myTripItems = await loadSavedTrips();
    return true;
  }

  checkInvitations(bool update) async {
    bool organised = false;
    for (Map<String, dynamic> change in List.of(_changes)) {
      // The trip by its uri - saved trips all have the id -1, so by id every
      // event was for the last trip in the list
      final MyTripItem tripItem = _myTripItems.firstWhere(
          (trip) => trip.uri == change['myTripUri'],
          orElse: () => MyTripItem());
      try {
        if (tripItem.title.isNotEmpty) {
          _showingDialog = true;
          bool sent = await updateDialog(
              context: context, eventDetails: change, tripItem: tripItem);
          if (sent) {
            _changes.remove(change);
            organised = true;
          }
        }
      } catch (e) {
        debugPrint('Error: ${e.toString()}');
      }
    }
    // the new event, in Organised Events without leaving the page
    if (organised) await _setAdding(_showingAll);
    if (mounted) setState(() => _changed = _changes.isNotEmpty);
  }

  Future<bool> updateDialog(
      {required BuildContext context,
      required Map<String, dynamic> eventDetails,
      required MyTripItem tripItem,
      dynamic tripDate,
      String instructions = ''}) async {
    DateTime tripDate = DateTime.now();
    String instructions = '';
    // the organiser's own invitations, if they write the emails
    String emailId = '';
    final List<EmailItem> written = ClubService().canEditPages
        ? await getEmails(EmailKind.drive) ?? []
        : [];
    if (!context.mounted) return false;
    bool? update = await showDialog<bool>(
          context: context,
          builder: (context) => StatefulBuilder(
            builder: (context, setState) => AlertDialog(
              title: Text(tripItem.title,
                  style: headlineStyle(
                      context: context, color: Colors.black, size: 2)),
              content: SizedBox(
                width: 420,
                // scrolls: the keyboard leaves little room
                child: SingleChildScrollView(
                    child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(10, 20, 0, 5),
                      child: InkWell(
                        onTap: () async {
                          tripDate = await showDatePicker(
                                context: context,
                                firstDate: DateTime.now(),
                                lastDate: DateTime(DateTime.now().year + 2,
                                    DateTime.now().month, DateTime.now().day),
                              ) ??
                              DateTime.now();
                          setState(() => {});
                        },
                        child: Row(
                          children: [
                            Expanded(
                              flex: 4,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Group drive date:',
                                      style: headlineStyle(
                                          context: context,
                                          color: Colors.black,
                                          size: 2)),
                                  Text(dateFormatDoc.format(tripDate),
                                      style: headlineStyle(
                                          context: context,
                                          color: Colors.black,
                                          size: 2)),
                                ],
                              ),
                            ),
                            Expanded(
                              flex: 1,
                              child:
                                  Icon(Icons.calendar_month_outlined, size: 50),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 20, 0, 5),
                      child: TextFormField(
                        minLines: 3,
                        maxLines:
                            null, // these 2 lines allow multiline wrapping
                        keyboardType: TextInputType.multiline,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: formDecoration('Instructions for the drive')
                            .copyWith(
                          hintText: 'Enter where and when to meet',
                          hintStyle: const TextStyle(
                              fontSize: 18, color: Colors.black54),
                          // the label stays above the box, the hint in it
                          floatingLabelBehavior: FloatingLabelBehavior.always,
                        ),
                        style: formTextStyle,
                        initialValue: instructions,
                        onChanged: (text) => instructions = text,
                      ),
                    ),
                    if (written.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 10, 0, 5),
                        child: DropdownButtonFormField<String>(
                          initialValue: emailId,
                          isExpanded: true,
                          decoration: formDecoration('Invitation email'),
                          items: [
                            const DropdownMenuItem(
                                value: '', child: Text("Drives' standard one")),
                            for (EmailItem email in written)
                              DropdownMenuItem(
                                value: email.id,
                                child: Text(
                                    previewSubject(
                                        email.subject, EmailKind.drive),
                                    overflow: TextOverflow.ellipsis),
                              ),
                          ],
                          onChanged: (id) => emailId = id ?? '',
                        ),
                      ),
                  ],
                )),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    _showingDialog = false;
                    Navigator.of(context).pop(true);
                  },
                  child: const Text(
                    'Send',
                    style: TextStyle(
                      fontSize: 22,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    _showingDialog = false;
                    Navigator.of(context).pop(false);
                  },
                  child: const Text(
                    'Quit',
                    style: TextStyle(
                      fontSize: 22,
                    ),
                  ),
                )
              ],
            ),
          ),
        ) ??
        false;
    if (!update) return false;
    return await sendInvitations(
        emailId: emailId,
        eventDetails: eventDetails,
        driveDate: tripDate,
        myTripItem: tripItem,
        instructions: instructions);
  }

  void _say(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  /// The trip published (the group drive is for the published one), then the
  /// invitations sent. Whether they were.
  Future<bool> sendInvitations(
      {required Map<String, dynamic> eventDetails,
      required DateTime driveDate,
      required MyTripItem myTripItem,
      instructions = '',
      String emailId = ''}) async {
    try {
      List<Map<String, dynamic>> invited = [
        for (var invitee in eventDetails['invitees'])
          if (invitee['invite'] ?? false) {'email': invitee['email']}
      ];
      if (invited.isEmpty) return false;
      if (!myTripItem.published) {
        final status = await publish(myTripItem);
        if (status != 200) {
          _say("The trip couldn't be published for the group drive - "
              'please try again');
          return false;
        }
      }
      final String reply = await postGroupDrive(invitations: {
        'drive_id': myTripItem.uri,
        'drive_date': dateFormatSQL.format(driveDate),
        'title': myTripItem.title,
        'message': instructions,
        'invited': invited,
        if (emailId.isNotEmpty) 'email_id': emailId,
      });
      if (reply.isEmpty) {
        _say("The invitations couldn't be sent - please try again");
        return false;
      }
      _say('Invitations sent for ${myTripItem.title}');
      return true;
    } catch (e) {
      debugPrint('Error: ${e.toString()}');
      return false;
    }
  }
}

/// Events I've organised, before there are any: the steps to get there, each
/// ticked once it's done
class NoGroupEvents extends StatelessWidget {
  final bool hasTrips;
  final bool hasGroups;
  final Color textColor;
  const NoGroupEvents(
      {super.key,
      required this.hasTrips,
      required this.hasGroups,
      required this.textColor});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 100, 20, 0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "No future group events.",
              style: headlineStyle(context: context, size: 1, color: textColor),
            ),
            SizedBox(height: 10),
            // Flexible: a step wraps beside its tick rather than pushing it
            // off a narrow phone
            Row(children: [
              Flexible(
                child: Text(
                  "1. Create and save a trip.",
                  style: headlineStyle(
                      context: context, size: 2, color: textColor),
                ),
              ),
              if (hasTrips) Icon(Icons.check, color: textColor, size: 30),
            ]),
            SizedBox(height: 5),
            Row(children: [
              Flexible(
                child: Text("2. Create a group of participants.",
                    style: headlineStyle(
                        context: context, size: 2, color: textColor)),
              ),
              if (hasGroups) Icon(Icons.check, color: textColor, size: 30),
            ]),
            SizedBox(height: 5),
            Text(
              "3. Invite group members.",
              style: headlineStyle(context: context, size: 2, color: textColor),
            ),
          ],
        ),
      ),
    );
  }
}
