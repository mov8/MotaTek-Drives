import '/helpers/log.dart' as developer;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import '/classes/classes.dart' hide Route;
import '/services/services.dart';
import '/helpers/helpers.dart';
import '/screens/screens.dart';
import 'point_of_interest_tile.dart';
import '/constants.dart';
import '/models/models.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:go_router/go_router.dart';
import '/theme.dart';

/// full: the expansion tile (phone). On the web My Trips is split like Home
/// and Shop - the summary in the SideDrawer, the details to its right.
enum MyTripTileView { full, summary, details }

class MyTripTile extends StatefulWidget {
  final MyTripTileView view;
  final VoidCallback? onSelect; // summary: show this trip's details
  final bool selected; // summary: this trip's details are showing
  final MyTripItem myTripItem;
  final Function(int) onDeleteTrip;
  final void Function(int, bool)? onExpandChange;
  final int index;
  final bool showMethods;
  final ImageRepository? imageRepository;
  final MapLibreMapController? mapController;
  const MyTripTile({
    super.key,
    required this.index,
    required this.myTripItem,
    required this.onDeleteTrip,
    this.onExpandChange,
    this.showMethods = false,
    this.mapController,
    this.imageRepository,
    this.view = MyTripTileView.full,
    this.onSelect,
    this.selected = false,
  });

  @override
  State<MyTripTile> createState() => _MyTripTileState();
}

class _MyTripTileState extends State<MyTripTile> {
  Uint8List imageBytes = Uint8List(0);
  bool _publishing = false; // the Publish button waits while it's sent
  @override
  void initState() {
    super.initState();
    if (MapService().controller == null) {}
  }

  @override
  Widget build(BuildContext context) {
    switch (widget.view) {
      case MyTripTileView.summary:
        return _summaryCard(context);
      case MyTripTileView.details:
        return Card(color: Colors.white, child: _details(context));
      case MyTripTileView.full:
        return RrExpansionTile(
          context: context,
          child: ExpansionTile(
            backgroundColor: Colors.white,
            collapsedBackgroundColor: Colors.white,
            shape: null,
            title: _summary(context),
            onExpansionChanged: (expanded) =>
                expandChange(widget.index, expanded),
            children: [_details(context)],
          ),
        );
    }
  }

  /// The heading - title, distance, highlights, how far away, when saved
  Widget _summary(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              flex: 8,
              child: Text(
                widget.myTripItem.title,
                style: TextStyle(
                    fontSize: 20,
                    color: Colors.black,
                    fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(5, 0, 5, 15),
          child: Row(
            children: [
              Expanded(
                flex: 1,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.route),
                    Text(
                      'Distance',
                      style: labelStyle(
                          context: context, color: Colors.black, size: 3),
                    ),
                    Text(
                      '${widget.myTripItem.distance.toStringAsFixed(1)} miles',
                      style: labelStyle(
                          context: context, color: Colors.black, size: 3),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 1,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.landscape),
                    Text(
                      '${widget.myTripItem.pointsOfInterestCount}',
                      style: labelStyle(
                          context: context, color: Colors.black, size: 3),
                    ),
                    Text(
                      'highlights',
                      style: labelStyle(
                          context: context, color: Colors.black, size: 3),
                    )
                  ],
                ),
              ),
              Expanded(
                flex: 1,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.social_distance),
                    Text(
                      (widget.myTripItem.distanceAway * metersToMiles)
                          .toStringAsFixed(1),
                      style: labelStyle(
                          context: context, color: Colors.black, size: 3),
                    ),
                    Text(
                      'miles away',
                      style: labelStyle(
                          context: context, color: Colors.black, size: 3),
                    )
                  ],
                ),
              ),
            ],
          ),
        ),
        Row(children: [
          Expanded(
            flex: 8,
            child: Text('Saved on ${widget.myTripItem.added}',
                style: textStyle(
                    context: context,
                    color: DrivesColours.current.neutral,
                    size: 3)),
          ),
        ]),
      ],
    );
  }

  /// Web: the summary in the SideDrawer, with an arrow - like the Home and
  /// Shop cards - that shows the trip's details to its right
  Widget _summaryCard(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 5, 5, 5),
        child: Row(children: [
          Expanded(child: _summary(context)),
          IconButton(
            onPressed: widget.onSelect,
            icon: Icon(
              Icons.arrow_circle_right_outlined,
              size: 40,
              color: widget.selected ? Colors.blue : Colors.black,
            ),
          ),
        ]),
      ),
    );
  }

  /// The trip's details - photos, description, points of interest and the
  /// load / publish / delete buttons
  Widget _details(BuildContext context) {
    double webPadding = kIsWeb ? 25 : 0;
    return SizedBox(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(5, 10, 5, 10),
        child: Align(
          alignment: Alignment.topLeft,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              const SizedBox(
                height: 10,
              ),
              SizedBox(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(5, 0, 5, 10),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: Text(
                      widget.myTripItem.subTitle,
                      style: titleStyle(context: context, color: Colors.black),
                      textAlign: TextAlign.left,
                    ),
                  ),
                ),
              ),
              const SizedBox(
                height: 10,
              ),
              if ((widget.myTripItem.photos ?? []).isNotEmpty)
                Row(
                  children: <Widget>[
                    Expanded(
                      flex: 8,
                      child: SizedBox(
                        height: kIsWeb ? 450 : 250,
                        child: PhotoCarousel(
                          height: kIsWeb ? 400 : 250,
                          width: kIsWeb ? 500 : 250,
                          photos: widget.myTripItem.photos!,
                          imageRepository: widget.imageRepository!,
                          showCaptions: true,
                        ),
                      ),
                    ),
                  ],
                ),
              const SizedBox(
                height: 10,
              ),
              SizedBox(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(5, 0, 5, 10),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: Text(
                      widget.myTripItem.body,
                      // a little larger than body text - easier to read
                      style: textStyle(
                          context: context, color: Colors.black, size: 1),
                      textAlign: TextAlign.left,
                    ),
                  ),
                ),
              ),
              if (widget.myTripItem.pointsOfInterest.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(5, 0, 5, 5),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: Text(
                      'Points of interest:',
                      textAlign: TextAlign.left,
                      style: titleStyle(
                          context: context, color: Colors.black, size: 2),
                    ),
                  ),
                ),
              for (int i = 0;
                  i < widget.myTripItem.pointsOfInterest.length;
                  i++) ...[
                if (![12, 14, 17, 18]
                    .contains(widget.myTripItem.pointsOfInterest[i].type))
                  Padding(
                    padding: EdgeInsetsGeometry.fromLTRB(5, 5, 5, 5),
                    // Unique per point of interest - siblings can't
                    // share a key (all were 'poit', which failed once a
                    // trip showed two, e.g. a great road description)
                    key: Key('poi_$i'),
                    child: PointOfInterestTile(
                      key: Key('poit_$i'), // UniqueKey(),
                      index: i + 1,
                      pointOfInterest: widget.myTripItem.pointsOfInterest[i],
                      imageRepository:
                          widget.imageRepository ?? ImageRepository(),
                      driveId: widget.myTripItem.uri, //    driveUri,
                      canEdit: false,
                      mapController: widget.mapController,
                      backgroundColor:
                          const Color.fromRGBO(10, 169, 243, 0.158),
                    ),
                  ),
              ],
              SizedBox(height: 20),
              if (imageBytes.isNotEmpty) ...[
                Text('ImageBytes is not empty.. ${imageBytes.length}'),
                SizedBox(height: 450, child: Image.memory(imageBytes)),
                Text('image end'),
              ],
              if (widget.myTripItem.showMethods || widget.showMethods) ...[
                SizedBox(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(5, 0, 5, 20),
                    child: Row(children: [
                      Expanded(
                        flex: 1,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(webPadding, 0, 5, 10),
                          child: HelpTip(
                              helpKey: 'trip.load',
                              child: TextButton(
                                onPressed: () async => loadTrip(widget.index),
                                child: Column(
                                  children: [
                                    Icon(
                                      Icons.file_open_outlined,
                                      size: 30,
                                    ),
                                    Text(
                                      'Load Trip',
                                      style: textStyle(
                                        context: context,
                                        color: Colors.black,
                                        size: 3,
                                      ),
                                    ),
                                  ],
                                ),
                              )),
                        ),
                      ),
                      Expanded(
                        flex: 1,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(webPadding, 0, 5, 10),
                          child: Setup().jwt.isNotEmpty
                              ? HelpTip(
                                  helpKey: 'trip.publish',
                                  child: TextButton(
                                    onPressed: _publishing
                                        ? null
                                        : () async => publishTrip(),
                                    child: Column(
                                      children: [
                                        _publishing
                                            ? const SizedBox(
                                                width: 30,
                                                height: 30,
                                                child: Padding(
                                                  padding: EdgeInsets.all(4),
                                                  child:
                                                      CircularProgressIndicator(
                                                          strokeWidth: 3),
                                                ),
                                              )
                                            : Icon(
                                                Icons.cloud_upload_outlined,
                                                size: 30,
                                              ),
                                        Text(
                                          'Publish Trip',
                                          style: labelStyle(
                                            context: context,
                                            color: Colors.black,
                                            size: 3,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ))
                              : !syncOffered
                                  ? const SizedBox.shrink()
                                  : HelpTip(
                                      helpKey: 'trip.synchronise',
                                      child: TextButton(
                                        onPressed: () async =>
                                            synchroniseTrip(),
                                        child: Column(
                                          children: [
                                            Icon(
                                              Icons.import_export_outlined,
                                              size: 30,
                                            ),
                                            Text(
                                              'Synchronise Trip',
                                              style: labelStyle(
                                                context: context,
                                                color: Colors.black,
                                                size: 3,
                                              ),
                                            ),
                                          ],
                                        ),
                                      )),
                        ),
                      ),
                      Expanded(
                        flex: 1,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(webPadding, 0, 5, 10),
                          child: HelpTip(
                              helpKey: 'trip.delete',
                              child: TextButton(
                                onPressed: () => deleteTrip(widget.index),
                                child: Column(
                                  children: [
                                    Icon(Icons.delete_forever, size: 30),
                                    Text(
                                      'Delete Trip',
                                      style: labelStyle(
                                          context: context,
                                          color: Colors.black,
                                          size: 3),
                                    )
                                  ],
                                ),
                              )),
                        ),
                      ),
                    ]),
                  ),
                ),
              ]
            ],
          ),
        ),
      ),
    );
  }

  /// expandChange() updates the map in the web version if the tile is expanded
  Future<void> expandChange(int index, bool expanded) async {
    if (expanded) {
      try {
        if (MapService().controller != null &&
            widget.myTripItem.routes.isNotEmpty) {
          try {
            List<Map<String, dynamic>> jsonRoutes =
                routesToGeoJson(routes: widget.myTripItem.routes);
            await MapService().controller?.setGeoJsonSource("route-data", {
              "type": "FeatureCollection",
              "features": jsonRoutes,
            });
            List<Map<String, dynamic>> jsonEnds =
                routeEndsToGeoJson(routes: widget.myTripItem.routes);
            List coordinates = widget.myTripItem.routes.first.lines.first;
            LatLng start = LatLng(coordinates[1], coordinates[0]);
            await MapService().controller!.setGeoJsonSource("waypoint-data", {
              "type": "FeatureCollection",
              "features": jsonEnds,
            });
            if (kIsWeb) {
              MapService().controller!.animateCamera(
                  CameraUpdate.newLatLng(start),
                  duration: Duration(seconds: 1));
            }
          } catch (e) {
            developer.log('Error showing routes: ${e.toString()}',
                name: 'error');
          }
        }
      } catch (e) {
        developer.log(
            'Error in my_trip_tile.dart expandChange(): ${e.toString()}',
            name: 'error');
      }
    }
  }

  changeRating(value) {}

  /// Warns the user before an unsaved trip in CurrentTripItem() is replaced
  /// by the saved one.
  Future<void> loadTrip(int index) async {
    if (CurrentTripItem().hasUnsavedChanges) {
      String current = CurrentTripItem().title.isEmpty
          ? 'The trip you are working on'
          : '"${CurrentTripItem().title}"';
      Utility().showOkCancelDialog(
          context: context,
          alertTitle: 'Discard unsaved trip?',
          alertMessage:
              "$current hasn't been saved. Loading \"${widget.myTripItem.title}\" will clear it.",
          okValue: index,
          callback: (value) {
            if (value > -1) _loadTrip();
          });
    } else {
      await _loadTrip();
    }
  }

  Future<void> _loadTrip() => openTripOnMap(widget.myTripItem);

  Future<void> deleteTrip(int index) async {
    Utility().showOkCancelDialog(
        context: context,
        alertTitle: 'Permanently delete trip?',
        alertMessage: ' ', // _myTripItems[index].heading,
        okValue: index, // _myTripItems[index].getDriveId(),
        callback: onConfirmDeleteTrip);
  }

  /// Trips are stored in Hive - the old SQLite deleteDriveLocal() left them
  /// there, so they came back the next time My Trips loaded
  void onConfirmDeleteTrip(int value) async {
    if (value > -1) {
      // Don't leave the deleted trip on the map, where saving would bring
      // it back without its media
      if (CurrentTripItem().uri.isNotEmpty &&
          CurrentTripItem().uri == widget.myTripItem.uri) {
        await CurrentTripItem().requestClear();
      }
      await TripRepository().deleteTrip(widget.myTripItem);
      if (mounted) {
        setState(() => widget.onDeleteTrip(value));
      }
    }
  }

  Future<void> testSImage() async {
    /* 
   String? base64Image = await js.context.callMethod('getMapSnapshot');
   this little stub executes a js function in Index.html. Keep for further use
  */
  }

  /// May have a problem having a single method for publishing a drive on
  /// both the Web and Android version. The issue is likely to be how to
  /// handle images - Android is simple but the Web may be problematic.

  /// Publishes the trip, and says whether it worked - the API's answers are
  /// in its publish_trip() (api/v1/drive.py)
  Future<void> publishTrip() async {
    setState(() => _publishing = true);
    dynamic status;
    try {
      status = await publish(widget.myTripItem);
    } catch (e) {
      developer.log('Error in my_trip_tile.dart publishTrip()', name: 'error');
    }
    // Published shows it the next time it's opened
    if (status == 200) MapService().tripPublished(widget.myTripItem);
    if (!mounted) return;
    setState(() => _publishing = false);
    String name = widget.myTripItem.title.isEmpty
        ? 'Your trip'
        : '"${widget.myTripItem.title}"';
    var (String title, String message) = switch (status) {
      200 => (
          'Published',
          '$name is published - everyone can find it on the Published page.'
        ),
      403 => (
          'Not published',
          "This trip was published by someone else, so it can't be "
              'published as yours.'
        ),
      408 => (
          'Not published',
          'Your login has run out. Log in again, then publish the trip.'
        ),
      400 => ('Not published', 'The trip has no route to publish.'),
      _ => (
          'Not published',
          "Drives couldn't reach its server. Check your connection and try "
              'again.'
        ),
    };
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message, style: const TextStyle(fontSize: 16)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  /// For users who haven't registered - they can't publish, but can pass
  /// the trip between the web and their phone (the phone acts as a server).
  /// On the web it opens in the SideDrawer like the other forms.
  Future<void> synchroniseTrip() async {
    if (kIsWeb) {
      MapService().sideDrawerController?.setContent(
        content: BottomDrawerItems.transfer,
        drawerItems: [
          ImportExport(
            tripItem: widget.myTripItem,
            onClose: () => MapService().sideDrawerController?.restore(),
          ),
        ],
      );
    } else {
      context.push('/transfer', extra: widget.myTripItem);
    }
  }
}
