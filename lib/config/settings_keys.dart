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

/// Stable secure-storage keys shared by settings and their consumers.
/// Changing a persisted key value requires a migration.
abstract final class SettingsKeys {
  static const serverUrl = 'serverUrl';
  static const trackingUrl = 'trackingUrl';
  static const labelingUrl = 'labelingUrl';
  static const username = 'username';
  static const password = 'password';

  static const sendDeviceHash = 'sendDeviceHash';
  static const sendDeviceInfo = 'sendDeviceInfo';

  // Cached device identity and its existing version marker.
  static const deviceHash = 'deviceHash';
  static const deviceHashVersion2 = 'deviceHashVersion2';
}
