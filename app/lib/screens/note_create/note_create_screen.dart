import 'package:app_template/core/di/dependency_holder.dart';
import 'package:app_template/l10n/build_context_l10n_extension.dart';
import 'package:app_template/screens/note_create/note_create_controller.dart';
import 'package:app_template/widgets/app_bar.dart';
import 'package:app_template/widgets/build_context_extensions.dart';
import 'package:app_template/widgets/loading_widget.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class NoteCreateScreen extends StatefulWidget {
  const NoteCreateScreen({super.key});

  @override
  State<NoteCreateScreen> createState() => _NoteCreateScreenState();
}

class _NoteCreateScreenState extends State<NoteCreateScreen> {
  final _titleController = TextEditingController();
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _titleController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _save(
    BuildContext context,
    NoteCreateController controller,
  ) async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      await showError(context, context.l10n.noteTitleRequired);
      return;
    }
    final navigator = Navigator.of(context);
    final success = await controller.save(title);
    if (success && mounted) {
      navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<NoteCreateController>(
      create:
          (context) => context.withErrorHandling(
            context.get<NoteCreateControllerFactory>().make(),
          ),
      child: Consumer<NoteCreateController>(
        builder: (context, controller, _) {
          final performing = controller.performing;
          return Scaffold(
            body: SafeArea(
              child: Column(
                children: [
                  AppTopBar(
                    leading: const AppCloseButton(),
                    title: Center(
                      child: Text(
                        context.l10n.addNote,
                        style: context.theme.textTheme.titleLarge,
                      ),
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 16.0,
                        children: [
                          Text(
                            context.l10n.noteTitleLabel,
                            style: context.theme.textTheme.titleSmall,
                          ),
                          TextField(
                            controller: _titleController,
                            focusNode: _focusNode,
                            autofocus: true,
                            textInputAction: TextInputAction.done,
                            decoration: InputDecoration(
                              hintText: context.l10n.noteTitleHint,
                            ),
                            onSubmitted: (_) {
                              if (!performing) {
                                _save(context, controller);
                              }
                            },
                          ),
                          SizedBox(
                            height: 48.0,
                            child: ElevatedButton(
                              onPressed:
                                  performing
                                      ? null
                                      : () => _save(context, controller),
                              child:
                                  performing
                                      ? const LoadingWidget(size: 24.0)
                                      : Text(context.l10n.save),
                            ),
                          ),
                        ],
                      ),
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
