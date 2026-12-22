import 'package:app_template/core/models/snapshot.dart';
import 'package:app_template/widgets/app_card.dart';
import 'package:app_template/widgets/build_context_extensions.dart';
import 'package:app_template/widgets/error_view.dart';
import 'package:flutter/material.dart';

class SliverLoadingList extends StatelessWidget {
  const SliverLoadingList({super.key});

  @override
  Widget build(BuildContext context) {
    return SliverList(
      delegate: SliverChildBuilderDelegate((context, index) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 16.0),
          child: AppCard(
            key: ValueKey(index),
            colorIndex: index,
            child: const SizedBox(height: 40.0),
          ),
        );
      }, childCount: 4),
    );
  }
}

class SliverFillRemainingWithError extends StatelessWidget {
  final VoidCallback? onRetry;
  final AppError error;

  const SliverFillRemainingWithError({
    super.key,
    required this.error,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return SliverFillRemaining(
      hasScrollBody: false,
      child: FetchedObjectErrorWidget.fromError(
        context,
        error: error,
        retry: onRetry,
      ),
    );
  }
}

class SliverFillRemainingWithNoData extends StatelessWidget {
  final String content;
  final String? emoji;

  const SliverFillRemainingWithNoData({
    super.key,
    required this.content,
    this.emoji,
  });

  @override
  Widget build(BuildContext context) {
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Column(
            spacing: 16.0,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (emoji != null)
                Text(
                  emoji!,
                  style: context.theme.textTheme.displayLarge!.copyWith(
                    fontSize: 50.0,
                  ),
                ),
              Text(content, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
