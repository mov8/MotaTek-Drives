import 'package:universal_io/universal_io.dart';
import 'dart:collection';
import 'dart:math' show Point;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import '/constants.dart';
import 'package:image_picker/image_picker.dart';
import '/helpers/helpers.dart';
import '/classes/classes.dart';
import '/models/other_models.dart';
import '/services/services.dart';
import 'package:audioplayers/audioplayers.dart';
import '/helpers/log.dart' as developer;
import 'package:maplibre_gl/maplibre_gl.dart';
import '/screens/dialogs.dart' show cantRateDialog;
import '/theme.dart';
import '/classes/chip_shortcuts.dart';

/// An example of a widget with a controller.
/// The controller allows to the widget to be controlled externally
/// In this case I wanted the widget to edit the data independantly
/// of the external data and update the external data when the save method is called
/// accessing the save method is achieved through the controller

typedef IconEntry = DropdownMenuEntry<IconLabel>;

enum IconLabel {
  smile('Smile', Icons.sentiment_satisfied_outlined),
  cloud('Cloud', Icons.cloud_outlined),
  brush('Brush', Icons.brush_outlined),
  heart('Heart', Icons.favorite);

  const IconLabel(this.label, this.icon);
  final String label;
  final IconData icon;

  static final List<IconEntry> entries = UnmodifiableListView<IconEntry>(
    values.map<IconEntry>(
      (IconLabel icon) => IconEntry(
        value: icon,
        label: icon.label,
        leadingIcon: Icon(icon.icon),
      ),
    ),
  );
}

class PointOfInterestController {
  _PointOfInterestTileState? _pointOfInterestTileState;
  void _addState(_PointOfInterestTileState pointOfInterestTileState) {
    _pointOfInterestTileState = pointOfInterestTileState;
  }

  bool get isAttached => _pointOfInterestTileState != null;

  void expand({bool state = true, bool canEdit = false}) {
    assert(isAttached, 'Controller must be attached to widget');

    _pointOfInterestTileState?.expand(state, canEdit);
  }

  void collapse() {
    _pointOfInterestTileState?.collapse();
  }

  void expandChange({required bool expanded}) {
    assert(isAttached, 'Controller must be attached to widget');
  }

  void dismissKeyboard() {
    _pointOfInterestTileState?.dismissKeyboard();
  }
}

class PointOfInterestTile extends StatefulWidget {
  final int index;
  int? listIndex;
  final PointOfInterest pointOfInterest;
  final ImageRepository imageRepository;
  PointOfInterestController? controller;
  final MapLibreMapController? mapController;
  Function? onExpandChange;
  final Function? onIconTap;
  final Function(int, int)? onDelete;
  final Function? onRated;
  final Function? onSave;
  String? driveId;
  final Function(bool)? onUpdate;
  bool expanded;
  final bool canEdit;
  final Color backgroundColor;

  PointOfInterestTile({
    super.key,
    required this.index,
    this.listIndex,
    String? driveId,
    required this.pointOfInterest,
    required this.imageRepository,
    this.controller,
    this.onIconTap,
    Function? onExpandChange,
    this.onDelete,
    this.onRated,
    this.onSave,
    this.onUpdate,
    this.expanded = false,
    this.canEdit = true,
    this.backgroundColor = Colors.white,
    this.mapController,
  })  : onExpandChange = onExpandChange,
        driveId = driveId ??= CurrentTripItem().driveUri;

  factory PointOfInterestTile.clone(
      {Key? key, required PointOfInterestTile origin, bool expanded = false}) {
    return PointOfInterestTile(
      key: key ?? UniqueKey(),
      index: origin.index,
      driveId: origin.driveId,
      pointOfInterest: origin.pointOfInterest,
      imageRepository: origin.imageRepository,
      controller: origin.controller,
      onIconTap: origin.onIconTap,
      onExpandChange: origin.onExpandChange,
      onDelete: origin.onDelete,
      onRated: origin.onRated,
      onSave: origin.onSave,
      onUpdate: origin.onUpdate,
      expanded: expanded,
      canEdit: origin.canEdit,
    );
  }

  @override
  State<PointOfInterestTile> createState() => _PointOfInterestTileState();
}

class _PointOfInterestTileState extends State<PointOfInterestTile> {
  late int index;
  late String endpoint;
  bool canEdit = true;
  bool isExpanded = false;
  bool _memoPlaying = false;
  bool _isNew = true;
  // Opened incomplete - stays expanded until the drawer is closed and re-opened
  bool _editing = false;
  late FocusNode fn1;
  late FocusNode fn2;
  final player = AudioPlayer()..setReleaseMode(ReleaseMode.stop);
  late ExpansibleController _expandController;
  final TextEditingController _textEditingControllerName =
      TextEditingController();
  final TextEditingController _textEditingControllerDescription =
      TextEditingController();
  Map<String, dynamic> prompts = {
    "save": ["Publish", "Save"],
    "title": ['Describe new great road', 'Details of new point of interest'],
    "name_hint": [
      "What is this road called?",
      "What is the point of interest's name?"
    ],
    "name_label": ["Road name", "Point of interest name"],
    "description_hint": ["Describe the road", "Describe point of interest"],
    "description_label": ["Road description", "Point of interest description"],
  };

  int promptIndex = 1;

  IconData _typeIcon = Icons.ac_unit;
  String _typeName = '';
  bool _expanded = false;

  /// Whether the tile is open, for its type box's border alone - rebuilding
  /// the whole tile would re-open one still being filled in (see build())
  final ValueNotifier<bool> _open = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    widget.controller?._addState(this);
    fn1 = FocusNode();
    fn2 = FocusNode();
    canEdit = widget.canEdit;
    index = widget.index;
    _expanded = false;
    _isNew = widget.pointOfInterest.name.isEmpty;
    _editing = canEdit && widget.pointOfInterest.complete() != 3;
    // Only the point of interest just added is opened, ready to type its name
    if (_isNew && canEdit && widget.expanded) {
      // After the first frame so the TextFormField is attached to fn1
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) fn1.requestFocus();
      });
    }
    _textEditingControllerName.text = widget.pointOfInterest.name;
    _textEditingControllerDescription.text = widget.pointOfInterest.description;
    _expandController = ExpansibleController();
    // opened as it's built, which onExpansionChanged doesn't say
    _open.value = canEdit && widget.expanded;
    _typeIcon = getTypeIcon();
    _typeName = getTitle();
  }

  /// The BottomDrawer creates new tile widgets when its content is set, i.e.
  /// when it's re-opened, so only then let a completed tile collapse.
  @override
  void didUpdateWidget(covariant PointOfInterestTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    _editing = widget.canEdit && widget.pointOfInterest.complete() != 3;
  }

  @override
  void dispose() {
    fn1.unfocus();
    fn2.unfocus();
    fn1.dispose();
    fn2.dispose();
    _expandController.dispose();
    _open.dispose();
    _textEditingControllerName.dispose();
    _textEditingControllerDescription.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Open while it's being filled in - only the one opened for its details
    // (it used to open any incomplete point of interest)
    if (widget.expanded &&
        (_editing ||
            widget.pointOfInterest.name.isEmpty ||
            widget.pointOfInterest.description.isEmpty)) {
      _expandController.expand();
    } else if (_expanded == false) {
      // <-- only force a collapse if user taps tile
      _expandController.collapse();
    }

    if (widget.pointOfInterest.images.isNotEmpty &&
        widget.pointOfInterest.photos.isEmpty) {
      List<Photo> photos = photosFromJson(
          photoString: widget.pointOfInterest.images,
          endPoint: '$staticImagesFolder/${widget.driveId}/');
      widget.pointOfInterest.photos = photos;
    }
    // Don't requestFocus() here - build() runs when the keyboard closes and
    // would re-open it. A new point of interest gets focus in initState().
    return canEdit ? editableTile() : unEditableTile();
  }

  Widget editableTile() {
    promptIndex = widget.pointOfInterest.type == 13 ? 0 : 1;
    try {
      Widget poiData = RrExpansionTile(
        context: context,
        child: ExpansionTile(
          backgroundColor: Colors.white,
          collapsedBackgroundColor: Colors.white,
          initiallyExpanded: widget.expanded,
          controller: _expandController,
          title: ValueListenableBuilder<bool>(
            valueListenable: _open,
            builder: (context, open, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownMenu(
                  dropdownMenuEntries: getDropdownMenuItems(),
                  textStyle:
                      textStyle(context: context, color: Colors.black, size: 2),
                  initialSelection: widget.pointOfInterest.type
                      .toString(), //New point of interest',
                  selectOnly: true,
                  onSelected: (selected) {
                    int id = 15;
                    fn2.requestFocus();
                    try {
                      id = int.parse(selected ?? '15');
                    } catch (e) {
                      developer.log('error: ${e.toString()}', name: 'error');
                    }
                    setState(() => widget.pointOfInterest.type = id);
                  },
                  menuHeight: 200,
                  // Closed, just the type, as a title - the box round it looked
                  // odd on a closed tile
                  inputDecorationTheme: open
                      ? null
                      : const InputDecorationThemeData(
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none),
                  leadingIcon: Icon(
                    materialIcon(
                        poiTypes[widget.pointOfInterest.type]['iconMaterial']),
                    color: Color(poiTypes[17]['colourMaterial']),
                  ),
                ),
                // Its name too, closed - open, it's in the field below
                if (!open && widget.pointOfInterest.name.isNotEmpty)
                  Padding(
                    // in line with the type, past its icon
                    padding: const EdgeInsets.only(left: 48, bottom: 4),
                    child: Text(widget.pointOfInterest.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style:
                            titleStyle(context: context, color: Colors.black)),
                  ),
              ],
            ),
          ),
          onExpansionChanged: (value) {
            // (not the one opened as it's built - just added, under the
            // crosshair already)
            if (value && !widget.expanded) _showOnMap();
            _expanded =
                value; // <-- Important allows ExpansionController to work
            // after this frame - it's also called while the tile is built
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _open.value = value;
            });
          },
          children: [
            Padding(
              padding: EdgeInsetsGeometry.fromLTRB(20, 20, 20, 10),
              child: TextFormField(
                readOnly: false,
                focusNode: fn1,
                controller: _textEditingControllerName,
                textInputAction: TextInputAction.next,
                textAlign: TextAlign.start,
                keyboardType: TextInputType.streetAddress,
                textCapitalization: TextCapitalization.words,
                inputFormatters: [TitleCaseFormatter()],
                decoration: InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: prompts["name_hint"][promptIndex],
                  labelText: prompts["name_label"][promptIndex],
                ),
                autovalidateMode: AutovalidateMode.onUserInteraction,
                onChanged: (value) => widget.pointOfInterest.name = value,
                onFieldSubmitted: (text) {
                  checkComplete();
                  fn2.requestFocus();
                },
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
                    child: TextFormField(
                      readOnly: false,
                      controller: _textEditingControllerDescription,
                      focusNode: fn2,
                      maxLines: null,
                      textInputAction: TextInputAction.done,
                      textAlign: TextAlign.start,
                      keyboardType: TextInputType.streetAddress,
                      textCapitalization: TextCapitalization.sentences,
                      inputFormatters: [SentenceCaseFormatter()],
                      decoration: canEdit
                          ? InputDecoration(
                              border: OutlineInputBorder(),
                              alignLabelWithHint: true,
                              hintText: prompts["description_hint"]
                                  [promptIndex],
                              labelText: prompts["description_label"]
                                  [promptIndex],
                            )
                          : null,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      onChanged: (text) =>
                          widget.pointOfInterest.description = text,
                      onFieldSubmitted: (text) {
                        checkComplete();
                      },
                    ),
                  ),
                ),
              ],
            ),
            // on the web: I, M, D (or C, Cancel) and S or P, while it's open
            ChipShortcuts.forPanel(
              shortcuts: {
                'i': () async => loadImage(index),
                'm': () async => _toggleMemo(),
                _deleteKey: _deleteByKey,
                // Only registered users can publish a great road
                if (promptIndex == 1 || Setup().jwt.isNotEmpty)
                  _saveKey: () async => _saveChanges(),
              },
              child: Row(
                children: [
                  Expanded(
                    flex: 7,
                    child: imageChip(),
                  ),
                  Expanded(
                    flex: 7,
                    child: memoChip(),
                  ),
                  Expanded(
                    flex: 7,
                    child: deleteChip(),
                  ),
                  // Only registered users can publish a great road
                  if (promptIndex == 1 || Setup().jwt.isNotEmpty)
                    Expanded(
                      flex: 6,
                      child: saveChip(),
                    ),
                ],
              ),
            ),
            SizedBox(
              height: 30,
            ),
            if (widget.pointOfInterest.photos.isNotEmpty) ...[
              Row(
                children: <Widget>[
                  Expanded(
                    flex: 8,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 0, 0, 0),
                      child: ImageArranger(
                        urlChange: (url) => updateImages(url),
                        onCaptionDone: () => checkComplete(),
                        // Hive image deleted now, or when the trip is saved
                        onPhotoDeleted: (photo) =>
                            CurrentTripItem().discardPhoto(photo),
                        photos: widget.pointOfInterest.photos, //getPhotos(
                        showCaptions: true,
                        imageRepository: widget.imageRepository,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      );
      return poiData;
    } catch (e) {
      developer.log('error getting poiTile: ${e.toString()}', name: 'error');
    }
    return Text('SNAFU');
  }

  /// The map moved so this point of interest is under the crosshair
  void _showOnMap() {
    final Point point = widget.pointOfInterest.point;
    if (point.x == 0 && point.y == 0) return;
    MapService()
        .showUnderCrosshair(LatLng(point.y.toDouble(), point.x.toDouble()));
  }

  void updateImages(url) {
    setState(() => widget.pointOfInterest.images = url);
  }

  void checkComplete({String text = '', bool close = true}) {
    if (widget.pointOfInterest.complete() == 3) {
      setState(() => dismissKeyboard());

      // update the geoJson flag to show the details
      CurrentTripItem().mapUpdates =
          CurrentTripItem().mapUpdates.add(MapUpdates.pointsOfInterest);
      if (widget.onUpdate != null) {
        widget.onUpdate!(true);
      }
    }
  }

  void dismissKeyboard() {
    if (mounted) {
      try {
        fn1.unfocus();
        fn2.unfocus();
        FocusScope.of(context).unfocus();
      } catch (e) {
        developer.log(
            'Error point_of_interest_tile.dart dismissKeyboard(): ${e.toString}',
            name: 'error');
      }
    }
  }

  /// The memo is in Hive (SoundRepository), or a file for older points of
  /// interest
  Future<void> _play() async {
    await SoundRepository().play(player, widget.pointOfInterest.sounds);
  }

  void collapse() {
    dismissKeyboard();
    _expandController.collapse();
  }

  String getTitle() {
    int type = _typeName.isEmpty ? 15 : widget.pointOfInterest.type;
    setState(() => _typeName = poiTypes.toList()[type]['name']);
    return _typeName;
  }

  IconData getTypeIcon() {
    int type = _typeName.isEmpty ? 15 : widget.pointOfInterest.type;
    setState(() =>
        _typeIcon = materialIcon(poiTypes.toList()[type]['iconMaterial']));
    return _typeIcon;
  }

  /// What it is - read only; editing, it's the dropdown
  Widget _typeLine() {
    final Map type = poiTypes[widget.pointOfInterest.type];
    return Row(
      children: [
        Icon(materialIcon(type['iconMaterial']),
            color: Color(poiTypes[17]['colourMaterial'])),
        const SizedBox(width: 8),
        Flexible(
          child: Text('${type['name']}',
              style: textStyle(context: context, color: Colors.black, size: 2)),
        ),
      ],
    );
  }

  Widget unEditableTile() {
    return RrExpansionTile(
      context: context, // round the corners
      child: ExpansionTile(
        backgroundColor: widget.backgroundColor,
        collapsedBackgroundColor: widget.backgroundColor,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _typeLine(),
            Align(
              alignment: AlignmentDirectional.topStart,
              child: Text(widget.pointOfInterest.name,
                  style: titleStyle(context: context, color: Colors.black),
                  textAlign: TextAlign.left),
            ),
            Row(
              children: [
                Expanded(
                  flex: 1,
                  child: StarRating(
                      onRatingChanged: changeRating,
                      rating: widget.pointOfInterest.score),
                ),
              ],
            ),
            Row(children: [
              Expanded(
                flex: 1,
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: Text(
                      widget.pointOfInterest.scored == 0
                          ? 'Not rated yet'
                          : '(${widget.pointOfInterest.scored})',
                      style: const TextStyle(fontSize: 14)),
                ),
              ),
            ]),
          ],
        ),
        onExpansionChanged: (open) {
          if (open) _showOnMap();
        },
        initiallyExpanded: widget.expanded ||
            widget.pointOfInterest.name.isEmpty ||
            widget.pointOfInterest.description.isEmpty,
        children: [
          // its voice memo can still be heard
          if (widget.pointOfInterest.sounds.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.volume_up),
                label: const Text('Play memo'),
                onPressed: _play,
              ),
            ),
          SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(5, 15, 5, 10),
              child: Align(
                alignment: Alignment.topLeft,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.start,
                  children: <Widget>[
                    Align(
                      alignment: Alignment.topLeft,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(10, 0, 0, 0),
                        child: Text('Description',
                            style: titleStyle(
                                context: context,
                                color: Colors.black,
                                size: 3)),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(0, 10, 10, 10),
                            child: Text(
                              widget.pointOfInterest.description,
                              // black - white was hard to read on the light
                              // blue the trip's details give it
                              style: textStyle(
                                  context: context, color: Colors.black),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (widget.pointOfInterest.images.isNotEmpty) // &&
                      Row(
                        children: <Widget>[
                          Expanded(
                            flex: 8,
                            child: SizedBox(
                              height: 350,
                              child: FittedBox(
                                fit: BoxFit.contain,
                                child: PhotoCarousel(
                                  imageRepository: widget.imageRepository,
                                  photos: widget.pointOfInterest.photos,
                                  height: 300,
                                  width: 300,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  loadImage(int id) async {
    if (widget.index == id) {
      int imageCount = widget.pointOfInterest.photos.length + 1;
      final ImagePicker picker = ImagePicker();
      final XFile? xImage = await picker.pickImage(source: ImageSource.gallery);
      if (xImage != null) {
        try {
          String name = '${getUuid()}.${xImage.name.split(".").last}';
          Uint8List bytes = await xImage.readAsBytes();
          var imageMap =
              await widget.imageRepository.loadImage(bytes: bytes, uri: name);
          // get the new key's value to access the image
          String key = imageMap.keys.first;
          Photo newPhoto = Photo(
              url: name, caption: 'image $imageCount', rotation: 0, key: key);
          widget.pointOfInterest.addPhoto(photo: newPhoto);
          _expandController.expand(); // <-- Stop keyboard closing
          setState(() {});
        } catch (e) {
          debugPrint('Error saving temporary image: ${e.toString()}');
        }
      }
      // The gallery closes the keyboard but fn2 can still think it has focus,
      // so requestFocus() alone won't re-show it. Keeping the keyboard means
      // done can always close the drawer.
      fn2.unfocus();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) fn2.requestFocus();
      });
    }
  }

  List<PopupMenuEntry<String>> getPopupMenuItems() {
    try {
      List<PopupMenuEntry<String>> menuItems = poiTypes
          .where(
            (map) => (![9, 11, 12, 16, 18, 19].contains(map['id'])),
          )
          .map<PopupMenuEntry<String>>(
            (e) => PopupMenuItem(
              onTap: () => changeType(e['id']),
              value: e['id'].toString(),
              child: Row(
                children: [
                  Icon(
                    materialIcon(e['iconMaterial']),
                    color: Color(e['colourMaterial']),
                  ),
                  Text(
                    '    ${e['name'] ?? 'Er'} (${e['id']})',
                    style: titleStyle(
                        context: context, color: Colors.black, size: 2),
                  )
                ],
              ),
            ),
          )
          .toList();
      return menuItems;
    } catch (e) {
      developer.log('Error getting Popup data error: ${e.toString()}',
          name: 'error');
    }
    return [];
  }

  List<DropdownMenuEntry<String>> getDropdownMenuItems() {
    try {
      List<DropdownMenuEntry<String>> menuItems = poiTypes
          .where(
            (map) => (![9, 11, 12, 16, 18, 19].contains(map['id'])),
          )
          .map<DropdownMenuEntry<String>>(
            (e) => DropdownMenuEntry(
              value: e['id'].toString(),
              label: e['name'],
              leadingIcon: Icon(
                materialIcon(e['iconMaterial']),
                color: Color(e['colourMaterial']),
              ),
            ),
          )
          .toList();
      return menuItems;
    } catch (e) {
      developer.log('Error getting Popup data error: ${e.toString()}',
          name: 'error');
    }
    return [];
  }

  void changeType(int type) {
    widget.pointOfInterest.type = type;
    getTypeIcon();
    setState(() => getTitle());
  }

  save(int id) {}

  expandChange(index, expanded) async {
    if (expanded) {
      if (MapService().controller != null) {
        try {
          List<Map<String, dynamic>> jsonPointsOfInterest =
              pointsOfInterestToGeoJson(
                  pointsOfInterest: [widget.pointOfInterest]);
          await MapService()
              .controller!
              .setGeoJsonSource("point-of-interest-data", {
            "type": "FeatureCollection",
            "features": jsonPointsOfInterest,
          });
          MapService().controller!.animateCamera(
                CameraUpdate.newLatLng(
                  LatLng(
                    widget.pointOfInterest.point.y.toDouble(),
                    widget.pointOfInterest.point.x.toDouble(),
                  ),
                ),
                duration: Duration(seconds: 1),
              );
        } catch (e) {
          developer.log(
              'Error PointOfInterestTile().expandChange() showing routes: ${e.toString()}',
              name: 'error');
        }
      }
    }
  }

  expand(bool state, bool canEdit) {
    if (state) {
      _expandController.expand();
    } else {
      _expandController.collapse();
    }
  }

  ActionChip imageChip() {
    return ActionChip(
      label: ChipShortcuts.label(
        'Image',
        'i',
        style: labelStyle(context: context, color: Colors.white, size: 3),
      ),
      avatar:
          const Icon(Icons.perm_media_outlined, size: 20, color: Colors.white),
      onPressed: () => loadImage(index),
      backgroundColor: DrivesColours.current.brand,
    );
  }

  ActionChip memoChip() {
    return ActionChip(
      label: ChipShortcuts.label(
        'Memo',
        'm',
        style: labelStyle(
            context: context,
            size: 3,
            color: widget.pointOfInterest.sounds.isNotEmpty
                ? Colors.white
                : Colors.grey),
      ),
      avatar: Icon(
          _memoPlaying ? Icons.volume_off_outlined : Icons.volume_up_outlined,
          size: 20,
          color: widget.pointOfInterest.sounds.isNotEmpty
              ? Colors.white
              : Colors.grey),
      onPressed: _toggleMemo,
      backgroundColor: DrivesColours.current.brand,
    );
  }

  void _toggleMemo() {
    if (!_memoPlaying) {
      _play();
    }
    setState(() => _memoPlaying = !_memoPlaying);
  }

  void _delete() => widget.onDelete?.call(widget.index, widget.listIndex ?? -1);

  /// A key is easily pressed by mistake, so D asks first
  Future<void> _deleteByKey() async {
    bool? sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep it')),
          FilledButton(
              autofocus: true,
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (sure == true && mounted) _delete();
  }

  /// C cancels a new one, D deletes any other
  String get _deleteKey => _isNew ? 'c' : 'd';

  /// Publish a great road (P), or save anything else (S)
  String get _saveKey => promptIndex == 0 ? 'p' : 's';

  void _saveChanges() =>
      CurrentTripItem().refreshMap(change: MapUpdates.pointsOfInterest);

  ActionChip deleteChip() {
    return ActionChip(
      label: ChipShortcuts.label(
        _isNew ? 'Cancel' : 'Delete',
        _deleteKey,
        style: labelStyle(context: context, color: Colors.white, size: 3),
      ),
      avatar: const Icon(Icons.delete, size: 20, color: Colors.white),
      onPressed: _delete,
      backgroundColor: DrivesColours.current.brand,
    );
  }

  ActionChip saveChip() {
    return ActionChip(
      label: ChipShortcuts.label(
        prompts['save'][promptIndex],
        _saveKey,
        style: labelStyle(context: context, color: Colors.white, size: 3),
      ),
      avatar: Icon(promptIndex == 0 ? Icons.publish : Icons.save,
          size: 20, color: Colors.white),
      onPressed: _saveChanges,
      backgroundColor: DrivesColours.current.brand,
    );
  }

  int getIconIndex({required int iconIndex, int fallback = 0}) {
    if (iconIndex == -1) {
      iconIndex = fallback;
    }
    return iconIndex;
  }

  Widget showLocalImage(String url) {
    return SizedBox(width: 160, child: Image.file(File(url)));
  }

  /// Kept only if they've stopped there - otherwise they're told why
  Future<void> changeRating(value) async {
    if (widget.pointOfInterest.uuid.isNotEmpty) {
      final RatingResult result = await putPointOfInterestRating(
          widget.pointOfInterest.uuid, value.toDouble());
      if (!mounted) return;
      if (result.why != null) {
        return cantRateDialog(context, result.why!, title: 'Stop there first');
      }
      if (widget.onRated != null) {
        widget.onRated!(value, widget.index);
      }
      // everyone's, now this one is in
      setState(() {
        widget.pointOfInterest.score = result.average;
        widget.pointOfInterest.scored = result.count;
      });
      MapService().placeRated();
    }
  }
}
