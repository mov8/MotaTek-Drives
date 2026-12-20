# Drives app (Flutter)

## Drives is one project in three parts

Each part is its own git repo. A change to one can break another, so before
changing anything listed under "Links between the parts", check the other
parts and say what else needs to change - or change it too.

| Part | Where | Live |
|---|---|---|
| Website (Hugo) | `C:\Users\james\Projects\Hugo\Drives` | https://motatek.com |
| App (Flutter: Android, iOS, web) | `C:\Users\james\Projects\Drives\mobile app\drives` | web build at https://drives.motatek.com/static/web/ |
| API (Flask, MariaDB, Docker) | WSL Ubuntu `/home/james/Python-3.10.0/Drives` (from Windows `\\wsl.localhost\Ubuntu\home\james\Python-3.10.0\Drives`) | https://drives.motatek.com/v1/... on a DigitalOcean droplet behind nginx |

James may have Claude sessions open on more than one part at once. When you
change files in another part, list them in your reply, and don't commit in a
repo you weren't asked to commit in.

### Links between the parts

- **Website -> app**: the menu's "Plan a drive" (website `config.toml`) opens
  `https://drives.motatek.com/static/web/#/explore`. The app's routes are in
  its `lib/main.dart`: `/home`, `/map` (Published), `/explore`, `/myTrips`,
  `/shop`, `/messages`, `/login`, `/transfer`.
- **App -> website**: the help button on each main page of the app
  (`lib/classes/help_button.dart`) opens `https://motatek.com/docs/<page>/`
  (`urlDocs` in `lib/constants.dart`) for `home`, `great_drives`, `my_trip`,
  `my_drives`, `shop` and `messages` - the website's `content/docs/<page>.md`.
  Renaming one of those pages, or leaving it `draft: true`, breaks that help
  button.
- **The website inside the app**: help and "Website" open it without leaving
  Drives (`openWebsite()` in `lib/services/website.dart`): a panel with an
  iframe on the web, a browser view on a phone, adding `?app=drives`. The
  website's `static/js/in-app.js` then hides what's marked
  `data-opens="drives"`. Installed apps keep the `/docs/<page>/` and
  `/docs/app-help.json` addresses, so if those move the old ones must still
  work. Another MotaTek product may share the website: keep this per app.
  `--dart-define=DRIVES_WEBSITE=http://localhost:1313/` tries website changes
  from `hugo server`.
- **App -> API**: `urlBase` in the app's `lib/constants.dart` comes from
  `--dart-define=DRIVES_API=...` (default: a local WiFi address). The `url...`
  constants there match the API's blueprints, registered in `api/v1/__init__.py`.
  The app's `lib/services/web_helper.dart` mostly treats only 200/201 as
  success - e.g. `/v1/shop_item/get` and `/v1/home_item/get` answer 204 when
  nothing is published, which the app shows as an empty page. Changing an
  endpoint's path, status codes or JSON means changing the app too.
- **Website -> API**: the Contact and Feedback forms post JSON (`email`,
  `message`, `honey_bot`) to `/v1/user/contact_us/` and `/v1/user/feedback`.
  The API accepts them only from the origins in `WEBSITE` (`api/v1/user.py`).
  The website's `params.apiUrl` (`config.toml`) says where the API is.
- **Droplet**: nginx serves `/static/` from `/root/app/static` - the Flutter
  web build (`static/web`), map tiles (`static/tiles`) and uploaded images.
  The API sends email through the mailer on motatek.com (`api/utilities.py`).

## This repo

- One codebase for Android, iOS and the web. `kIsWeb` picks web-only
  behaviour; the web version has its own shell (`_webShell` in `lib/main.dart`:
  WebAppBar and SideDrawer) instead of the app bar and BottomNav.
- Navigation is go_router's `StatefulShellRoute.indexedStack`
  (`lib/main.dart`), so each branch's page stays alive once visited. Change
  page with `goBranch` (see `BottomNav.selectPage` and `_webSelect`), never by
  `context.push`-ing a branch's route.
- The map is one `MapLibreMap`, built by `MapService().loadStyle()`
  (`lib/services/maplibre_service.dart`) with a GlobalKey and shown by both
  Published and Explore (`lib/routes/create_trip.dart`).
- `maplibre_gl` and `maplibre_gl_web` are patched local copies in `packages/`.
  Read their `DRIVES_PATCH.md` before upgrading either.
- Pages and widgets are driven through controllers held on `MapService()`
  (e.g. `shopController`, `sideDrawerController`).
- API calls are in `lib/services/web_helper.dart`, and their URLs in
  `lib/constants.dart`.
- After changing a Hive model, regenerate its adapter:
  `dart run build_runner build --delete-conflicting-outputs`.

## Running and testing

- `flutter run -d chrome --dart-define=DRIVES_API=https://drives.motatek.com/`
  (or a local API's address). Leaving out `DRIVES_API` uses the local WiFi
  address in `lib/constants.dart`.
- `flutter analyze` and `flutter test`.
- Release builds skip debug-mode checks, so an error ignored in debug can be a
  blank screen in release. Fix what debug reports.
- Building and deploying the web version: "UPDATING THE WEB VERSION ON THE
  DROPLET" in `Instructions.txt`.
