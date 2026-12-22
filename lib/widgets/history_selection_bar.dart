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

class HistorySelectionBar extends StatelessWidget {
  final bool isUpload;
  final bool isLabeling;
  final String recordTypePlural;
  final bool allSelected;
  final ValueChanged<bool?> onSelectAllChanged;

  const HistorySelectionBar({
    super.key,
    required this.isUpload,
    required this.isLabeling,
    required this.recordTypePlural,
    required this.allSelected,
    required this.onSelectAllChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final background =
        isLabeling
            ? Color.alphaBlend(
              colors.tertiary.withValues(alpha: 0.12),
              colors.surfaceBright,
            )
            : colors.secondaryContainer;
    final foreground =
        isLabeling ? colors.tertiary : colors.onSecondaryContainer;
    return Material(
      color: background,
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Icon(
                    isUpload ? Icons.cloud_upload : Icons.download,
                    color: foreground,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      'Select $recordTypePlural to ${isUpload ? 'upload' : 'download'}.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: foreground,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text('Select all', style: TextStyle(color: foreground)),
                Checkbox(value: allSelected, onChanged: onSelectAllChanged),
                const SizedBox(width: 8),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
