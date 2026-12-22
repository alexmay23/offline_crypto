import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

typedef OnRefreshCallback = Future<void> Function();

class RefreshableCustomScrollView extends StatelessWidget {
  final ScrollController? controller;
  final List<Widget> slivers;
  final Widget? header;
  final OnRefreshCallback? onRefresh;

  const RefreshableCustomScrollView({
    super.key,
    required this.slivers,
    required this.onRefresh,
    this.controller,
    this.header,
  });

  @override
  Widget build(BuildContext context) {
    Widget child;
    if (onRefresh == null) {
      child = CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        controller: controller,
        slivers: [if (header != null) header!, ...slivers],
      );
    } else if (kIsWeb || kIsWasm) {
      child = RefreshIndicator(
        onRefresh: onRefresh!,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          controller: controller,
          slivers: [if (header != null) header!, ...slivers],
        ),
      );
    } else if (Platform.isIOS || Platform.isMacOS) {
      child = CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        controller: controller,
        slivers: [
          if (header != null) header!,
          CupertinoSliverRefreshControl(onRefresh: onRefresh),
          ...slivers,
        ],
      );
    } else {
      child = RefreshIndicator(
        onRefresh: onRefresh!,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          controller: controller,
          slivers: [if (header != null) header!, ...slivers],
        ),
      );
    }

    return Scrollbar(controller: controller, child: child);
  }
}
