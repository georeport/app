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
    final l10n = AppLocalizations.of(context);
    final flow = ref.watch(oauthFlowProvider);
    return ValueListenableBuilder(
      valueListenable: flow.isWaiting,
      builder: (context, isWaiting, _) => isWaiting
          ? Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Column(
                children: [
                  Text(l10n.connectSignInWaiting, textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: flow.cancel,
                    child: Text(l10n.cancelButton),
                  ),
                ],
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}
