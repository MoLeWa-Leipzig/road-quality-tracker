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

class SensorSnapshot<T> {
  final T? value;
  final DateTime? timestamp;

  SensorSnapshot({this.value, this.timestamp});

  bool isFresh(Duration maxAge, DateTime referenceTime) {
    if (value == null || timestamp == null) return false;
    return referenceTime.difference(timestamp!).abs() <= maxAge;
  }

  SensorSnapshot<T> clear() => SensorSnapshot<T>(value: null, timestamp: null);

  SensorSnapshot<T> update(T newValue) =>
      SensorSnapshot<T>(value: newValue, timestamp: DateTime.now());
}
