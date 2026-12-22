import 'package:shared_preferences/shared_preferences.dart';

/// Recuerda si la tarjeta «Completar tu historia» debe verse.
class CompleteStoryPromptStore {
  static const snoozeKey = 'complete_story_snooze_until';
  static const doneKey = 'complete_story_done';
  static const snooze = Duration(days: 7);

  Future<bool> shouldShow({DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(doneKey) == true) return false;
    final until = prefs.getInt(snoozeKey);
    if (until == null) return true;
    final clock = now ?? DateTime.now();
    return clock.millisecondsSinceEpoch >= until;
  }

  Future<void> snoozeForSevenDays({DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    final clock = now ?? DateTime.now();
    await prefs.setInt(
      snoozeKey,
      clock.add(snooze).millisecondsSinceEpoch,
    );
  }

  Future<void> markDone() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(doneKey, true);
  }
}
