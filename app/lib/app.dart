import 'package:app_template/core/di/dependency_holder.dart';
import 'package:app_template/core/routing/app_router.dart';
import 'package:app_template/l10n/app_localizations.dart';
import 'package:app_template/l10n/build_context_l10n_extension.dart';
import 'package:app_template/theme.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<ThemeManager>.value(
      value: context.get<ThemeManager>(),
      child: Builder(
        builder:
            (context) => GestureDetector(
              onTap: () => FocusScope.of(context).focusedChild?.unfocus(),
              child: MaterialApp.router(
                debugShowCheckedModeBanner: false,
                themeMode: context.select((ThemeManager theme) => theme.mode),
                theme: context.read<ThemeManager>().lightTheme,
                darkTheme: context.read<ThemeManager>().darkTheme,
                onGenerateTitle: (context) => context.l10n.appTitle,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                routerConfig: context.get<AppRouter>().config,
              ),
            ),
      ),
    );
  }
}
