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

TextField buildTagInputField({
  required TextEditingController controller,
  required ValueChanged<String> onAdd,
  TextInputAction? textInputAction,
  InputBorder? border,
}) {
  return TextField(
    controller: controller,
    textInputAction: textInputAction,
    onSubmitted: onAdd,
    decoration: InputDecoration(
      labelText: 'Add tag',
      hintText: 'Type a tag and press Enter',
      border: border,
      suffixIcon: IconButton(
        icon: const Icon(Icons.add),
        tooltip: 'Add tag',
        onPressed: () => onAdd(controller.text),
      ),
    ),
  );
}
