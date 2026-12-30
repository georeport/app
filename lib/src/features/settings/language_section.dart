import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../language/app_language.dart';
import 'settings_widgets.dart';

/// The language of the app: that of the device, or a fixed one.
class LanguageSection extends ConsumerWidget {
  const LanguageSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final current = ref.watch(appLanguageProvider);
    return SettingsSection(
      title: l10n.settingsLanguage,
      children: [
        ListTile(
          leading: const Icon(Icons.translate),
          title: Text(l10n.settingsLanguage),
          subtitle: Text(_name(l10n, current)),
          onTap: () async {
            final languages = ref.read(appLanguageProvider.notifier);
            final chosen = await showDialog<AppLanguage>(
              context: context,
              builder: (context) => _LanguageDialog(current: current),
            );
            if (chosen != null) {
              await languages.choose(chosen);
            }
          },
        ),
      ],
    );
  }
}

/// Each language has its own name, so that people find theirs in any language.
String _name(AppLocalizations l10n, AppLanguage language) => switch (language) {
  AppLanguage.device => l10n.settingsLanguageDevice,
  AppLanguage.japanese => '日本語',
  AppLanguage.english => 'English',
};

class _LanguageDialog extends StatelessWidget {
  const _LanguageDialog({required this.current});

  final AppLanguage current;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SimpleDialog(
      title: Text(l10n.settingsLanguage),
      children: [
        for (final language in AppLanguage.values)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
            title: Text(_name(l10n, language)),
            selected: language == current,
            trailing: language == current ? const Icon(Icons.check) : null,
            onTap: () => Navigator.of(context).pop(language),
          ),
      ],
    );
  }
}
