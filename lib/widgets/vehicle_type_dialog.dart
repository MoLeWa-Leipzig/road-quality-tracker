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

class VehicleTypeDialog extends StatefulWidget {
  const VehicleTypeDialog({super.key});

  @override
  State<VehicleTypeDialog> createState() => _VehicleTypeDialogState();
}

class _VehicleTypeDialogState extends State<VehicleTypeDialog> {
  final TextEditingController _customController = TextEditingController();

  String? _selectedKey; // 'Bike', 'Car', 'E-Scooter', 'Custom'
  String? _customLabel; // user-entered label after submit
  bool _showCustomInput = false;

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  void _submitCustom() {
    final text = _customController.text.trim();
    if (text.isNotEmpty && mounted) {
      final capitalized = text
          .split(' ')
          .where((w) => w.isNotEmpty)
          .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
          .join(' ');
      setState(() {
        _customLabel = capitalized;
        _showCustomInput = false;
        _selectedKey = 'Custom';
      });
    }
  }

  Widget _option({
    required IconData icon,
    required String keyValue,
    required String label,
  }) {
    final isSelected = _selectedKey == keyValue;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        if (!mounted) return;
        setState(() {
          _selectedKey = keyValue;
          _showCustomInput = keyValue == 'Custom';
        });
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 38,
            color:
                isSelected
                    ? Theme.of(context).colorScheme.primary
                    : Colors.grey,
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canStart =
        _selectedKey != null &&
        (_selectedKey != 'Custom' ||
            (_customLabel?.trim().isNotEmpty ?? false));

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      title: Text(
        'Select the vehicle type',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      content: SizedBox(
        width: 600,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.start,
                spacing: 36,
                runSpacing: 24,
                children: [
                  _option(
                    icon: Icons.directions_bike,
                    keyValue: 'Bike',
                    label: 'Bike',
                  ),
                  _option(
                    icon: Icons.electric_scooter,
                    keyValue: 'E-Scooter',
                    label: 'E-Scooter',
                  ),
                  _option(
                    icon: Icons.directions_car_rounded,
                    keyValue: 'Car',
                    label: 'Car',
                  ),
                  _option(
                    icon: Icons.person_add,
                    keyValue: 'Custom',
                    label:
                        (_customLabel == null || _customLabel!.trim().isEmpty)
                            ? 'Custom'
                            : _customLabel!,
                  ),
                ],
              ),
              if (_showCustomInput) ...[
                const SizedBox(height: 30),
                Row(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 0, 0),
                        child: TextField(
                          controller: _customController,
                          autofocus: true,
                          onSubmitted: (_) => _submitCustom(),
                          textInputAction: TextInputAction.done,
                          decoration: const InputDecoration(
                            labelText: 'Enter your own vehicle',
                            hintText: 'e.g. Motorcycle, Tractor ..',
                            border: UnderlineInputBorder(),
                            isDense: true,
                          ),
                          minLines: 1,
                          maxLines: 1,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Submit',
                      onPressed: _submitCustom,
                      icon: const Icon(Icons.check),
                    ),
                  ],
                ),
              ],
              const SizedBox(width: 15),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed:
              canStart
                  ? () {
                    final value =
                        (_selectedKey == 'Custom')
                            ? _customLabel!.trim()
                            : _selectedKey!;
                    Navigator.of(context).pop(value);
                  }
                  : null,
          style: ElevatedButton.styleFrom(
            backgroundColor:
                canStart ? Theme.of(context).colorScheme.primary : Colors.grey,
            foregroundColor: Colors.white,
          ),
          child: const Text('Start run'),
        ),
      ],
    );
  }
}
