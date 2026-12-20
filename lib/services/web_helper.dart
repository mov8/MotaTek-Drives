import 'dart:async';
import 'package:universal_io/universal_io.dart';
import 'dart:convert';
import 'dart:math' show max;
import 'dart:typed_data';
import '/constants.dart';
import '/classes/classes.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import '/models/models.dart';
import '/services/services.dart';
import '/services/settings_sync.dart';
import '/screens/dialogs.dart' show rateStopsDialog;
import '/classes/route.dart' as mt;
import '/helpers/log.dart' as developer;

Map<String, String> webHeader({bool secure = false}) {
  Map<String, String> header = {'Content-Type': 'application/json'};
  if (secure) {
    header['Authorization'] = 'Bearer ${Setup().jwt}';
  }
  return header;
}

Future<http.Response> getWebData(
    {required Uri uri, bool secure = false, int timeout = 10}) async {
  http.Response response = await http
      .get(uri, headers: webHeader(secure: secure))
      .timeout(Duration(seconds: timeout));
  return response;
}

Future<http.Response> postWebData(
    {required Uri uri,
    required String body,
    bool secure = true,
    int timeout = 10}) async {
  Map<String, String> headers = webHeader(secure: secure);
  final http.Response response = await http
      .post(uri, headers: headers, body: body)
      .timeout(Duration(seconds: timeout));
  return response;
}

Future<List<String>> getSuggestions(String value) async {
  String baseURL = 'https://photon.komoot.io/api/?q=$value';
  List<String> suggestions = [''];
  var url = Uri.parse(baseURL);
  if (value.length > 2) {
    dynamic response = await http.get(url);
    if (response.statusCode == 200) {
      dynamic jResponse = json.decode(response.body);
      for (int i = 0; i < jResponse["features"].length; i++) {
        if (settlementTypes
            .contains(jResponse["features"][i]["properties"]["type"])) {
          suggestions.add(
              '${jResponse["features"][i]["properties"]["name"]} ${jResponse["features"][i]["properties"]["county"] ?? ""} ${jResponse["features"][i]["properties"]["state"] ?? ""}');
        }
      }
    }
  }
  return suggestions;
}

Future<List<String>> getApiOptions(
    {String type = 'email', String value = '', bool secure = true}) async {
  List<dynamic> results = [];
  if (value.isNotEmpty) {
    try {
      final http.Response response = await getWebData(
          uri: Uri.parse('$urlUser/emails/$value/${secure ? 'True' : 'False'}'),
          secure: secure);
      if ([200, 201].contains(response.statusCode)) {
        results = jsonDecode(response.body);
      }
    } catch (e) {
      developer.log(
          'Error WebHelpers getApiOptions() getting api list ${e.toString()}, results.length() ${results.length}',
          name: 'error');
    }
  }
  return List<String>.from(results);
}

/// Admin: everyone who can log in, for Remove user - their name and email.
/// Null if they couldn't be fetched.
Future<List<Map<String, String>>?> getUsers() async {
  try {
    final http.Response response =
        await getWebData(uri: Uri.parse('$urlUser/list'), secure: true);
    if (response.statusCode == 200) {
      return [
        for (var user in jsonDecode(response.body))
          {
            'name': '${user['forename'] ?? ''} ${user['surname'] ?? ''}'.trim(),
            'email': '${user['email']}',
          }
      ];
    }
    developer.log('getUsers(): ${response.statusCode}', name: 'error');
  } catch (e) {
    developer.log('getUsers(): ${e.toString()}', name: 'error');
  }
  return null;
}

Future<List<String>> getApiContacts(
    {String type = 'email', String value = ''}) async {
  List<dynamic> results = [];
  if (value.isNotEmpty) {
    try {
      final http.Response response = await getWebData(
          uri: Uri.parse('$urlUser/contact_email/$value'), secure: true);
      if ([200, 201].contains(response.statusCode)) {
        results = jsonDecode(response.body);
      }
    } catch (e) {
      debugPrint(
          'Error getting api list ${e.toString()}, results.length() ${results.length}');
    }
  }
  return List<String>.from(results);
}

Future<List<Place>> getPlaces({String value = ''}) async {
  List<Place> results = [];
  if (value.isNotEmpty) {
    try {
      final http.Response response = await getWebData(
          uri: Uri.parse('$urlPointOfInterest/places/$value'), secure: false);
      if ([200, 201].contains(response.statusCode)) {
        dynamic maps = jsonDecode(response.body);
        for (Map<String, dynamic> map in maps) {
          results.add(Place.fromMap(map: map));
        }
      }
    } catch (e) {
      debugPrint(
          'Error getting api list ${e.toString()}, results.length() ${results.length}');
    }
  }
  return results;
}

/// Cities, towns and villages whose names start with [typed], for choosing
/// where a trip starts or ends - given [lat] and [lng], the nearer ones first
Future<List<Map<String, dynamic>>> getTowns(String typed,
    {double? lat, double? lng}) async {
  try {
    final Uri uri = Uri.parse('$urlPlanner/towns/${Uri.encodeComponent(typed)}')
        .replace(
            queryParameters:
                lat == null ? null : {'lat': '$lat', 'lng': '$lng'});
    final http.Response response = await getWebData(uri: uri, secure: false);
    if (response.statusCode == 200) {
      return List<Map<String, dynamic>>.from(jsonDecode(response.body));
    }
  } catch (e) {
    debugPrint('web_helper.getTowns() error: ${e.toString()}');
  }
  return [];
}

Future<LatLng> getPosition(String value) async {
  String baseURL = 'https://photon.komoot.io/api/?q=$value&limit=1';
  LatLng pos = const LatLng(0.00, 0.00);
  var url = Uri.parse(baseURL);
  if (value.length > 2) {
    try {
      dynamic response = await http.get(url);
      if (response.statusCode == 200) {
        dynamic jResponse = json.decode(response.body);
        pos = LatLng(jResponse["features"][0]["geometry"]["coordinates"][1],
            jResponse["features"][0]["geometry"]["coordinates"][0]);
      }
    } catch (e) {
      debugPrint('web_helper.getPosition() error: ${e.toString()}');
    }
  }
  return pos;
}

Future<Map<String, dynamic>> postUser(
    {required User user, bool register = false}) async {
  int code = 500;
  try {
    var uri = Uri.parse('$urlUser/${register ? "register" : "login"}');
    http.Response response =
        await postWebData(uri: uri, body: jsonEncode(user.toMapApi()));
    Map<String, dynamic> map = jsonDecode(response.body);
    code = response.statusCode;
    if ([200, 201].contains(code)) {
      Setup().jwt = map['token'];
      await Setup().save();
      await syncSettings();
      PushService().refresh(); // this device's notifications are theirs now
      return {'msg': 'OK', 'code': code};
    } else {
      map['msg'] = 'error';
      // (it was always 404, so every failure read as a wrong code)
      map['code'] = code;
      return map;
    }
  } catch (e) {
    debugPrint('Login error: ${e.toString()}');
  }
  return {'msg': 'error', 'code': code};
}

Future<bool> postValidateUser({required User user}) async {
  try {
    var uri = Uri.parse('$urlUser/validate');
    Map<String, String> data = {"email": user.email, "name": user.forename};
    http.Response response =
        await postWebData(uri: uri, body: jsonEncode(data));
    if (response.statusCode != 201) {
      return false;
    }
  } catch (e) {
    debugPrint('Error sending validation request: ${e.toString()}');
    return false;
  }

  return true;
}

Future<Map<String, dynamic>> postContacts(
    {required List<Map<String, dynamic>> data}) async {
  try {
    var uri = Uri.parse('$urlUser/survey');
    http.Response response =
        await postWebData(uri: uri, body: jsonEncode(data));
    Map<String, dynamic> map = jsonDecode(response.body);
    if ([200, 201].contains(response.statusCode)) {
      Setup().jwt = map['token'];
      Setup().save();
      return {'msg': 'OK'};
    } else {
      return map;
    }
  } catch (e) {
    debugPrint('Login error: ${e.toString()}');
  }
  return {'message': 'error'};
}

/// A fresh token for the saved one: the new token, '' if the server rejected
/// it (expired or invalid - the user has to log in again), or null if the
/// server couldn't be reached (offline - keep the saved one)
Future<String?> refreshToken() async {
  try {
    final http.Response response =
        await getWebData(uri: Uri.parse('$urlUser/token'), secure: true);
    if ([200, 201].contains(response.statusCode)) {
      Map<String, dynamic> data = jsonDecode(response.body);
      return data['token'] ?? '';
    }
    // The API answers 408 'jwt invalid' for a token it doesn't accept
    return [401, 403, 408, 422].contains(response.statusCode) ? '' : null;
  } catch (e) {
    developer.log('Error refreshing jwt token: ${e.toString()}', name: 'error');
    return null;
  }
}

Future<void> getUserDetails({required String email}) async {
  final http.Response response =
      // your own details - the API needs the login token
      await getWebData(uri: Uri.parse('$urlUser/user/$email'), secure: true);
  if ([200, 201].contains(response.statusCode)) {
    try {
      Map<String, dynamic> data = jsonDecode(response.body);
      // (it set Setup().jwt from a 'token' this route never sends, which
      // logged you out)
      Setup().user.forename = data['forename'] ?? '';
      Setup().user.surname = data['surname'] ?? '';
      // the server's, as the device's can be missing
      Setup().user.email = data['email'] ?? email;
      Setup().user.phone = data['phone'] ?? '';
      Setup().user.type = data['type'] ?? 1;
      Setup().user.newsEmails = data['news_emails'] != false;
      ClubService().read(data); // their clubs
    } catch (e) {
      debugPrint('Error retrieving user data: ${e.toString()}');
    }
  }
}

/// Send feedback - to the control panel's inbox. Null, or why not.
Future<String?> sendFeedback(
    {required String category,
    required String message,
    required String appVersion,
    required String platform,
    required String screen}) async {
  try {
    final http.Response response = await postWebData(
        uri: Uri.parse('$urlUser/app_feedback'),
        body: jsonEncode({
          'category': category,
          'message': message,
          'app_version': appVersion,
          'platform': platform,
          'screen': screen
        }));
    if (response.statusCode == 201) return null;
    dynamic body = response.body.isEmpty ? null : jsonDecode(response.body);
    return (body is Map ? body['msg'] : null) ?? "Couldn't send it just now";
  } catch (e) {
    developer.log('sendFeedback(): ${e.toString()}', name: 'error');
    return "Couldn't reach Drives - check your connection";
  }
}

/// Turns MotaTek's news emails on or off for the user - null, or why not
Future<String?> setNewsEmails(bool on) async {
  try {
    final http.Response response = await postWebData(
        uri: Uri.parse('$urlUser/news'), body: jsonEncode({'on': on}));
    if (response.statusCode != 200) return "Couldn't change that just now";
    Setup().user.newsEmails = jsonDecode(response.body)['news_emails'] == true;
    return null;
  } catch (e) {
    developer.log('setNewsEmails(): ${e.toString()}', name: 'error');
    return "Couldn't reach Drives - check your connection";
  }
}

/// The counts of the user's messages, trips and shop items, into Setup().
/// False if the server didn't give them
Future<bool> getStats() async {
  final http.Response response =
      await getWebData(uri: Uri.parse('$urlUser/stats'), secure: true);
  if ([200, 201].contains(response.statusCode)) {
    try {
      Map<String, dynamic> data = jsonDecode(response.body);
      Setup().messageCount = data['messages'] ?? 0;
      Setup().tripCount = data['trips'] ?? 0;
      Setup().shopCount = data['shop'] ?? 0;
      return true;
    } catch (e) {
      debugPrint('Error getting stats: ${e.toString()}');
    }
  }
  return false;
}

Future<Map<String, dynamic>> tryLogin({required User user}) async {
  bool register = user.password.length <= 6;
  var uri = Uri.parse('$urlUser/${register ? "register" : "login"}');
  int code = 500;
  Map<String, dynamic> map = {};

  try {
    http.Response response =
        await postWebData(uri: uri, body: jsonEncode(user.toMap()));
    code = response.statusCode;

    if (response.body.isNotEmpty) {
      map = jsonDecode(response.body);
      if (code == 200) {
        Setup().user.forename = map['forename'];
        Setup().user.surname = map['surname'];
        Setup().user.phone = map['phone'];
        Setup().user.type = map['type'];
        Setup().user.newsEmails = map['news_emails'] != false;
        Setup().jwt = map['token'];
        ClubService().read(map); // their clubs
        Setup().saveUser();
        await Setup().save();
        await syncSettings();
        PushService().refresh(); // this device's notifications are theirs now
        return {'msg': 'OK'};
      } else if (map.isNotEmpty) {
        return {'msg': map['msg'] ?? 'error', 'response_status_code': code};
      }
    } else {
      return {'msg': 'Data is empty', 'response_status_code': code};
    }
  } catch (e) {
    developer.log(
        'Login error: ${e.toString()} status code: $code uri: $uri map: ${map.toString()}',
        name: 'error');
    return {'msg': map['msg'] ?? 'error', 'response_status_code': code};
  }
  return {'msg': 'Data is empty', 'response_status_code': code};
}

/// Why a login didn't work: no such user (204), or the wrong password only
/// when the server says so (401). Anything else - the server failing, no
/// connection - is worth another try, not a password reset.
LoginStatus loginRefused(Map<String, dynamic> response) =>
    switch (response['response_status_code']) {
      204 => LoginStatus.emailUnknown,
      401 => LoginStatus.passwordUnknown,
      _ => LoginStatus.loginFailed,
    };

Future<dynamic> publish(MyTripItem tripItem) async {
  Map<String, dynamic> apiData = tripItem.toJson();
  dynamic response;
  try {
    /// The MyTripItem List<Image> images contains all the images for the whole drive including
    /// the points of interest. This is so that all images can be displayed in the MyTripTile
    /// As the whole trip is being published as a single Json object it makes sense to upload all
    /// the images in a single MultiPart.
    /// On the API as Drives are now downloaded as a single Json Object too it makes sense to again
    /// down load the images in a single MultiPart.
    /// To make life easier, and ensure that the order of the PointOfInterest images is correct they are to be named
    /// as {pointOfInterest.uri}_{imageNumber}.jpg. The pointOfInterest.uri will be generated on creation.
    /// On the API the POI files should have a new safe name generated, and both the
    /// The PointsOfInterest.Images can still hold the references to their own images to help reduce the
    /// work done by the app.
    /// Start the images list with the Drive map
    /// request.files.add(await http.MultipartFile.fromPath('map', photos[0].url));

    /// Images are stored in Hive (ImageRepository) - only trips saved before
    /// that have them as files - so each is read by its key.
    ImageRepository imageRepository = ImageRepository();
    List<http.MultipartFile> files = [];

    // The trip's first image is its map
    List<Photo> tripPhotos = tripItem.images.isEmpty
        ? []
        : photosFromJson(photoString: tripItem.images);
    if (tripPhotos.isNotEmpty) {
      Uint8List? bytes = await _photoBytes(tripPhotos.first, imageRepository);
      if (bytes != null) {
        files.add(
          http.MultipartFile.fromBytes(
              'files', // <-- Must have this as it is used on api request.files.getlist('files')
              bytes,
              filename: 'map.png'),
        );
      }
    }

    for (PointOfInterest pointOfInterest in tripItem.pointsOfInterest) {
      List<Photo> photos = pointOfInterest.photos.isNotEmpty
          ? pointOfInterest.photos
          : pointOfInterest.images.isEmpty
              ? []
              : photosFromJson(photoString: pointOfInterest.images);
      for (int j = 0; j < photos.length; j++) {
        try {
          Uint8List? bytes = await _photoBytes(photos[j], imageRepository);
          if (bytes != null) {
            files.add(
              http.MultipartFile.fromBytes(
                'files',
                bytes,
                filename: '${pointOfInterest.uuid}_${j + 1}.jpg',
              ),
            );
          }
        } catch (e) {
          developer.log('Error WebHelper publish() ${e.toString()}',
              name: 'error');
        }
      }
    }
    var request = http.MultipartRequest('POST', Uri.parse('$urlDrive/publish'));
    request.headers['Authorization'] = 'Bearer ${Setup().jwt}';
    request.fields['data'] = jsonEncode(apiData);
    request.files.addAll(files);
    response = await request.send().timeout(const Duration(seconds: 30));
    if (response.statusCode == 200) tripItem.publishedUri = tripItem.uri;
    return response.statusCode;
  } catch (e) {
    developer.log(
        'Error WebHelper publish() ${e.toString()} ${response?.statusCode}',
        name: 'error');
  }
  return ' ';
}

/// A photo's image bytes - from Hive by its key (photo.key, or the 32
/// character name in its url), or from its file for a trip saved before
/// images were kept in Hive. Null if it can't be found.
Future<Uint8List?> _photoBytes(
    Photo photo, ImageRepository imageRepository) async {
  String key = photo.key.isNotEmpty ? photo.key : getFileName(url: photo.url);
  Uint8List? bytes = await imageRepository.imageBytes(key);
  if (bytes != null) return bytes;
  if (!kIsWeb && photo.url.isNotEmpty && await File(photo.url).exists()) {
    return await File(photo.url).readAsBytes();
  }
  return null;
}

Future<String> postWithPhotos(
    {required String url,
    Map<String, dynamic> fields = const {},
    List<Photo> photos = const [],
    int timeout = 20}) async {
  var request = http.MultipartRequest('POST', Uri.parse(url));

  dynamic response;
  try {
    request.headers['Authorization'] = 'Bearer ${Setup().jwt}';
    fields.forEach((key, value) => request.fields[key] = value.toString());
    // Images are in Hive (or files for older ones) - see _photoBytes()
    ImageRepository imageRepository = ImageRepository();
    for (Photo photo in photos) {
      Uint8List? bytes = await _photoBytes(photo, imageRepository);
      if (bytes != null) {
        request.files.add(http.MultipartFile.fromBytes('files', bytes,
            filename: photo.url.split('/').last));
      }
    }
    response = await request.send().timeout(Duration(seconds: timeout));
    if (response.statusCode == 201) {
      dynamic responseData = await response.stream.bytesToString();
      return jsonEncode(responseData);
    } else {
      return jsonEncode({'token': '', 'code': response.statusCode});
    }
  } catch (e) {
    if (e is TimeoutException) {
      debugPrint('Request timed out');
    } else {
      debugPrint('Error posting trip: ${e.toString()}');
    }
  }
  return '';
}

mt.Route polylineFromMap(
    {required Map<String, dynamic> map,
    bool goodRoad = false,
    int driveKey = -1}) {
  return mt.Route(
    lines: [],
    id: -1,
  );
}

Future<bool> postOsmReview({required Map<String, dynamic> reviewMap}) async {
  http.Response response = await postWebData(
      uri: Uri.parse('$urlOsmReview/add'),
      body: jsonEncode(reviewMap),
      secure: true,
      timeout: 5);

  return (response.statusCode == 201);
}

Future<List<dynamic>> getOsmReviews({required String osmId}) async {
  http.Response response =
      await getWebData(uri: Uri.parse('$urlOsmReview/$osmId'));
  if (response.statusCode == 200) {
    try {
      List<dynamic> dataJson = jsonDecode(response.body);
      return dataJson;
    } catch (e) {
      debugPrint('Error ${e.toString()}');
      return [];
    }
  } else {
    return [];
  }
}

String endpoint(
    {required String driveUri,
    required String pointOfInterestUri,
    String images = ''}) {
  return '$urlDriveImages/$driveUri/$pointOfInterestUri/';
}

List<String> webUrls(
    String driveUri, String pointOfInterestUri, String uriString) {
  if (uriString.length > 4) {
    List<String> files = [uriString.substring(2, uriString.length - 2)];
    List<String> urls = [
      for (String file in files)
        '$urlDrive/images/$driveUri/$pointOfInterestUri/$file'
    ];
    if (urls.isNotEmpty) {}
    return urls;
  }
  return [];
}

/// getFeatures returns all the features from the API
/// type 1: drives
/// type 2: points of interest excluding type 12 ad 16
/// type 3: good roads

/// Every published trip, newest first - for the admin screens (admins only)
Future<List<TripSummary>> getTripSummaries() async {
  List<TripSummary> summaries = [];
  try {
    final http.Response response =
        await getWebData(uri: Uri.parse('$urlDrive/summaries'), secure: true);
    if (response.statusCode == 200) {
      for (Map<String, dynamic> trip in jsonDecode(response.body)) {
        summaries.add(TripSummary.fromMap(map: trip));
      }
    } else {
      developer.log('getTripSummaries(): ${response.statusCode}',
          name: 'error');
    }
  } catch (e) {
    developer.log('getTripSummaries(): ${e.toString()}', name: 'error');
  }
  return summaries;
}

Future<List<TripItem>> getTrips() async {
  List<TripItem> trips = [];
  return trips;
}

Future<bool> deleteWebTrip({required List<Map<String, String>> uriMap}) async {
  Map<String, String> headers = {
    'Authorization': 'Bearer ${Setup().jwt}',
    "Content-Type": "application/json; charset=UTF-8"
  };
  var body = jsonEncode(uriMap);

  final http.Response response = await http
      .post(Uri.parse('$urlDrive/delete'), headers: headers, body: body)
      .timeout(const Duration(seconds: 20));
  return response.statusCode == 200;
}

Future<bool> deleteWebUser({required Map<String, dynamic> uriMap}) async {
  Map<String, String> headers = {
    'Authorization': 'Bearer ${Setup().jwt}',
    "Content-Type": "application/json; charset=UTF-8"
  };
  var body = jsonEncode(uriMap);

  final http.Response response = await http
      .post(Uri.parse('$urlUser/delete'), headers: headers, body: body)
      .timeout(const Duration(seconds: 20));
  return response.statusCode == 200;
}

Future<Uint8List> getImageBytes({required String url}) async {
  Uint8List data = Uint8List.fromList([]);
  final response =
      await http.get(Uri.parse(url)).timeout(const Duration(seconds: 10));
  if (response.statusCode == 200) {
    data = response.bodyBytes;
  }
  return data;
}
// ImageCache

Future<void> getAndSaveImage(
    {required String url, required String filePath}) async {
  final response =
      await http.get(Uri.parse(url)).timeout(const Duration(seconds: 10));
  if (response.statusCode == 200) {
    // Get the document directory path
    // Construct the file path for saving the image

    // Write the image data to the file
    // "/data/user/0/com.example.drives/app_flutter/drive3/3f6c5f2e-d164-4349-8a30-1085d643387c.jpg"
    try {
      final file = File(filePath);
      await file.writeAsBytes(response.bodyBytes);
      if (file.existsSync()) {}
    } catch (e) {}
  }

  return;
}

/// A rating: [why] is null when it's kept, otherwise why not, to show - only
/// people who've driven a trip, or stopped at a point of interest, can rate
/// it. When kept, [average] and [count] are what everyone's ratings now come
/// to.
typedef RatingResult = ({String? why, double average, int count});

Future<RatingResult> _rate(Uri uri, Map<String, dynamic> rating) async {
  RatingResult refused(String why) => (why: why, average: 0, count: 0);
  if (Setup().jwt.isEmpty) return refused('Log in to rate trips and places.');
  try {
    final http.Response response = await http.post(uri,
        headers: webHeader(secure: true), body: jsonEncode(rating));
    dynamic body = response.body.isEmpty ? null : jsonDecode(response.body);
    if ([200, 201].contains(response.statusCode)) {
      return (
        why: null,
        average:
            (((body is Map ? body['rating'] : null) ?? 0) as num).toDouble(),
        count: (((body is Map ? body['rated'] : null) ?? 0) as num).toInt(),
      );
    }
    return refused(
        (body is Map ? body['msg'] : null) ?? "Your rating couldn't be kept");
  } catch (e) {
    developer.log('_rate(): ${e.toString()}', name: 'error');
    return refused("Couldn't reach Drives - check your connection");
  }
}

Future<RatingResult> putDriveRating(String uri, int score) =>
    _rate(Uri.parse('$urlDriveRating/add'), {'drive_id': uri, 'rating': score});

Future<RatingResult> putPointOfInterestRating(String uri, double score) =>
    _rate(Uri.parse('$urlPointOfInterestRating/add'), {
      'point_of_interest_id': uri.substring(uri.indexOf('/') + 1),
      'rating': score
    });

/// Gets all the information about a trip in one json object from the api
/// Drive - {id, title, sub_title, body, added, images, score, scored, distance, [routes], [maneuvers], [pointsOfInterest]}
/// [routes] uri drive_uri point_of_interest_uri points
/// [maneuvers] uri road_from road_to exit bearing_before bearing_after location modifier type distance
/// [pointsOfInterest] uri drive_id type name description images point
///
///
/// "Write it for me": a name, summary and description for the trip as it
/// is now, written from its route and points of interest - ({title,
/// summary, description}, null), or (null, why not)
Future<(Map<String, dynamic>?, String?)> describeTrip(MyTripItem trip) async {
  List<List<double>> waypoints = [
    for (Waypoint waypoint
        in trip.routes.isEmpty ? [] : trip.routes.first.waypoints)
      if (!waypoint.revisit || waypoint == trip.routes.first.waypoints.last)
        [waypoint.point.y.toDouble(), waypoint.point.x.toDouble()]
  ];
  if (waypoints.length < 2) {
    // A tracked trip has only its line - every so many points of it
    List<List<double>> line = [
      for (mt.Route route in trip.routes) ...route.lines
    ];
    int step = max(1, line.length ~/ 40);
    waypoints = [
      for (int i = 0; i < line.length; i += step) [line[i][1], line[i][0]],
      if (line.isNotEmpty) [line.last[1], line.last[0]],
    ];
  }
  List<Map<String, String>> places = [
    for (PointOfInterest poi in trip.pointsOfInterest)
      // not the Start / Waypoint / End markers
      if (![12, 17, 18].contains(poi.type))
        {
          'name': poi.name,
          'type': poi.type >= 0 && poi.type < poiTypes.length
              ? poiTypes[poi.type]['name']
              : '',
          'description': poi.description,
        }
  ];
  try {
    final http.Response response = await postWebData(
        uri: Uri.parse('$urlPlanner/describe'),
        body:
            jsonEncode({'waypoints': waypoints, 'points_of_interest': places}),
        timeout: 60);
    Map<String, dynamic> body =
        response.body.isEmpty ? {} : jsonDecode(response.body);
    if (response.statusCode == 200) return (body, null);
    return (
      null,
      [401, 407, 408].contains(response.statusCode)
          ? 'Log in to have Drives write it for you'
          : (body['msg'] ?? "Drives couldn't write it just now").toString()
    );
  } catch (e) {
    developer.log('describeTrip(): ${e.toString()}', name: 'error');
    return (
      null,
      "Couldn't reach Drives - check your connection and try again"
    );
  }
}

/// The summary of following a published trip (DrivenLog) - then, for any
/// of its points of interest the user stopped at, the offer to rate them
/// A trip was saved on this phone or browser for the first time - counted
/// by the server, by club, as saved trips never reach it. Nothing about the
/// trip is sent, only whether AI assist planned it. Logged in or not.
Future<void> countTripSaved({bool ai = false}) async {
  try {
    await postWebData(
        uri: Uri.parse('$urlDrive/saved'),
        body: jsonEncode({'ai': ai}),
        secure: Setup().jwt.isNotEmpty);
  } catch (e) {
    developer.log('countTripSaved(): ${e.toString()}', name: 'error');
  }
}

Future<void> sendDriven(DrivenLog log) async {
  try {
    final http.Response response = await postWebData(
        uri: Uri.parse('$urlDrive/driven'), body: jsonEncode(log.summary()));
    if (response.statusCode != 200) return;
    List stopped = jsonDecode(response.body)['stopped_at'] ?? [];
    List<PointOfInterest> stops = [
      for (PointOfInterest poi in CurrentTripItem().pointsOfInterest)
        if (stopped.contains(poi.uuid)) poi
    ];
    BuildContext? context = NavigationService().key.currentContext;
    if (stops.isNotEmpty && context != null && context.mounted) {
      await rateStopsDialog(context: context, stops: stops);
    }
  } catch (e) {
    developer.log('sendDriven(): ${e.toString()}', name: 'error');
  }
}

/// A whole published trip - just as it was published, waypoints and all -
/// e.g. a group drive's. download counts it as downloaded.
Future<MyTripItem> getMyTrip(String tripUuid, {bool download = false}) async {
  try {
    final http.Response response = await http.get(
      Uri.parse('$urlDrive/$tripUuid${download ? '?download=true' : ''}'),
      headers: webHeader(secure: download && Setup().jwt.isNotEmpty),
    );
    if (response.statusCode == 200) {
      return MyTripItem.fromJson(jsonObject: jsonDecode(response.body))
        ..published = true
        ..publishedUri = tripUuid;
    }
    developer.log('getMyTrip(): ${response.statusCode}', name: 'error');
  } catch (e) {
    developer.log('getMyTrip(): ${e.toString()}', name: 'error');
  }
  return MyTripItem(title: '', subTitle: '');
}

Future<String> getSpeech(
    {String text = 'hello', String fileName = 'speech.mp3'}) async {
  final String directory = '${Setup().appDocumentDirectory}/sounds';
  File file = File('$directory/$fileName');

  final http.Response response = await http.post(
      Uri.parse('$urlTextToSpeech/send'),
      headers: webHeader(secure: false),
      body: jsonEncode(
          {'input': text, 'voice': Setup().maleVoice, 'file': fileName}));
  if ([200, 201].contains(response.statusCode)) {
    var bytes = response.bodyBytes;
    await file.writeAsBytes(bytes);
    return file.path;
  } else {
    return '';
  }
}

Future<String> getDocs() async {
  final response = await http.get(Uri.parse(urlDocs));

  if (response.statusCode == 200) {
    return response.body;
  }
  return 'error: ${response.statusCode}';
}

Future<bool> putIntroduced(Map<String, dynamic> invitee) async {
  final http.Response response = await http.post(
      Uri.parse('$urlIntroduced/put'),
      headers: webHeader(secure: true),
      body: jsonEncode(invitee));
  return [200, 201].contains(response.statusCode);
}

deleteWebImage(String url) async {
  final http.Response response = await http.post(Uri.parse(url),
      headers: webHeader(), body: jsonEncode('"id": "delete_image"'));
  if ([200, 201].contains(response.statusCode)) {}
}

/// Returns SizedBox containing Image.network
/// Implements a circularProgress indicator while loading
/// Implements a dialog to delete onDoubleTap using InkWell
/// "http://10.101.1.150:5001/v1/shop_item/images/0673901ecf1e761f8000b9ac02b722d7/6eec1ec3-2c5b-4d7e-9c3b-5a28d1016bd9.jpg"
Widget showWebImage(String imageUrl,
    {BuildContext? context,
    double width = 200,
    int index = -1,
    Function(int)? onDelete}) {
  return SizedBox(
    key: Key('swi$index'),
    width: width,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Image.network(
        imageUrl,
        loadingBuilder: (BuildContext context, Widget child,
            ImageChunkEvent? loadingProgress) {
          if (loadingProgress == null) {
            return child;
          }
          return Center(
            child: CircularProgressIndicator(
              value: loadingProgress.expectedTotalBytes != null
                  ? loadingProgress.cumulativeBytesLoaded /
                      (loadingProgress.expectedTotalBytes ?? 1)
                  : null,
            ),
          );
        },
        errorBuilder:
            (BuildContext context, Object exception, StackTrace? stackTrace) {
          return ImageMissing(width: width);
        },
      ),
    ),
  );
}

Future<File> downloadImage({String apiUrl = '', String targetFile = ''}) async {
  File file = File(targetFile);

  if (file.existsSync()) {
    return file;
  } else {
    try {
      Uri url = Uri.parse(apiUrl);
      http.Response request = await http.get(
        url,
      );
      if ([200, 201].contains(request.statusCode)) {
        var bytes = request.bodyBytes; //close();
        await file.writeAsBytes(bytes);
      }
    } catch (e) {
      debugPrint('Error writing to image file: ${e.toString}');
    }
  }
  return file;
}

bool canDelete(bool ok, String url, int index) {
  if (ok) {
    return true;
  } else {
    return false;
  }
}

Future<List<Group>> getManagedGroups() async {
  List<Group> groups = [];
  try {
    final http.Response response =
        await getWebData(uri: Uri.parse('$urlGroup/managed'), secure: true);
    if ([200, 201].contains(response.statusCode)) {
      var groupsData = jsonDecode(response.body);
      for (Map<String, dynamic> groupData in groupsData) {
        Group group = Group(
            id: groupData['id'],
            name: groupData['name'],
            userId: groupData['user_id']);
        List<GroupMember> members = [];
        for (Map<String, dynamic> memberData in groupData['members']) {
          GroupMember member = GroupMember(
              id: memberData['id'],
              // the user's id - blank for someone invited who hasn't
              // registered. Saving the group keeps only those sent with one
              userId: memberData['id'],
              groupId: groupData['id'],
              forename: memberData['forename'],
              surname: memberData['surname'],
              phone: memberData['phone'],
              email: memberData['email']);
          members.add(member);
        }
        group.setGroupMembers(members);
        groups.add(group);
      }
      return groups;
    } else {
      return [];
    }
  } catch (e) {
    debugPrint("Can't access data on the web");
    return [];
  }
}

Future<bool> serverListening() async {
  try {
    final http.Response response = await http
        .get(
          Uri.parse('$urlUser/test'),
        )
        .timeout(const Duration(seconds: 10));
    return (response.statusCode == 200);
  } catch (e) {
    developer.log(
        'WebHelper serverListening() Error checking for server: ${e.toString()}',
        name: 'error');
    return false;
  }
}

Future<bool> apiListening() async {
  try {
    final http.Response response = await http
        .get(
          Uri.parse('$urlUser/test'),
        )
        .timeout(const Duration(seconds: 10));
    return (response.statusCode == 200);
  } catch (e) {
    debugPrint('Error checking for server: ${e.toString()}');
    return false;
  }
}

Future<String> getStyle({required String url}) async {
  try {
    final http.Response response =
        await http.get(Uri.parse(url)).timeout(const Duration(seconds: 20));
    return response.body;
  } catch (e) {
    debugPrint('Error ${e.toString()}');
    return 'Error ${e.toString()}';
  }
}

Future<List<Group>> getMyGroups() async {
  try {
    final http.Response response = await getWebData(
        uri: Uri.parse('$urlGroup/mine'), secure: true, timeout: 5);
    if (response.statusCode == 200) {
      var groups = jsonDecode(response.body);
      return [
        for (Map<String, dynamic> groupData in groups)
          Group.fromMyGroupsMap(groupData)
      ];
    } else {
      return [];
    }
  } catch (e) {
    return [];
  }
}

Future<Map<String, dynamic>> updateGroups(
    {required List<Group> groups, required GroupAction action}) async {
  List<Map<String, dynamic>> groupsMaps = [];
  for (int i = 0; i < groups.length; i++) {
    groupsMaps.add(groups[i].toMap());
  }
  final http.Response response = await postWebData(
      uri: Uri.parse('$urlGroup/${action.name}'),
      body: jsonEncode(groupsMaps),
      secure: true,
      timeout: 5);
  if ([200, 201].contains(response.statusCode)) {
    return {'msg': 'OK'};
  }
  return {'msg': 'error'};
}

/// The user's conversations - null when the server couldn't be reached, so
/// Messages can say so rather than show none
Future<List<MailItem>?> getMessagesByGroup() async {
  List<MailItem> mailItems = [];
  try {
    final http.Response response = await getWebData(
        uri: Uri.parse('$urlMessage/all_messages'), secure: true);
    if ([200, 201].contains(response.statusCode)) {
      var groups = jsonDecode(response.body);
      for (Map<String, dynamic> groupData in groups) {
        mailItems.add(MailItem.fromMap(groupData));
      }
      return mailItems;
    } else {
      developer.log(
          'getMessagesByGroup(): ${response.statusCode} ${response.body}',
          name: 'error');
      return null;
    }
  } catch (e) {
    debugPrint("Can't access message data on the web ${e.toString()}");
    return null;
  }
}

Future<List<Message>> getGroupMessages(String groupId) async {
  try {
    final http.Response response = await getWebData(
        uri: Uri.parse('$urlMessage/group/$groupId'), secure: true);
    if ([200, 201].contains(response.statusCode)) {
      var messages = jsonDecode(response.body);
      return [
        for (Map<String, dynamic> messageData in messages)
          Message.fromMap(
            messageData,
          )
      ];
    } else {
      return [];
    }
  } catch (e) {
    developer.log(
        'Error WebHelper getGroupMessages() retuning NO data from api',
        name: 'error');
    return [];
  }
}

Future<List<Message>> getUserMessages(String userId) async {
  try {
    final http.Response response = await getWebData(
        uri: Uri.parse('$urlMessage/user/$userId'), secure: true);
    if ([200, 201].contains(response.statusCode)) {
      var messages = jsonDecode(response.body);
      List<Message> messageList = [];
      for (Map<String, dynamic> messageData in messages) {
        messageList.add(
          Message.fromMap(
            messageData,
          ),
        );
      }
      return messageList;
    } else {
      return [];
    }
  } catch (e) {
    developer.log(
        'Error WebHelper getUserMessages() retuning NO data from api ${e.toString()}',
        name: 'error');
    return [];
  }
}

/// getHomeItems gets a list of home articles for the home screen
/// The scope parameter isn't yet implemented, but is to allow
/// some selection of who sees what on the home page
/// This has been removed since the json version of homeItems was implemented

dynamic getGeoJson(
    {Map<String, dynamic> boundingBox = const {},
    List exclude = const [],
    double zoom = 14}) async {
  Map<String, dynamic> data = {
    "exclude": exclude,
    "zoom": zoom,
    "b_box": boundingBox
  };

  Uri uri = Uri.parse('$urlDrive/great_drives');
  http.Response response = await postWebData(uri: uri, body: jsonEncode(data));
  if ([200, 201].contains(response.statusCode)) {
    return response.body;
  }
  return {};
}

dynamic getGoodRoadsGeoJson(
    {Map<String, dynamic> boundingBox = const {},
    List exclude = const [],
    double zoom = 14}) async {
  Map<String, dynamic> data = {
    "exclude": exclude,
    "zoom": zoom,
    "b_box": boundingBox,
    "color": Setup().goodRouteColourHex()
  };

  Uri uri = Uri.parse('$urlDrive/good_roads');
  http.Response response = await postWebData(uri: uri, body: jsonEncode(data));
  if ([200, 201].contains(response.statusCode)) {
    return response.body;
  }
  return {};
}

dynamic getPointsOfInterestGeoJson(
    {Map<String, dynamic> boundingBox = const {},
    List exclude = const [],
    double zoom = 14,
    String driveId = '',
    List types = const []}) async {
  Map<String, dynamic> data = {
    "exclude": exclude,
    "zoom": zoom,
    "b_box": boundingBox,
    "types": types,
    "drive_id": driveId
  };

  Uri uri = Uri.parse('$urlDrive/points_of_interest');
  http.Response response = await postWebData(uri: uri, body: jsonEncode(data));
  if ([200, 201].contains(response.statusCode)) {
    return response.body;
  }
  return {};
}

Future<List<Map<String, dynamic>>> getMarkdownItems(
    {required String type}) async {
  String url = type == 'home' ? urlHomeItem : urlShopItem;
  http.Response response =
      await getWebData(uri: Uri.parse('$url/get'), secure: true);
  if (response.statusCode == 200) {
    try {
      List<dynamic> items = jsonDecode(response.body);
      List<Map<String, dynamic>> mapList =
          List<Map<String, dynamic>>.from(items);
      return mapList;
    } catch (e) {
      debugPrint('Error processing summaries: ${e.toString()}');
    }
  }
  return [];
}

Future<bool> deleteMarkdownItem(type, uri) async {
  String markdownUri =
      type == 'home' ? '$urlHomeItem/delete' : '$urlShopItem/delete';
  // The request was built and thrown away, so delete never sent anything
  var request = http.MultipartRequest('POST', Uri.parse(markdownUri));
  try {
    request.headers['Authorization'] = 'Bearer ${Setup().jwt}';
    request.fields['uri'] = uri;
    http.StreamedResponse response =
        await request.send().timeout(const Duration(seconds: 30));
    if ([200, 201].contains(response.statusCode)) {
      return true;
    }
  } catch (e) {
    if (e is TimeoutException) {
      debugPrint('Request timed out');
    } else {
      debugPrint('Error posting $type markdown to api: ${e.toString()}');
    }
  }

  return false;
}

Future<String> postMarkdownItem(
    String uri, String type, Map<String, dynamic> mapItem) async {
  // A new item or an edited one - publish saves either
  String markdownUri =
      type == 'home' ? '$urlHomeItem/publish' : '$urlShopItem/publish';
  var request = http.MultipartRequest('POST', Uri.parse(markdownUri));

  try {
    request.headers['Authorization'] = 'Bearer ${Setup().jwt}';
    request.fields['data'] = jsonEncode(mapItem);
    if (mapItem['images']!.isNotEmpty) {
      for (int i = 0; i < mapItem['images']!.length; i++) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'files',
            MarkdownService().imageRepository.getBytes(
                  key: mapItem['images']![i]['key'],
                ),
            filename: mapItem['images']![i]['url'],
          ),
        );
      }
    }
    http.StreamedResponse response =
        await request.send().timeout(const Duration(seconds: 30));
    if ([200, 201].contains(response.statusCode)) return 'OK';
    // the server's reason, as it sent it
    String reason = '';
    try {
      reason = jsonDecode(await response.stream.bytesToString())['msg'] ?? '';
    } catch (_) {}
    return reason.isNotEmpty
        ? reason
        : 'Not published - the server said ${response.statusCode}';
  } catch (e) {
    if (e is TimeoutException) {
      developer.log('Request timed out', name: 'error');
    } else {
      developer.log('Error posting article: ${e.toString()}', name: 'error');
    }
    return 'error posting $type markdown: ${e.toString()}';
  }
}

/// The order of the shop's items, first to last, as its admin has dragged
/// them. True when the server kept it.
Future<bool> postShopOrder(List<String> ids) async {
  try {
    http.Response response = await postWebData(
        uri: Uri.parse('$urlShopItem/order'),
        body: jsonEncode({'ids': ids}),
        secure: true);
    return [200, 201].contains(response.statusCode);
  } catch (e) {
    developer.log('Error posting the shop order: ${e.toString()}',
        name: 'error');
    return false;
  }
}

Future<List<EventInvitation>> getInvitationsByUser({int state = 0}) async {
  try {
    final http.Response response = await getWebData(
        uri: Uri.parse('$urlGroupDriveInvitation/user/$state'), secure: true);

    if ([200, 201].contains(response.statusCode)) {
      var invitations = jsonDecode(response.body);
      return [
        for (Map<String, dynamic> invitation in invitations)
          EventInvitation.fromByUserMap(invitation)
      ];
    }
  } catch (e) {}
  return [];
}

Future<bool> respondToInvitations(
    {required Map<String, dynamic> responses}) async {
  final http.Response response = await postWebData(
      uri: Uri.parse('$urlGroupDriveInvitation/respond'),
      body: jsonEncode(responses),
      secure: true);
  if ([200, 201].contains(response.statusCode)) {
    return true;
  } else {
    return false;
  }
}

Future<int> inviteWebUser({required String body}) async {
  var uri = Uri.parse('$urlUser/apk_request');
  http.Response response =
      await postWebData(uri: uri, body: body, secure: true);
  return response.statusCode;
}

Future<List<GroupDriveByGroup>> getMembersByGroup() async {
  try {
    final http.Response response = await getWebData(
        uri: Uri.parse('$urlGroupDrive/group'), secure: true, timeout: 3);
    if ([200, 201].contains(response.statusCode)) {
      var drivers = jsonDecode(response.body);
      List<GroupDriveByGroup> drives = [];
      for (Map<String, dynamic> driver in drivers) {
        drives.add(GroupDriveByGroup.fromMap(map: driver));
      }
      return drives;
    }
  } catch (e) {
    debugPrint("Can't access data on the web: ${e.toString()}");
  }
  return [];
}

Future<List<GroupEvent>> getMembersByDrive({DateTime? startDate}) async {
  try {
    startDate = startDate ?? DateTime.now();
    final http.Response response = await getWebData(
        uri: Uri.parse(
            '$urlGroupDrive/my_drives/${dateFormatSQL.format(startDate)}'),
        secure: true,
        timeout: 3);
    if ([200, 201].contains(response.statusCode)) {
      var drivers = jsonDecode(response.body);
      List<GroupEvent> drives = [];
      for (Map<String, dynamic> driver in drivers) {
        drives.add(GroupEvent.fromMap(map: driver));
      }
      return drives;
    } else {
      return [];
    }
  } catch (e) {
    debugPrint("Can't access data on the web: ${e.toString()}");
    return [];
  }
}

Future<String> postGroupDrive(
    {required Map<String, dynamic> invitations}) async {
  final http.Response response = await postWebData(
      uri: Uri.parse('$urlGroupDrive/add'),
      body: jsonEncode(invitations),
      secure: true);
  if ([200, 201].contains(response.statusCode)) {
    return response.body;
  }
  return '';
}

Future<List<Follower>> getDrivers(
    {required String groupDriveId, int accepted = 2}) async {
  List<Follower> followers = [];
  final http.Response response = await getWebData(
      uri: Uri.parse(
          '$urlGroupDriveInvitation/$groupDriveId/${accepted.toString()}'),
      secure: true);
  if (response.statusCode == 201) {
    var followersMap = jsonDecode(response.body);

    for (Map<String, dynamic> followerMap in followersMap) {
      followers.add(Follower.fromParticipantMap(map: followerMap));
    }
    return followers;
  } else {
    return [];
  }
}

Future<GroupMember> getUserByEmail(String email) async {
  try {
    final http.Response response = await postWebData(
        uri: Uri.parse('$urlUser/get_user_by_email'),
        body: jsonEncode({"email": email}));

    if (response.statusCode == 200) {
      return GroupMember.fromUserMap(jsonDecode(response.body));
    } else {
      return GroupMember(forename: 'Not', surname: 'Registered', email: email);
    }
  } catch (e) {
    debugPrint("Can't access data on the web: ${e.toString()}");
    return GroupMember(forename: 'Not', surname: 'Registered', email: email);
  }
}

/// Whether this email is [registered]. If it isn't, [beta] says it was
/// confirmed on the website's Join the beta page, so registering needs no
/// emailed code. null when the server couldn't be asked - that isn't the same
/// as not registered.
Future<({bool registered, bool beta})?> checkEmail(
    {required String email}) async {
  try {
    final http.Response response = await getWebData(
        uri: Uri.parse('$urlUser/check/${email.toLowerCase()}'), secure: false);
    if (response.statusCode == 200) return (registered: true, beta: false);
    if (response.statusCode != 404) return null;
    return (registered: false, beta: jsonDecode(response.body)['beta'] == true);
  } catch (e) {
    debugPrint('Error ${e.toString()}');
    return null;
  }
}
