import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../settings/location_permission.dart';
import 'step_frame.dart';

/// Says what the location is for before the system asks. The answer is given
/// there: Apple wants one button here that leads to the system's question, and
/// neither "Allow" nor a way around it. The app works without the permission,
/// and the settings offer it again.
class LocationStep extends ConsumerStatefulWidget {
  const LocationStep({required this.onDone, super.key});

  final VoidCallback onDone;

  @override
  ConsumerState<LocationStep> createState() => _LocationStepState();
}

class _LocationStepState extends ConsumerState<LocationStep> {
  var _asking = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Android can cancel the question without an answer, and the request then
    // never completes. Back in the app, the button has to work again.
    _lifecycle = AppLifecycleListener(
      onResume: () => setState(() => _asking = false),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    setState(() => _asking = true);
    try {
      await ref.read(locationPermissionServiceProvider).request();
    } on Exception {
      // Nothing is lost: the settings show the state and offer it again.
    }
    if (!mounted) {
      return;
    }
    ref.invalidate(locationPermissionProvider);
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return StepFrame(
      title: l10n.locationStepTitle,
      actions: [
        FilledButton(
          onPressed: _asking ? null : _continue,
          child: Text(l10n.locationStepContinue),
        ),
      ],
      children: [
        Text(l10n.locationStepBody),
        const SizedBox(height: 16),
        Text(l10n.locationStepNote),
      ],
    );
  }
}
