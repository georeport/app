import 'package:material_ui/material_ui.dart';

/// Shows messages at the bottom of a step instead of the screen, where they
/// would cover "Back" and "Next".
class StepMessages extends StatelessWidget {
  const StepMessages({
    required this.messengerKey,
    required this.child,
    super.key,
  });

  final GlobalKey<ScaffoldMessengerState> messengerKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ScaffoldMessenger(
      key: messengerKey,
      // The step does not reach the bottom edge of the phone.
      child: MediaQuery.removePadding(
        context: context,
        removeBottom: true,
        child: Scaffold(body: child),
      ),
    );
  }
}
