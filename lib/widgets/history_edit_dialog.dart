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

import 'package:flutter/material.dart';

import '../utils/app_log.dart';
import '../utils/text_utils.dart';
import 'editable_tag_chip.dart';
import 'tag_input_field.dart';

class HistoryEditResult {
  final String name;
  final String? selectedVehicle;
  final String customVehicle;
  final List<String> tags;

  const HistoryEditResult({
    required this.name,
    required this.selectedVehicle,
    required this.customVehicle,
    required this.tags,
  });
}

class HistoryEditDialog extends StatefulWidget {
  final String runTypeSingular;
  final bool isTracking;
  final String initialName;
  final String? initialVehicle;
  final List<String> initialTags;
  final VoidCallback onCancel;
  final Future<void> Function(HistoryEditResult) onSave;

  const HistoryEditDialog({
    super.key,
    required this.runTypeSingular,
    required this.isTracking,
    required this.initialName,
    required this.initialVehicle,
    required this.initialTags,
    required this.onCancel,
    required this.onSave,
  });

  @override
  State<HistoryEditDialog> createState() => _HistoryEditDialogState();
}

class _HistoryEditDialogState extends State<HistoryEditDialog> {
  static const _log = AppLog('HistoryEditor');

  bool _saving = false;
  bool _saveFailed = false;

  late final TextEditingController nameController;
  late final TextEditingController customVehicleController;
  late final TextEditingController tagInputController;
  final List<String> vehicleOptions = ['Bike', 'E-Scooter', 'Car', 'Custom'];
  late String? selectedVehicle;
  late List<String> tags;

  @override
  void initState() {
    super.initState();
    nameController = TextEditingController(text: widget.initialName);
    customVehicleController = TextEditingController();
    tagInputController = TextEditingController();
    if (widget.isTracking && !vehicleOptions.contains(widget.initialVehicle)) {
      customVehicleController.text = widget.initialVehicle!;
    }
    selectedVehicle =
        vehicleOptions.contains(widget.initialVehicle)
            ? widget.initialVehicle
            : 'Custom';
    tags = List<String>.from(widget.initialTags);
  }

  @override
  void dispose() {
    nameController.dispose();
    customVehicleController.dispose();
    tagInputController.dispose();
    super.dispose();
  }

  void _addTag(String raw) {
    if (_saving) return;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return;
    final cap = capitaliseWords(trimmed);
    if (!tags.contains(cap)) setState(() => tags.add(cap));
    tagInputController.clear();
  }

  void _removeTag(String tag) {
    if (!_saving) setState(() => tags.remove(tag));
  }

  void _changeVehicle(String? value) {
    if (value == null) return;
    setState(() {
      selectedVehicle = value;
      if (value != 'Custom') {
        customVehicleController.clear();
      }
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final edit = HistoryEditResult(
      name: nameController.text,
      selectedVehicle: selectedVehicle,
      customVehicle: customVehicleController.text,
      tags: List.of(tags),
    );
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _saveFailed = false;
    });

    try {
      await widget.onSave(edit);
    } catch (error) {
      _log.error('Could not save history edits (${error.runtimeType}).');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveFailed = true;
      });
      return;
    }
    if (!mounted) return;
    if (ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop();
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final dialog = SafeArea(
      child: AlertDialog(
        scrollable: true,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 12, 0),
        contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 8),

        title: Row(
          children: [
            Expanded(
              child: Text(
                'Edit ${widget.runTypeSingular.toLowerCase()} information',
                style: theme.textTheme.titleLarge,
              ),
            ),
            IconButton(
              onPressed: _saving ? null : widget.onCancel,
              icon: const Icon(Icons.close),
              tooltip: 'Close',
            ),
          ],
        ),

        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.only(left: 16, right: 8),
            child: Theme(
              data: theme.copyWith(
                inputDecorationTheme: const InputDecorationTheme(
                  border: UnderlineInputBorder(),
                  contentPadding: EdgeInsets.symmetric(vertical: 14),
                  isDense: false,
                  labelStyle: TextStyle(fontWeight: FontWeight.w500),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Run name
                  TextField(
                    controller: nameController,
                    enabled: !_saving,
                    decoration: InputDecoration(
                      labelText: '${widget.runTypeSingular} name',
                      hintText: 'Enter a new name',
                    ),
                  ),
                  const SizedBox(height: 24),

                  if (widget.isTracking) ...[
                    // Vehicle type
                    DropdownButtonFormField<String>(
                      value: selectedVehicle,
                      style: const TextStyle(fontWeight: FontWeight.w400),
                      decoration: const InputDecoration(
                        labelText: 'Vehicle type',
                      ),
                      items:
                          vehicleOptions.map((v) {
                            IconData? icon;
                            switch (v) {
                              case 'Bike':
                                icon = Icons.directions_bike;
                                break;
                              case 'E-Scooter':
                                icon = Icons.electric_scooter;
                                break;
                              case 'Car':
                                icon = Icons.directions_car;
                                break;
                              case 'Custom':
                                icon = Icons.person_add;
                                break;
                            }
                            return DropdownMenuItem<String>(
                              value: v,
                              // icon only in the dropdown menu:
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(v, style: theme.textTheme.bodyMedium),
                                  if (icon != null)
                                    Icon(
                                      icon,
                                      size: 20,
                                      color: Colors.grey[600],
                                    ),
                                ],
                              ),
                            );
                          }).toList(),
                      selectedItemBuilder:
                          (context) =>
                              vehicleOptions
                                  .map(
                                    (v) => Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        v,
                                        style: theme.textTheme.bodyMedium,
                                      ),
                                    ),
                                  )
                                  .toList(),
                      onChanged: _saving ? null : _changeVehicle,
                    ),

                    if (selectedVehicle == 'Custom') const SizedBox(height: 12),
                    if (selectedVehicle == 'Custom')
                      TextField(
                        controller: customVehicleController,
                        enabled: !_saving,
                        decoration: const InputDecoration(
                          labelText: 'Your vehicle',
                          hintText: 'e.g., Motorcycle, Tractor ..',
                        ),
                      ),
                  ],

                  const SizedBox(height: 24),

                  // Tags input + chips
                  buildTagInputField(
                    controller: tagInputController,
                    onAdd: _addTag,
                  ),
                  const SizedBox(height: 12),

                  Text('Tags', style: theme.textTheme.titleSmall),
                  Padding(
                    padding: const EdgeInsets.only(left: 4, top: 8),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final t in tags)
                          buildEditableTagChip(
                            t,
                            onDeleted: () => _removeTag(t),
                            colors: theme.colorScheme,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                        if (tags.isEmpty)
                          Text(
                            'No tags yet',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: Colors.grey,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        actions: [
          if (_saveFailed)
            Semantics(
              liveRegion: true,
              child: Text(
                'Could not save changes. Please try again.',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          TextButton(
            onPressed: _saving ? null : widget.onCancel,
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.save),
            label: Text(_saving ? 'Saving…' : 'Save'),
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
    );
    return PopScope(canPop: !_saving, child: dialog);
  }
}
