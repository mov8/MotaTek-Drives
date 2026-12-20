import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import '/services/services.dart';

/// Where a trip starts or ends: shows the choice made, and typing in it finds
/// cities, towns and villages. [choices] are offered above those found.
class TownField extends StatefulWidget {
  static const Map<String, dynamic> here = {'here': true};
  static const Map<String, dynamic> loop = {'loop': true};

  final String label;
  final IconData icon;
  final Map<String, dynamic> value;
  final List<Map<String, dynamic>> choices;
  final bool enabled;
  final void Function(Map<String, dynamic>) onChosen;

  const TownField(
      {super.key,
      required this.label,
      required this.icon,
      required this.value,
      required this.choices,
      required this.onChosen,
      this.enabled = true});

  /// What a choice is called - a town with its county, so that two of a
  /// name can be told apart
  static String name(Map<String, dynamic> place) {
    if (place['here'] == true) return 'Current location';
    if (place['loop'] == true) return 'Same as the start';
    String name = '${place['name'] ?? ''}';
    String county = '${place['county'] ?? ''}';
    return county.isEmpty || county == name ? name : '$name, $county';
  }

  @override
  State<TownField> createState() => _TownFieldState();
}

class _TownFieldState extends State<TownField> {
  late final TextEditingController _text =
      TextEditingController(text: TownField.name(widget.value));
  final FocusNode _focus = FocusNode();
  String _latest = '';
  List<Map<String, dynamic>> _found = [];

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focused);
  }

  /// Empty while it's being typed in, showing every choice; otherwise it
  /// names the one made
  void _focused() {
    if (_focus.hasFocus) {
      _text.clear();
    } else {
      _text.text = TownField.name(widget.value);
    }
    setState(() {});
  }

  @override
  void didUpdateWidget(TownField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus) _text.text = TownField.name(widget.value);
  }

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<Iterable<Map<String, dynamic>>> _options(String typed) async {
    _latest = typed;
    if (!_focus.hasFocus) return const [];
    if (typed.trim().length < 2) return widget.choices;
    bool located = MapService().hasPosition;
    List<Map<String, dynamic>> towns = await getTowns(typed.trim(),
        lat: located ? MapService().currentPosition.latitude : null,
        lng: located ? MapService().currentPosition.longitude : null);
    // an answer for older text, arriving late, doesn't replace a newer one
    if (typed == _latest) _found = towns;
    return [..._found, ...widget.choices];
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => RawAutocomplete<Map<String, dynamic>>(
        textEditingController: _text,
        focusNode: _focus,
        displayStringForOption: TownField.name,
        optionsBuilder: (value) => _options(value.text),
        onSelected: (place) {
          widget.onChosen(place);
          _focus.unfocus();
          _text.text = TownField.name(place);
        },
        fieldViewBuilder: (context, controller, focus, submit) => TextField(
          controller: controller,
          focusNode: focus,
          enabled: widget.enabled,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: focus.hasFocus ? 'Town or village' : null,
            border: const OutlineInputBorder(),
            isDense: true,
            prefixIcon: Icon(widget.icon, size: 20),
            suffixIcon: const Icon(Icons.arrow_drop_down),
          ),
        ),
        optionsViewBuilder: (context, onSelected, options) => Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth, maxHeight: 260),
            // Over the map on the web, the list takes the mouse
            child: PointerInterceptor(
              child: Material(
                elevation: 6,
                borderRadius: BorderRadius.circular(4),
                child: ListView(
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  children: [
                    for (Map<String, dynamic> option in options)
                      ListTile(
                        dense: true,
                        leading: Icon(option['here'] == true
                            ? Icons.my_location
                            : option['loop'] == true
                                ? Icons.loop
                                : Icons.place_outlined),
                        title: Text(TownField.name(option),
                            style: const TextStyle(fontSize: 16)),
                        subtitle: option['what'] == null
                            ? null
                            : Text('${option['what']}'),
                        onTap: () => onSelected(option),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
