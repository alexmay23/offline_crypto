import 'package:app_template/core/routing/app_router.dart';
import 'package:app_template/router/page_builder.dart';
import 'package:go_router/go_router.dart';

extension GoRouteFromPageBuilder<T> on PageBuilder<T> {
  GoRoute goRoute(
    String path, {
    String? name,
    List<GoRoute> children = const [],
  }) {
    return GoRoute(
      path: path,
      name: name,
      routes: children,
      pageBuilder:
          (context, state) => buildPage(
            RouteComponent(
              name: path,
              args: {...state.uri.queryParameters, ...state.pathParameters},
            ),
            state.pageKey,
          ),
    );
  }
}

abstract class AppRouterGoImpl extends AppRouter {
  AppRouterGoImpl() {
    GoRouter.optionURLReflectsImperativeAPIs = true;
  }

  @override
  Future<T?> pushNamed<T>(
    String name, {
    Map<String, String>? pathParameters,
    Map<String, String>? queryParameters,
  }) async {
    return config.pushNamed(
      name,
      queryParameters: queryParameters ?? {},
      pathParameters: pathParameters ?? {},
    );
  }

  @override
  void go(String? redirect) {
    if (redirect != null) {
      config.go(redirect);
    }
  }

  @override
  void replace(String path) {
    config.replace(path);
  }

  @override
  bool get isSingleScreen =>
      config.routerDelegate.currentConfiguration.matches.length == 1;

  @override
  GoRouter get config;
}
