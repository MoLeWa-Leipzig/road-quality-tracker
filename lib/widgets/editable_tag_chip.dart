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

InputChip buildEditableTagChip(
  String tag, {
  required VoidCallback onDeleted,
  required ColorScheme colors,
  EdgeInsetsGeometry padding = const EdgeInsets.symmetric(
    horizontal: 4,
    vertical: 2,
  ),
  MaterialTapTargetSize? materialTapTargetSize,
}) {
  return InputChip(
    label: Text(tag, style: const TextStyle(fontSize: 11)),
    onDeleted: onDeleted,
    backgroundColor: colors.surfaceContainerHighest,
    visualDensity: VisualDensity.compact,
    padding: padding,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide.none,
    ),
    materialTapTargetSize: materialTapTargetSize,
  );
}
