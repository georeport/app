import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/generated/app_localizations.dart';
import '../connections/connection_manager.dart';
import '../language/app_language.dart';
import '../router.dart';
import 'issue_timer.dart';
import 'timer_notification.dart';
import 'timers_notifier.dart';

/// The strings for notifications posted outside any widget tree, in the
/// chosen language or the one the app takes from the device.
AppLocalizations _l10n(AppLanguage language) => lookupAppLocalizations(
  language.locale ??
      basicLocaleListResolution(
        PlatformDispatcher.instance.locales,
        AppLocalizations.supportedLocales,
      ),
);

final timerNotificationsProvider = Provider<TimerNotifications>((ref) {
  final l10n = _l10n(ref.watch(appLanguageProvider));
  return TimerNotifications(
    pauseLabel: l10n.timerPauseTooltip,
    logLabel: l10n.timeLogButton,
    channelName: l10n.timerNotificationChannelName,
    channelDescription: l10n.timerNotificationChannelDescription,
  );
});

/// Acts on a tap on the running timer's notification. The notification only
/// carries the issue number, so the running timer decides which connection it
/// meant: its issue opens only while that connection is the active one.
@visibleForTesting
Future<void> handleTimerAction(
  Ref ref,
  TimerNotificationAction action,
  int issueId,
  void Function(String path) open,
) async {
  final timers = await ref.read(timersProvider.future);
  final running = timers
      .where((timer) => timer.isRunning && timer.issueId == issueId)
      .firstOrNull;
  if (action == TimerNotificationAction.pause) {
    if (running != null) {
      await ref
          .read(timersProvider.notifier)
          .pause(running.connectionId, issueId);
    }
    return;
  }
  // The tap can be what launched the app, before the session is back.
  final session = await ref.read(connectionManagerProvider.future);
  final activeId = session.active?.connection.id;
  if (running == null || activeId == null || !running.belongsTo(activeId)) {
    return;
  }
  open(
    action == TimerNotificationAction.log
        ? '/issues/$issueId?log=1'
        : '/issues/$issueId',
  );
}

/// Whether this start of the app asked for the notification permission. Apart
/// from the sync, which starts over when the language changes: that must not
/// ask again.
final _permissionAskedProvider = Provider<_Asked>((ref) => _Asked());

class _Asked {
  bool value = false;
}

/// Mirrors the timer state into the ongoing notification: shown while a
/// timer runs (also right after a restart that restored one), cleared when
/// nothing runs. Kept alive by the app root, like the share intake.
final timerNotificationSyncProvider = Provider<void>((ref) {
  final notifications = ref.watch(timerNotificationsProvider);
  final permissionAsked = ref.watch(_permissionAskedProvider);
  (String?, int, DateTime?)? shown;

  Future<void> sync(List<IssueTimer> timers) async {
    final running = timers.where((timer) => timer.isRunning).firstOrNull;
    final runningSince = running?.runningSince;
    if (running == null || runningSince == null) {
      shown = null;
      await notifications.clear();
      return;
    }
    // The restore path and the first listener emission overlap; identical
    // content is posted once.
    if (shown == (running.connectionId, running.issueId, runningSince)) {
      return;
    }
    shown = (running.connectionId, running.issueId, runningSince);
    await notifications.init((action, issueId) {
      unawaited(
        handleTimerAction(ref, action, issueId, (path) => router.push(path)),
      );
    });
    if (!permissionAsked.value) {
      permissionAsked.value = true;
      // Asked when the first timer starts, per the lazy-permission rule;
      // the system prompts at most once, and a denial stays silent.
      await notifications.requestPermission();
    }
    // The chronometer anchors to runningSince, so elapsed time shown by
    // the system stays exact across pauses and resumes.
    await notifications.showRunning(
      issueId: running.issueId,
      subject: running.subject,
      runningSince: runningSince.subtract(running.accumulated),
    );
  }

  ref.listen(timersProvider, (previous, next) {
    final timers = next.value;
    if (timers != null) {
      sync(timers);
    }
  });
  // The restore path: a timer that survived a restart gets its reminder
  // back without any state change happening.
  ref.read(timersProvider.future).then(sync).ignore();
});
