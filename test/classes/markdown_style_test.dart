// The Home and Shop pages' styles are saved as JSON - each text style's
// colour, size, weight and style by its name in the tables in constants.dart.
// A style using something not in those tables made toJson() throw in debug
// (and quietly lose it in release): with no offers published, the web Shop
// page showed "Error getting the data from the server" instead of the page.
import 'package:drives/constants.dart';
import 'package:drives/helpers/markdown_helpers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the base style turns into JSON', () {
    expect(() => MdStyleSheet().toJson(), returnsNormally);
  });

  test("the headings' ink colour survives a save and reload", () {
    Map<String, dynamic> json = MdStyleSheet().toJson();
    MdStyleSheet reloaded = MdStyleSheet.fromJson(json: json);
    expect(reloaded.markdownStyleSheet.h2?.color, const Color(0xFF011D33));
  });

  test('a colour not in the table is left out rather than throwing', () {
    TextStyle style = const TextStyle(
        color: Color(0xFF123456),
        fontSize: 18,
        fontWeight: FontWeight.bold,
        fontStyle: FontStyle.normal);
    Map<String, dynamic> map = style.toDataMap();
    expect(map.containsKey('color'), isFalse);
    expect(
        map['fontSize'], fontSizes.keys.firstWhere((k) => fontSizes[k] == 18));
  });
}
