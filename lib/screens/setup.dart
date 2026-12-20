import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import '/models/other_models.dart';
import '/classes/classes.dart';
import '/helpers/edit_helpers.dart';
import '/services/push_service.dart';
import '/services/settings_sync.dart';
import '/services/web_helper.dart' show setNewsEmails;
import '/theme.dart';

class SetupForm extends StatefulWidget {
  Function(bool)? onChange;
  SetupForm({super.key, setup, this.onChange});
  @override
  State<SetupForm> createState() => _SetupFormState();
}

class _SetupFormState extends State<SetupForm> {
  /// The settings when the screen opened. The switches change Setup()
  /// directly, so this detects changes and puts the settings back if the
  /// user ignores them.
  late final Map<String, dynamic> _original;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _original = Setup().toJson();
  }

  @override
  void dispose() {
    if (!_saved && _hasChanged()) {
      Setup().fromJson(map: _original); // ignored - put the settings back
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.blue,
      appBar: ScreensAppBar(
          heading: 'Configure the Drives app',
          prompt: 'Enable or disable the features you want.',
          updateHeading: 'You have changed the setup.',
          updateSubHeading: 'Press Save to confirm the changes or Ignore',
          update: _hasChanged(),
          updateMethod: (update) => _update(update: update),
          showAction: _hasChanged()),
      // the same settings as the web's SidePanel - Save keeps them
      body: SetupView(onChange: (_) => setState(() {})),
    );
  }

  /// Called by Save (the app bar tick, or Save in the dialog shown by Back).
  /// Saves the settings to Hive and closes the screen.
  Future<void> _update({bool update = false}) async {
    if (update) {
      try {
        _saved = true; // before the screen can close and put them back
        await saveSettings();
      } catch (e) {
        debugPrint('Error saving setup: ${e.toString()}');
      }
    }
    if (mounted) {
      Navigator.pop(context);
    }
  }

  /// True when a setting differs from when the screen opened. jwt etc. aren't
  /// settings and can change underneath (a token refresh).
  bool _hasChanged() {
    // toJson() is just the settings - unlike the old toMap() it includes
    // the voice choice
    Map<String, dynamic> now = Setup().toJson();
    bool changed = now.keys.any((key) => now[key] != _original[key]);
    widget.onChange?.call(changed);
    return changed;
  }
}

List<DropdownMenuItem<String>> colourChoices(BuildContext context) {
  return [
    for (MapEntry<Color, String> e in uiColours.entries)
      DropdownMenuItem<String>(
        value: e.value,
        child: Row(
          children: [
            Container(
              width: 25,
              height: 25,
              decoration: BoxDecoration(shape: BoxShape.circle, color: e.key),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(5, 0, 10, 0),
              child: Text(
                e.value,
                style:
                    textStyle(context: context, size: 3, color: Colors.black),
              ),
            )
          ],
        ),
      )
  ];
}

class SetupView extends StatefulWidget {
  SetupView({super.key, this.context, this.onChange});
  Function(bool)? onChange;
  BuildContext? context;

  @override
  State<SetupView> createState() => _SetupViewState();
}

class _SetupViewState extends State<SetupView> {
  final Color _textColor = kIsWeb ? Colors.black : Colors.white;

  /// Whether this browser or phone has notifications on. They change
  /// straight away, not on Save - turning them on is when it asks
  /// permission.
  bool _notifications = false;

  @override
  void initState() {
    super.initState();
    PushService().enabled.then((on) {
      if (mounted) setState(() => _notifications = on);
    });
  }

  Future<void> _setNotifications(bool on) async {
    String problem = '';
    if (on) {
      problem = await PushService().enable();
    } else {
      await PushService().disable();
    }
    bool now = await PushService().enabled;
    if (!mounted) return;
    setState(() => _notifications = now);
    if (problem.isNotEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(problem)));
    }
  }

  /// MotaTek's news emails - straight away, not on Save, as the server
  /// keeps it (each email has an unsubscribe link too)
  Future<void> _setNewsEmails(bool on) async {
    String? problem = await setNewsEmails(on);
    if (!mounted) return;
    setState(() {});
    if (problem != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(problem)));
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
        data: Theme.of(context).copyWith(switchTheme: drivesSwitchTheme),
        // a Builder, so what's inside sees that theme
        child: Builder(builder: _settings),
      );

  Widget _settings(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        children: [
          SwitchListTile(
            title: Text('Notifications',
                style: textStyle(context: context, color: _textColor)),
            subtitle: Text('New messages and group drive invitations',
                style: TextStyle(color: _textColor)),
            value: _notifications,
            onChanged: _setNotifications,
            secondary: Icon(Icons.notifications_on_outlined,
                size: 30, color: _textColor),
          ),
          if (Setup().jwt.isNotEmpty)
            SwitchListTile(
              title: Text('News emails from MotaTek',
                  style: textStyle(context: context, color: _textColor)),
              subtitle: Text("What's new in Drives, now and then",
                  style: TextStyle(color: _textColor)),
              value: Setup().user.newsEmails,
              onChanged: _setNewsEmails,
              secondary: Icon(Icons.mail_outline, size: 30, color: _textColor),
            ),
          SwitchListTile(
            title: Text('Help verify trips you drive',
                style: textStyle(context: context, color: _textColor)),
            subtitle: Text(
                'Counts a trip you follow as driven, and the places you stop at. Only which turns and stops you passed is sent - never your route or where you are.',
                style: TextStyle(color: _textColor)),
            value: Setup().verifyDriven,
            onChanged: (bool value) {
              setState(() {
                _hasChanged();
                Setup().verifyDriven = value;
              });
            },
            secondary:
                Icon(Icons.verified_outlined, size: 30, color: _textColor),
          ),
          SwitchListTile(
            title: Text('Auto-rotate map',
                style: textStyle(context: context, color: _textColor)),
            value: Setup().rotateMap,
            onChanged: (bool value) {
              setState(
                () {
                  _hasChanged();
                  Setup().rotateMap = value;
                },
              );
            },
            secondary: Icon(
              Icons.on_device_training,
              size: 30,
              color: _textColor,
            ),
          ),
          SwitchListTile(
            title: Text('Speech with a male voice',
                style: textStyle(context: context, color: _textColor)),
            value: Setup().maleVoice,
            onChanged: (bool value) {
              setState(
                () {
                  _hasChanged();
                  Setup().maleVoice = value;
                },
              );
            },
            secondary: Icon(Icons.record_voice_over_outlined,
                size: 30, color: _textColor),
          ),
          SwitchListTile(
            title: Text('Avoid motorways',
                style: textStyle(context: context, color: _textColor)),
            value: Setup().avoidMotorways,
            onChanged: (bool value) {
              setState(
                () {
                  _hasChanged();
                  Setup().avoidMotorways = value;
                },
              );
            },
            secondary: Icon(Icons.remove_road, size: 30, color: _textColor),
          ),
          SwitchListTile(
            title: Text('Avoid main roads',
                style: textStyle(context: context, color: _textColor)),
            value: Setup().avoidAroads,
            onChanged: (bool value) {
              setState(
                () {
                  _hasChanged();
                  Setup().avoidAroads = value;
                },
              );
            },
            secondary: Icon(Icons.alt_route, size: 30, color: _textColor),
          ),
          SwitchListTile(
            title: Text('Avoid toll roads',
                style: textStyle(context: context, color: _textColor)),
            value: Setup().avoidTollRoads,
            onChanged: (bool value) {
              setState(
                () {
                  _hasChanged();
                  Setup().avoidTollRoads = value;
                },
              );
            },
            secondary: Icon(Icons.toll, size: 30, color: _textColor),
          ),
          SwitchListTile(
            title: Text('Avoid ferries',
                style: textStyle(context: context, color: _textColor)),
            value: Setup().avoidFerries,
            onChanged: (bool value) {
              setState(() {
                _hasChanged();
                Setup().avoidFerries = value;
              });
            },
            secondary: Icon(Icons.directions_boat_outlined,
                size: 30, color: _textColor),
          ),
          ListTile(
            leading: Icon(Icons.auto_awesome, size: 30, color: _textColor),
            title: Text('Places Auto-route favours',
                style: textStyle(context: context, color: _textColor)),
            subtitle: Text(
                "Used when your request doesn't say what you'd like to see",
                style: TextStyle(color: _textColor)),
          ),
          _like('Castles and historic houses', Setup().likeHistoric,
              (value) => Setup().likeHistoric = value),
          _like('Museums and galleries', Setup().likeMuseums,
              (value) => Setup().likeMuseums = value),
          _like('Gardens and nature', Setup().likeNature,
              (value) => Setup().likeNature = value),
          _like('Viewpoints', Setup().likeViews,
              (value) => Setup().likeViews = value),
          _like('Churches and monuments', Setup().likeChurches,
              (value) => Setup().likeChurches = value),
          SwitchListTile(
            title: Text('Show un-reviewed pubs and bars',
                style: textStyle(context: context, color: _textColor)),
            value: Setup().osmPubs,
            onChanged: (bool value) {
              setState(() {
                _hasChanged();
                Setup().osmPubs = value;
              });
            },
            secondary:
                Icon(Icons.sports_bar_outlined, size: 30, color: _textColor),
          ),
          SwitchListTile(
            title: Text('Show un-reviewed cafes and restaurants',
                style: textStyle(context: context, color: _textColor)),
            value: Setup().osmRestaurants,
            onChanged: (bool value) {
              setState(() {
                _hasChanged();
                Setup().osmRestaurants = value;
              });
            },
            secondary:
                Icon(Icons.restaurant_outlined, size: 30, color: _textColor),
          ),
          SwitchListTile(
            title: Text('Show fuel and charging stations',
                style: textStyle(context: context, color: _textColor)),
            value: Setup().osmFuel,
            onChanged: (bool value) {
              setState(() {
                _hasChanged();
                Setup().osmFuel = value;
              });
            },
            secondary: Icon(Icons.local_gas_station_outlined,
                size: 30, color: _textColor),
          ),
          SwitchListTile(
            title: Text('Show toilets',
                style: textStyle(context: context, color: _textColor)),
            value: Setup().osmToilets,
            onChanged: (bool value) {
              setState(() {
                _hasChanged();
                Setup().osmToilets = value;
              });
            },
            secondary: Icon(Icons.wc_outlined, size: 30, color: _textColor),
          ),
          SwitchListTile(
            title: Text('Show un-reviewed historic sites',
                style: textStyle(context: context, color: _textColor)),
            value: Setup().osmHistorical,
            onChanged: (bool value) {
              setState(() {
                _hasChanged();
                Setup().osmHistorical = value;
              });
            },
            secondary: Icon(Icons.castle_outlined, size: 30, color: _textColor),
          ),
          SwitchListTile(
            title: Text('Show cashpoints',
                style: textStyle(context: context, color: _textColor)),
            value: Setup().osmAtms,
            onChanged: (bool value) {
              setState(() {
                _hasChanged();
                Setup().osmAtms = value;
              });
            },
            secondary:
                Icon(Icons.local_atm_outlined, size: 30, color: _textColor),
          ),
          SwitchListTile(
            title: Text('Dark mode',
                style: textStyle(context: context, color: _textColor)),
            value: Setup().dark,
            onChanged: (bool value) {
              setState(
                () {
                  _hasChanged();
                  Setup().dark = value;
                },
              );
            },
            secondary: Icon(
              Icons.dark_mode,
              color: _textColor,
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 5, 10),
                  child: DropdownButtonFormField<String>(
                    decoration: InputDecoration(
                        border: OutlineInputBorder(),
                        labelText: 'Point of Interest Background',
                        labelStyle: labelStyle(context: context)),
                    initialValue: uiColours.values
                        .elementAt(Setup().pointOfInterestColour),
                    items: colourChoices(context),
                    onChanged: (chosen) => setState(() {
                      _hasChanged();
                      Setup().pointOfInterestColour =
                          uiColours.values.toList().indexOf(chosen.toString());
                    }),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(5, 10, 10, 10),
                  child: DropdownButtonFormField<String>(
                    decoration: InputDecoration(
                        border: OutlineInputBorder(),
                        labelText: 'Point of Interest Foreground',
                        labelStyle: labelStyle(context: context)),
                    initialValue: uiColours.values
                        .elementAt(Setup().pointOfInterestColour2),
                    items: colourChoices(context),
                    onChanged: (chosen) => setState(() {
                      _hasChanged();
                      Setup().pointOfInterestColour2 =
                          uiColours.values.toList().indexOf(chosen.toString());
                    }),
                  ),
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                  child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 10, 5, 10),
                      child: DropdownButtonFormField<String>(
                        decoration: InputDecoration(
                            border: OutlineInputBorder(),
                            labelText: 'Waypoint Background',
                            labelStyle: labelStyle(context: context)),
                        initialValue:
                            uiColours.values.elementAt(Setup().waypointColour),
                        items: colourChoices(context),
                        onChanged: (chosen) => setState(() {
                          _hasChanged();
                          Setup().waypointColour = uiColours.values
                              .toList()
                              .indexOf(chosen.toString());
                        }),
                      ))),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(5, 10, 10, 10),
                  child: DropdownButtonFormField<String>(
                    decoration: InputDecoration(
                      border: OutlineInputBorder(),
                      labelText: 'Waypoint Foreground',
                      labelStyle: labelStyle(context: context),
                    ),
                    initialValue:
                        uiColours.values.elementAt(Setup().waypointColour2),
                    items: colourChoices(context),
                    onChanged: (chosen) => setState(() {
                      _hasChanged();
                      Setup().waypointColour2 =
                          uiColours.values.toList().indexOf(chosen.toString());
                    }),
                  ),
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 5, 10),
                  child: DropdownButtonFormField<String>(
                    decoration: InputDecoration(
                      border: OutlineInputBorder(),
                      labelText: 'Route colour',
                      labelStyle: labelStyle(context: context),
                    ),
                    initialValue:
                        uiColours.values.elementAt(Setup().routeColour),
                    items: colourChoices(context),
                    onChanged: (chosen) => setState(() {
                      _hasChanged();
                      Setup().routeColour =
                          uiColours.values.toList().indexOf(chosen.toString());
                    }),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(5, 10, 10, 10),
                  child: DropdownButtonFormField<String>(
                    decoration: InputDecoration(
                      border: OutlineInputBorder(),
                      labelText: 'Good route colour',
                      labelStyle: labelStyle(context: context),
                    ),
                    initialValue:
                        uiColours.values.elementAt(Setup().goodRouteColour),
                    items: colourChoices(context),
                    onChanged: (chosen) => setState(() {
                      _hasChanged();
                      Setup().goodRouteColour =
                          uiColours.values.toList().indexOf(chosen.toString());
                    }),
                  ),
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 5, 10),
                  child: DropdownButtonFormField<String>(
                    decoration: InputDecoration(
                      border: OutlineInputBorder(),
                      labelText: 'Published trip colour',
                      labelStyle: labelStyle(context: context),
                    ),
                    initialValue:
                        uiColours.values.elementAt(Setup().publishedTripColour),
                    items: colourChoices(context),
                    onChanged: (chosen) => setState(() {
                      _hasChanged();
                      Setup().publishedTripColour =
                          uiColours.values.toList().indexOf(chosen.toString());
                    }),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 5, 10),
                  child: DropdownButtonFormField<String>(
                    decoration: InputDecoration(
                      border: OutlineInputBorder(),
                      labelText: 'Highlight colour',
                      labelStyle: labelStyle(context: context),
                    ),
                    initialValue:
                        uiColours.values.elementAt(Setup().highlightedColour),
                    items: colourChoices(context),
                    onChanged: (chosen) => setState(() {
                      _hasChanged();
                      Setup().highlightedColour =
                          uiColours.values.toList().indexOf(chosen.toString());
                    }),
                  ),
                ),
              ),
            ],
          ),
          Row(children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(5, 10, 10, 10),
                child: DropdownButtonFormField<String>(
                  decoration: InputDecoration(
                    border: OutlineInputBorder(),
                    labelText: 'Selected colour',
                    labelStyle: labelStyle(context: context),
                  ),
                  style:
                      textStyle(context: context, size: 3, color: _textColor),
                  initialValue:
                      uiColours.values.elementAt(Setup().selectedColour),
                  items: colourChoices(context),
                  onChanged: (chosen) => setState(() {
                    _hasChanged();
                    Setup().selectedColour =
                        uiColours.values.toList().indexOf(chosen.toString());
                  }),
                ),
              ),
            ),
            const Expanded(child: SizedBox()),
          ]),
          SizedBox(height: 75),
        ],
      ),
    );
  }

  /// A slider from Less to More, in five steps
  Widget _like(String name, int value, void Function(int) set) {
    final TextStyle style = TextStyle(color: _textColor);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: style),
          Row(children: [
            Text('Less', style: style),
            Expanded(
              child: Slider(
                value: value.clamp(-2, 2).toDouble(),
                min: -2,
                max: 2,
                divisions: 4,
                activeColor: _textColor,
                inactiveColor: _textColor.withValues(alpha: 0.3),
                label: const [
                  'Much less',
                  'Less',
                  'No preference',
                  'More',
                  'Much more'
                ][value.clamp(-2, 2) + 2],
                semanticFormatterCallback: (_) => name,
                onChanged: (chosen) => setState(() {
                  _hasChanged();
                  set(chosen.round());
                }),
              ),
            ),
            Text('More', style: style),
          ]),
        ],
      ),
    );
  }

  bool _hasChanged({bool value = true}) {
    if (widget.onChange != null) {
      widget.onChange!(true);
    }
    return value;
  }
}
