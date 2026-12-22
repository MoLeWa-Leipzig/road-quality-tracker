// Copyright 2026 Universität Leipzig
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import '../utils/app_log.dart';
import '../utils/text_utils.dart';
import 'editable_tag_chip.dart';
import 'tag_input_field.dart';
import 'package:flutter/material.dart';

Future<List<String>?> showAddTagsDialog(
  BuildContext context,
  String runType, {
  required Future<void> Function(List<String> tags) onSave,
  ButtonStyle? saveButtonStyle,
}) {
  return showDialog<List<String>>(
    context: context,
    barrierDismissible: false, // must choose Save Run
    builder:
        (_) => _AddTagsDialog(
          runType: runType,
          onSave: onSave,
          saveButtonStyle: saveButtonStyle,
        ),
  );
}

class _AddTagsDialog extends StatefulWidget {
  final String runType;
  final ButtonStyle? saveButtonStyle;
  final Future<void> Function(List<String> tags) onSave;

  const _AddTagsDialog({
    required this.runType,
    required this.onSave,
    this.saveButtonStyle,
  });

  @override
  State<_AddTagsDialog> createState() => _AddTagsDialogState();
}

class _AddTagsDialogState extends State<_AddTagsDialog> {
  static const _log = AppLog('SaveRecording');

  final tagInputController = TextEditingController();
  final Set<String> tags = {};
  bool _saving = false;
  bool _saveFailed = false;

  @override
  void dispose() {
    tagInputController.dispose();
    super.dispose();
  }

  void addTag(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return;
    final cap = capitaliseWords(trimmed);
    tags.add(cap);
    tagInputController.clear();
  }

  Future<void> _save() async {
    if (_saving) return;
    final selectedTags = tags.toList()..sort();
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _saveFailed = false;
    });

    try {
      await widget.onSave(selectedTags);
    } catch (error) {
      _log.error('Recording save failed (${error.runtimeType}).');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveFailed = true;
      });
      return;
    }
    if (!mounted) return;
    if (ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop(selectedTags);
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final runType = widget.runType.toLowerCase();
    return PopScope(
      canPop: false, // Keep back navigation blocked until Save is chosen.
      child: AlertDialog(
        title: Text('Add tags to the $runType'),
        content: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.only(left: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Tags are optional. You can save your $runType without adding any.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).hintColor,
                    ),
                  ),
                ),

                buildTagInputField(
                  controller: tagInputController,
                  onAdd: (raw) {
                    if (!_saving) setState(() => addTag(raw));
                  },
                  textInputAction: TextInputAction.done,
                  border: const UnderlineInputBorder(),
                ),

                const SizedBox(height: 20),

                Text('Tags', style: Theme.of(context).textTheme.titleSmall),
                Padding(
                  padding: const EdgeInsets.only(left: 5, top: 7, bottom: 8),
                  child: Wrap(
                    spacing: 5,
                    runSpacing: 0,
                    children: [
                      for (final t in tags)
                        buildEditableTagChip(
                          t,
                          onDeleted: () {
                            if (!_saving) setState(() => tags.remove(t));
                          },
                          colors: Theme.of(context).colorScheme,
                        ),
                      if (tags.isEmpty)
                        Text(
                          'No tags yet',
                          style: Theme.of(
                            context,
                          ).textTheme.bodySmall?.copyWith(color: Colors.grey),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        actions: [
          if (_saveFailed)
            Semantics(
              liveRegion: true,
              child: Text(
                'Could not save the $runType. Please try again.',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          FilledButton(
            style: widget.saveButtonStyle,
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save $runType'),
          ),
        ],
      ),
    );
  }
}
