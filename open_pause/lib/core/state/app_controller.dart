import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:image_picker/image_picker.dart';

import '../platform/pause_platform_service.dart';

/// Opens the system gallery and returns the path of a picture, or null if the user backed out.
typedef PhotoPicker = Future<String?> Function();

/// Gallery picker used by the app; tests pass their own so the real plugin is never called.
Future<String?> pickPhotoFromGallery() async {
  final f = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: 1440,
    maxHeight: 2560,
    imageQuality: 85,
  );
  return f?.path;
}

/// Gallery picker for a hobby's picture: a small one is plenty for a round badge.
Future<String?> pickHobbyPhotoFromGallery() async {
  final f = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: 512,
    maxHeight: 512,
    imageQuality: 85,
  );
  return f?.path;
}

/// Limits, kept in step with MAX_CONTACTS and MAX_HOBBIES in Storage.kt.
const maxFavContacts = 6;
const maxHobbies = 12;

/// Single source of truth for UI state. Talks only to [PausePlatformService].
class AppController extends ChangeNotifier {
  /// [pollPendingPause] defaults to "only on iOS", where the Shortcuts App Intent queues pauses.
  AppController(
    this._platform, {
    bool? pollPendingPause,
    PhotoPicker? photoPicker,
    PhotoPicker? hobbyPhotoPicker,
  }) : _pollPendingPause =
           pollPendingPause ?? defaultTargetPlatform == TargetPlatform.iOS,
       photoPicker = photoPicker ?? pickPhotoFromGallery,
       hobbyPhotoPicker = hobbyPhotoPicker ?? pickHobbyPhotoFromGallery;

  final PausePlatformService _platform;
  final PhotoPicker photoPicker;

  /// Smaller pictures for hobby badges.
  final PhotoPicker hobbyPhotoPicker;
  final bool _pollPendingPause;

  /// iOS: a pause waiting to be shown full-screen over the app. Null otherwise.
  PauseRequest? pendingPause;

  /// Asks the native side whether the App Intent queued a pause. Cheap; call on start and resume.
  Future<void> checkPendingPause() async {
    if (!_pollPendingPause || pendingPause != null) return;
    try {
      final p = await _platform.getPendingPause();
      if (p != null) {
        pendingPause = p;
        notifyListeners();
      }
    } on PlatformException catch (e) {
      error = e.message;
    }
  }

  Future<void> finishPause({required bool continued, String? reason}) async {
    final p = pendingPause;
    if (p == null) return;
    pendingPause = null;
    notifyListeners();
    try {
      await _platform.completePause(
        pkg: p.pkg,
        outcome: continued ? 'continued' : 'wentBack',
        reason: reason,
      );
    } on PlatformException catch (e) {
      error = e.message;
    }
    await refresh();
  }

  /// iOS: open Apple's Screen Time picker, then refresh the selected count.
  Future<void> pickScreenTimeApps() async {
    try {
      await _platform.pickApps();
    } on PlatformException catch (e) {
      error = e.message;
    }
    await refresh();
  }

  PermissionStatus? permissions;
  PauseConfig? config;
  TodayStats stats = const TodayStats(shown: 0, continued: 0, wentBack: 0);
  List<InstalledApp> apps = const [];
  bool protectionRunning = false;
  bool loadingApps = false;
  String? error;

  /// Once per app launch: the battery reminder has been shown (setup or home), so do not nag again.
  bool batteryPrompted = false;

  /// Once per app launch: the "choose your apps" screen has been opened automatically.
  bool appsPrompted = false;

  Future<void> init() async {
    await refresh();
    await loadApps();
    await checkPendingPause();
  }

  /// Re-reads everything cheap. Call on app resume (the user may have just changed a permission).
  Future<void> refresh() async {
    try {
      permissions = await _platform.getPermissionStatus();
      config = await _platform.getConfig();
      protectionRunning = await _platform.isProtectionRunning();
      stats = await _platform.getTodayStats();

      // If the OS revoked a permission while protection was on, turn it off honestly.
      if (protectionRunning && !(permissions?.requiredGranted ?? false)) {
        await _platform.stopProtection();
        protectionRunning = false;
        error = 'Protection was turned off because a permission was removed.';
      }
    } on PlatformException catch (e) {
      error = e.message;
    }
    notifyListeners();
  }

  Future<void> loadApps() async {
    loadingApps = true;
    notifyListeners();
    try {
      apps = await _platform.getInstalledApps();
    } on PlatformException catch (e) {
      error = e.message;
    }
    loadingApps = false;
    notifyListeners();
  }

  Future<void> toggleApp(String pkg, bool on) async {
    final next = {...?config?.monitored};
    on ? next.add(pkg) : next.remove(pkg);
    config = await _platform.saveConfig(monitored: next);
    notifyListeners();
  }

  Future<void> setPauseSeconds(int s) async {
    config = await _platform.saveConfig(pauseSeconds: s);
    notifyListeners();
  }

  Future<void> setAlternativeText(String text) async {
    config = await _platform.saveConfig(alternativeText: text);
    notifyListeners();
  }

  // ---- quotes, people and hobbies (shown by the Quote, Call and Hobby styles) ----

  Future<void> setCustomQuotes(List<String> quotes) async {
    config = await _platform.saveConfig(customQuotes: quotes);
    notifyListeners();
  }

  /// Adds one of the user's own quotes (newest first). Ignores blanks and duplicates.
  Future<void> addQuote(String text) async {
    final q = text.trim();
    final now = [...?config?.customQuotes];
    if (q.isEmpty || now.contains(q)) return;
    await setCustomQuotes([q, ...now]);
  }

  Future<void> removeQuote(String text) async =>
      setCustomQuotes([...?config?.customQuotes]..remove(text));

  Future<void> setQuoteMode(String mode) async {
    config = await _platform.saveConfig(quoteMode: mode);
    notifyListeners();
  }

  /// Opens the system contact picker and saves the chosen person. Returns false if nothing
  /// was added (cancelled, already saved, picker unsupported or the list is full).
  Future<bool> addContactFromPicker() async {
    final now = [...?config?.favContacts];
    if (now.length >= maxFavContacts) return false;
    final c = await _platform.pickContact();
    if (c == null) return false;
    if (now.any((o) => _sameNumber(o.number, c.number))) return false;
    config = await _platform.saveConfig(favContacts: [...now, c]);
    notifyListeners();
    return true;
  }

  Future<void> removeContact(FavContact c) async {
    config = await _platform.saveConfig(
      favContacts: [...?config?.favContacts]..remove(c),
    );
    notifyListeners();
  }

  Future<void> setHobbies(List<Hobby> hobbies) async {
    config = await _platform.saveConfig(hobbies: hobbies);
    notifyListeners();
  }

  int _hobbyIndex(List<Hobby> l, String name) =>
      l.indexWhere((h) => h.name.toLowerCase() == name.trim().toLowerCase());

  /// Switches a ready-made hobby on or off (a hobby with a photo of its own goes with it).
  Future<void> toggleHobby(String name) async {
    final now = [...?config?.hobbies];
    final i = _hobbyIndex(now, name);
    if (i >= 0) {
      now.removeAt(i);
    } else if (now.length < maxHobbies) {
      now.add(Hobby(name.trim()));
    }
    await setHobbies(now);
  }

  /// Adds a hobby; false when it is blank, already there, or the list is full.
  Future<bool> addHobby(String name, {String image = ''}) async {
    final n = name.trim();
    final now = [...?config?.hobbies];
    if (n.isEmpty || now.length >= maxHobbies || _hobbyIndex(now, n) >= 0) {
      return false;
    }
    await setHobbies([...now, Hobby(n, image)]);
    return true;
  }

  /// Renames a hobby and/or changes its picture ([image] '' removes it). False if the new name
  /// is blank or already used by another hobby.
  Future<bool> editHobby(Hobby old, {String? name, String? image}) async {
    final now = [...?config?.hobbies];
    final i = now.indexOf(old);
    if (i < 0) return false;
    final n = (name ?? old.name).trim();
    final clash = _hobbyIndex(now, n);
    if (n.isEmpty || (clash >= 0 && clash != i)) return false;
    now[i] = Hobby(n, image ?? old.image);
    await setHobbies(now);
    return true;
  }

  Future<void> removeHobby(Hobby h) async =>
      setHobbies([...?config?.hobbies]..remove(h));

  /// Lets the user pick a picture for a hobby and stores a private copy; null if they backed out.
  Future<String?> pickHobbyImage() async {
    final path = await hobbyPhotoPicker();
    if (path == null) return null;
    return _platform.saveHobbyImage(path);
  }

  Future<void> setPauseStyle(String style) async {
    config = await _platform.saveConfig(pauseStyle: style);
    notifyListeners();
  }

  /// Pick the styles to rotate through. At least one stays selected.
  Future<void> setPauseStyles(List<String> styles) async {
    if (styles.isEmpty) return;
    config = await _platform.saveConfig(pauseStyles: styles);
    notifyListeners();
  }

  /// Adds or removes one style; the last remaining style cannot be removed.
  Future<void> toggleStyle(String id) async {
    final now = [...?config?.pauseStyles];
    if (now.contains(id)) {
      if (now.length == 1) return;
      now.remove(id);
    } else {
      now.add(id);
    }
    await setPauseStyles(now);
  }

  Future<void> setAccent(int argb) async {
    config = await _platform.saveConfig(accentColor: argb);
    notifyListeners();
  }

  Future<void> setPauseBackground(String bg) async {
    config = await _platform.saveConfig(pauseBackground: bg);
    notifyListeners();
  }

  Future<void> setThemeMode(String mode) async {
    config = await _platform.saveConfig(themeMode: mode);
    notifyListeners();
  }

  Future<void> setPauseLayout(String layout) async {
    config = await _platform.saveConfig(pauseLayout: layout);
    notifyListeners();
  }

  Future<void> setImageDim(int percent) async {
    config = await _platform.saveConfig(imageDim: percent);
    notifyListeners();
  }

  Future<void> setImageBlur(bool on) async {
    config = await _platform.saveConfig(imageBlur: on);
    notifyListeners();
  }

  /// Saves how the photo sits on the pause screen (set in the full-screen photo editor).
  Future<void> setImageFraming({
    required String fit,
    required int zoom,
    required int x,
    required int y,
  }) async {
    config = await _platform.saveConfig(
      imageFit: fit,
      imageZoom: zoom,
      imageX: x,
      imageY: y,
    );
    notifyListeners();
  }

  Future<void> setShowStats(bool on) async {
    config = await _platform.saveConfig(showStats: on);
    notifyListeners();
  }

  /// Opens the gallery through [photoPicker], then keeps the chosen picture as the background.
  Future<void> choosePhoto() async {
    final path = await photoPicker();
    if (path == null) return;
    await setBackgroundImage(path);
  }

  Future<void> setBackgroundImage(String path) async {
    try {
      config = await _platform.setBackgroundImage(path);
    } on PlatformException catch (e) {
      error = e.message;
    }
    notifyListeners();
  }

  Future<void> clearBackgroundImage() async {
    try {
      config = await _platform.clearBackgroundImage();
    } on PlatformException catch (e) {
      error = e.message;
    }
    notifyListeners();
  }

  Future<void> setBreathPace(String pace) async {
    config = await _platform.saveConfig(breathPace: pace);
    notifyListeners();
  }

  Future<void> setHaptics(bool on) async {
    config = await _platform.saveConfig(haptics: on);
    notifyListeners();
  }

  Future<void> setReduceMotion(bool on) async {
    config = await _platform.saveConfig(reduceMotion: on);
    notifyListeners();
  }

  Future<void> setGraceSeconds(int s) async {
    config = await _platform.saveConfig(graceSeconds: s);
    notifyListeners();
  }

  Future<void> setProtection(bool on) async {
    error = null;
    try {
      if (on) {
        await _platform.startProtection();
      } else {
        await _platform.stopProtection();
      }
    } on PlatformException catch (e) {
      error = e.message;
    }
    await refresh();
  }

  Future<void> clearData() async {
    await _platform.clearData();
    await refresh();
  }

  PermissionsActions get actions => PermissionsActions(_platform);
}

class PermissionsActions {
  PermissionsActions(this._p);
  final PausePlatformService _p;
  Future<void> usage() => _p.openUsageAccessSettings();
  Future<void> overlay() => _p.openOverlaySettings();
  Future<void> battery() => _p.openBatterySettings();
  Future<void> notifications() => _p.requestNotifications();
  Future<void> appInfo() => _p.openAppInfo();
}

/// The same phone number written two ways ("+971 50 123 4567" and "050 123 4567") is one person:
/// compare digits, ignoring leading zeros, letting one be the tail of the other (7+ digits).
bool _sameNumber(String a, String b) {
  String digits(String s) =>
      s.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^0+'), '');
  final x = digits(a), y = digits(b);
  if (x.isEmpty || y.isEmpty) return false;
  if (x == y) return true;
  final short = x.length < y.length ? x : y;
  final long = x.length < y.length ? y : x;
  return short.length >= 7 && long.endsWith(short);
}
