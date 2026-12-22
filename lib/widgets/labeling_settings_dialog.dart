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

class LabelingSettings {
  final int offsetMs;
  final int eraseSeconds;
  final int minDtMs;
  final double minMoveM;

  LabelingSettings({
    required this.offsetMs,
    required this.eraseSeconds,
    required this.minDtMs,
    required this.minMoveM,
  });

  LabelingSettings copyWith({
    int? offsetMs,
    int? eraseSeconds,
    int? minDtMs,
    double? minMoveM,
  }) {
    return LabelingSettings(
      offsetMs: offsetMs ?? this.offsetMs,
      eraseSeconds: eraseSeconds ?? this.eraseSeconds,
      minDtMs: minDtMs ?? this.minDtMs,
      minMoveM: minMoveM ?? this.minMoveM,
    );
  }
}

class LabelingSettingsDialog extends StatefulWidget {
  final LabelingSettings initial;
  const LabelingSettingsDialog({super.key, required this.initial});

  @override
  State<LabelingSettingsDialog> createState() => _LabelingSettingsDialogState();
}

class _LabelingSettingsDialogState extends State<LabelingSettingsDialog> {
  late final TextEditingController _offsetMs;
  late final TextEditingController _eraseSec;
  late final TextEditingController _minDtMs;
  late final TextEditingController _minMoveM;

  bool canStart = true;

  @override
  void initState() {
    super.initState();
    _offsetMs = TextEditingController(text: widget.initial.offsetMs.toString());
    _eraseSec = TextEditingController(
      text: widget.initial.eraseSeconds.toString(),
    );
    _minDtMs = TextEditingController(text: widget.initial.minDtMs.toString());
    _minMoveM = TextEditingController(text: widget.initial.minMoveM.toString());

    for (final c in [_offsetMs, _eraseSec, _minDtMs, _minMoveM]) {
      c.addListener(_validateInputs);
    }
    _validateInputs();
  }

  void _validateInputs() {
    setState(() {
      final validOffset = (int.tryParse(_offsetMs.text) ?? -1) >= 0;
      final validErase = (int.tryParse(_eraseSec.text) ?? -1) >= 0;
      final validMinDt = (int.tryParse(_minDtMs.text) ?? -1) >= 0;
      final move = double.tryParse(_minMoveM.text);
      final validMove = move != null && move.isFinite && move >= 0;
      canStart = validOffset && validErase && validMinDt && validMove;
    });
  }

  @override
  void dispose() {
    _offsetMs.dispose();
    _eraseSec.dispose();
    _minDtMs.dispose();
    _minMoveM.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Select labeling settings'),
      content: SizedBox(
        width: 600,
        child: SingleChildScrollView(
          child: Column(
            children: [
              if (canStart)
                const Text(
                  'You can customise your settings here or go with the default.',
                )
              else
                Semantics(
                  liveRegion: true,
                  child: Text(
                    'Enter whole numbers for times and a finite distance. All values must be 0 or greater.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 24),
              _labeledField(
                _offsetMs,
                'Offset (ms)',
                'Applies label slightly *before* the tap to correct reaction time.',
              ),
              const SizedBox(height: 17),
              _labeledField(
                _eraseSec,
                'Erase window (s)',
                'Duration of recent data removed when using Erase.',
              ),
              const SizedBox(height: 17),
              _labeledField(
                _minDtMs,
                'Min Δt (ms)',
                'Minimum time gap between accepted GPS samples.',
              ),
              const SizedBox(height: 17),
              _labeledField(
                _minMoveM,
                'Min move (m)',
                'Minimum distance moved before recording a new point.',
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.tertiary,
          ),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed:
              canStart
                  ? () {
                    final values = LabelingSettings(
                      offsetMs: int.parse(_offsetMs.text),
                      eraseSeconds: int.parse(_eraseSec.text),
                      minDtMs: int.parse(_minDtMs.text),
                      minMoveM: double.parse(_minMoveM.text),
                    );
                    Navigator.pop(context, values);
                  }
                  : null,
          style: ElevatedButton.styleFrom(
            backgroundColor:
                canStart ? Theme.of(context).colorScheme.tertiary : Colors.grey,
            foregroundColor: Colors.white,
          ),
          child: const Text('Confirm'),
        ),
      ],
    );
  }

  Widget _labeledField(
    TextEditingController controller,
    String label,
    String hint,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(label, style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(width: 4),
            Tooltip(
              message: hint,
              triggerMode: TooltipTriggerMode.tap,
              showDuration: const Duration(milliseconds: 1500),
              child: const Icon(
                Icons.info_outline,
                size: 16,
                color: Colors.grey,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
      ],
    );
  }
}
