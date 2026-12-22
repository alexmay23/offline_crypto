import 'package:app_template/core/di/dependency_holder.dart';
import 'package:app_template/l10n/build_context_l10n_extension.dart';
import 'package:app_template/logic/services/models/note.dart';
import 'package:app_template/router/router.dart';
import 'package:app_template/screens/notes/notes_controller.dart';
import 'package:app_template/widgets/app_bar.dart';
import 'package:app_template/widgets/app_card.dart';
import 'package:app_template/widgets/build_context_extensions.dart';
import 'package:app_template/widgets/refreshable_custom_scroll_view.dart';
import 'package:app_template/widgets/sliver_paginated_list.dart';
import 'package:app_template/widgets/slivers.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class NotesScreen extends StatelessWidget {
  const NotesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<NotesController>(
      create:
          (context) => context.withErrorHandling(
            context.get<NotesControllerFactory>().make(),
          ),
      child: Builder(
        builder: (context) {
          final controller = context.read<NotesController>();
          return Scaffold(
            body: SafeArea(
              child: Column(
                children: [
                  AppTopBar(
                    title: Center(
                      child: Text(
                        context.l10n.notesTitle,
                        style: context.theme.textTheme.titleLarge,
                      ),
                    ),
                    trailing: AppNavButton(
                      icon: Icons.add,
                      tooltip: context.l10n.addNote,
                      onPressed:
                          () => context.router.pushNamed(Routes.rNoteCreate),
                    ),
                  ),
                  Expanded(
                    child: RefreshableCustomScrollView(
                      onRefresh: controller.refresh,
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 16.0),
                          sliver: SliverPaginatedList<Note, NotesController>(
                            controller: controller,
                            noDataContent: context.l10n.emptyNotes,
                            noDataEmoji: '📝',
                            initialLoadingWidget:
                                (context) => const SliverPadding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 16.0,
                                  ),
                                  sliver: SliverLoadingList(),
                                ),
                            dataWidgetBuilder: (context, index, note) {
                              return AppCard(
                                colorIndex: index,
                                child: Row(
                                  spacing: 8.0,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        note.title,
                                        style:
                                            context.theme.textTheme.bodyMedium,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: context.l10n.delete,
                                      onPressed: () {
                                        context
                                            .read<NotesController>()
                                            .deleteNote(note.id);
                                      },
                                      icon: const Icon(Icons.delete_outline),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
