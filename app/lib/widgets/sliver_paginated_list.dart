import 'package:app_template/core/pagination/base_paginated_controller.dart';
import 'package:app_template/l10n/build_context_l10n_extension.dart';
import 'package:app_template/widgets/error_view.dart';
import 'package:app_template/widgets/loading_widget.dart';
import 'package:app_template/widgets/slivers.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

typedef DataWidgetBuilder<T> =
    Widget Function(BuildContext context, int index, T data);

class SliverPaginatedList<T, Controller extends PaginatedListController<T>>
    extends StatelessWidget {
  final String noDataContent;
  final String? noDataEmoji;
  final DataWidgetBuilder<T> dataWidgetBuilder;
  final Controller controller;
  final Widget Function(BuildContext context) initialLoadingWidget;
  final double itemSpacing;

  const SliverPaginatedList({
    super.key,
    required this.controller,
    required this.noDataContent,
    this.noDataEmoji,
    required this.dataWidgetBuilder,
    this.itemSpacing = 16.0,
    required this.initialLoadingWidget,
  });

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: controller,
      child: Builder(
        builder: (context) {
          final sortedData = context.select(
            (Controller controller) => controller.sortedData,
          );
          final initialError = context.select(
            (Controller controller) => controller.initialError,
          );
          if (initialError != null) {
            return SliverFillRemaining(
              hasScrollBody: true,
              child: FetchedObjectErrorWidget.fromError(
                context,
                error: initialError,
                retry: context.read<Controller>().reload,
              ),
            );
          }
          if (sortedData == null) {
            return initialLoadingWidget(context);
          }
          if (sortedData.isEmpty) {
            return SliverFillRemainingWithNoData(
              content: noDataContent,
              emoji: noDataEmoji,
            );
          }
          final hasMore = context.select(
            (Controller controller) => controller.hasMore,
          );
          final loadingMore = context.select(
            (Controller controller) => controller.loadingMore,
          );
          return SliverList(
            delegate: SliverChildBuilderDelegate((context, index) {
              if (index == sortedData.length) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16.0),
                  child: SizedBox(
                    height: 100.0,
                    child: Center(
                      child:
                          loadingMore
                              ? const LoadingWidget()
                              : OutlinedButton(
                                onPressed:
                                    () => context.read<Controller>().loadNext(),
                                child: Text(context.l10n.loadMore),
                              ),
                    ),
                  ),
                );
              }
              return Padding(
                padding: EdgeInsets.only(bottom: itemSpacing),
                child: dataWidgetBuilder(context, index, sortedData[index]),
              );
            }, childCount: sortedData.length + (hasMore ? 1 : 0)),
          );
        },
      ),
    );
  }
}
