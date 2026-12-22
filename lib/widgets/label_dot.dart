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
import 'package:road_quality_tracker/models/label.dart';

class LabelDot extends StatelessWidget {
  final RoadLabel label;
  final String text;
  final Color color;
  final bool active;
  final VoidCallback? onTap;

  const LabelDot({
    super.key,
    required this.label,
    required this.text,
    required this.color,
    required this.active,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          ElevatedButton(
            onPressed: onTap,
            style: ElevatedButton.styleFrom(
              shape: const CircleBorder(),
              padding: const EdgeInsets.all(22),
              backgroundColor: color,
              foregroundColor: Colors.black,
              elevation: active ? 6 : 2,
              side:
                  active
                      ? const BorderSide(width: 3, color: Colors.black54)
                      : BorderSide.none,
            ),
            child: const Icon(Icons.circle, size: 10),
          ),
          const SizedBox(height: 8),
          Text(text, style: Theme.of(context).textTheme.labelLarge),
        ],
      ),
    );
  }
}
