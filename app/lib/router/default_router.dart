import 'package:app_template/router/go_router.dart';
import 'package:app_template/router/router.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class DefaultGoRouterImplementation extends AppRouterGoImpl {
  static final GlobalKey<NavigatorState> _rootNavigatorKey = GlobalKey();

  @override
  late final GoRouter config = GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: Routes.rMain,
    routes: [
      Routes.notesPageBuilder.goRoute(
        Routes.rMain,
        name: Routes.mainPageName,
        children: [
          Routes.noteCreatePageBuilder.goRoute(
            Routes.rNoteCreate,
            name: Routes.rNoteCreate,
          ),
        ],
      ),
    ],
  );
}
