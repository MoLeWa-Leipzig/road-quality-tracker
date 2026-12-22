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

class InstallPermissionDialog extends StatelessWidget {
  final VoidCallback onOpenSettings;

  const InstallPermissionDialog({super.key, required this.onOpenSettings});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text("Permission required"),
      content: const Text(
        "To install this update, you need to allow this app to install unknown APKs. Tap 'Go to settings' and enable the permission.",
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
            onOpenSettings();
          },
          child: const Text("Go to settings"),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text("Cancel"),
        ),
      ],
    );
  }
}
