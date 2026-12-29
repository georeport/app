import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../connections/connection_manager.dart';

/// Shown while the sign-in page is open: what the app waits for, and a way
/// out for those who come back from the browser without signing in.
class SignInWaiting extends ConsumerWidget {
  const SignInWaiting({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flow = ref.watch(oauthFlowProvider);
    return ValueListenableBuilder(
      valueListenable: flow.isWaiting,
      builder: (context, isWaiting, _) =>
          isWaiting ? _Waiting(onCancel: flow.cancel) : const SizedBox.shrink(),
    );
  }
}

class _Waiting extends StatefulWidget {
  const _Waiting({required this.onCancel});

  final VoidCallback onCancel;

  @override
  State<_Waiting> createState() => _WaitingState();
}

class _WaitingState extends State<_Waiting> {
  @override
  void initState() {
    super.initState();
    // Below a list of saved servers it can be outside the screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Scrollable.ensureVisible(
          context,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: Column(
          children: [
            Semantics(
              // On its own, or a card around it is read out as a whole.
              container: true,
              liveRegion: true,
              child: Text(
                l10n.connectSignInWaiting,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: widget.onCancel,
              child: Text(l10n.cancelButton),
            ),
          ],
        ),
      ),
    );
  }
}
