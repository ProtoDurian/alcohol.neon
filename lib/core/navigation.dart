import 'package:flutter/material.dart';

/// Tells subscribed screens when routes cover or uncover them, and keeps the
/// route on top, so a screen can tell a sheet over it from a new page.
class AppRouteObserver extends RouteObserver<ModalRoute<dynamic>> {
  Route<dynamic>? top;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    top = route;
    super.didPush(route, previousRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    top = previousRoute;
    super.didPop(route, previousRoute);
  }
}

final routeObserver = AppRouteObserver();
