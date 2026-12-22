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

import 'package:flutter/foundation.dart';

enum LogLevel {
  debug('DEBUG'),
  info('INFO'),
  warning('WARN'),
  error('ERROR');

  const LogLevel(this.label);

  final String label;
}

String formatLogMessage(LogLevel level, String component, String message) {
  return '[${level.label}] [$component] $message';
}

/// Writes developer diagnostics to the Flutter console.
class AppLog {
  const AppLog(this.component);

  final String component;

  void debug(String message) => _write(LogLevel.debug, message);
  void info(String message) => _write(LogLevel.info, message);
  void warning(String message) => _write(LogLevel.warning, message);
  void error(String message) => _write(LogLevel.error, message);

  void _write(LogLevel level, String message) {
    if (!kDebugMode && (level == LogLevel.debug || level == LogLevel.info)) {
      return;
    }

    debugPrint(formatLogMessage(level, component, message));
  }
}
