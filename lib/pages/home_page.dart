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
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:road_quality_tracker/pages/labeling_page.dart';
import 'package:road_quality_tracker/pages/log_page.dart';
import 'package:road_quality_tracker/services/label_controller.dart';
import 'package:road_quality_tracker/services/run_logger.dart';
import '../pages/tracking_page.dart';
import '../pages/settings_page.dart';
import '../pages/history_page.dart';
import '../services/run_tracker.dart';

class HomePage extends StatefulWidget {
  final FlutterBackgroundService backgroundService;
  final RunLogger runLogger;
  final RunTracker runTracker;
  final LabelingController labelingController;

  const HomePage({
    super.key,
    required this.backgroundService,
    required this.runLogger,
    required this.runTracker,
    required this.labelingController,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _selectedIndex = 0;
  late final List<Widget> _pages;

  @override
  void initState() {
    super.initState();
    widget.backgroundService.startService();
    widget.runLogger.runDiagnosticCheck(updateUnreviewedLogState);
    _pages = [
      TrackingPage(
        runTracker: widget.runTracker,
        backgroundService: widget.backgroundService,
        logger: widget.runLogger,
      ),
      HistoryPage(logger: widget.runLogger),
      LabelingPage(
        labelingController: widget.labelingController,
        backgroundService: widget.backgroundService,
      ),
      SettingsPage(logger: widget.runLogger),
    ];
  }

  void _onItemTapped(int index) {
    final page =
        index == 0
            ? 'TrackingPage'
            : index == 1
            ? "HistoryPage"
            : index == 2
            ? "LabelingPage"
            : "SettingsPage";
    widget.runLogger.logEvent(
      '[HOME PAGE] Tapped on index $index ($page) in MenuBar.',
    );
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    ColorScheme appColorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: Container(
        color: appColorScheme.surfaceContainer,
        child: _pages[_selectedIndex],
      ),
      bottomNavigationBar: ValueListenableBuilder<bool>(
        valueListenable: RunTracker.runIsActive,
        builder: (context, isTracking, _) {
          return BottomNavigationBar(
            type: BottomNavigationBarType.fixed,
            selectedItemColor: appColorScheme.onPrimary,
            unselectedItemColor: Colors.white70,
            backgroundColor: appColorScheme.primary,
            unselectedFontSize: 12,
            selectedFontSize: 14,
            selectedIconTheme: IconThemeData(size: 31),
            unselectedIconTheme: IconThemeData(size: 27),
            items: [
              BottomNavigationBarItem(
                icon: SizedBox(
                  width: 42,
                  height: 42,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(Icons.map),
                      if (isTracking)
                        Positioned(
                          top: 6,
                          right: 25,
                          child: Icon(
                            Icons.circle,
                            size: 10,
                            color: Colors.green,
                          ),
                        ),
                    ],
                  ),
                ),
                label: 'Tracking',
              ),
              BottomNavigationBarItem(
                icon: SizedBox(
                  width: 42,
                  height: 42,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      const Icon(Icons.history),
                      ValueListenableBuilder<bool>(
                        valueListenable: hasUnreviewedLogsNotifier,
                        builder: (context, hasUnreviewed, _) {
                          if (!hasUnreviewed) return const SizedBox.shrink();
                          return const Positioned(
                            top: 6,
                            right: 25,
                            child: Icon(
                              Icons.circle,
                              size: 9,
                              color: Colors.red,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                label: 'History',
              ),
              BottomNavigationBarItem(
                icon: SizedBox(
                  width: 42,
                  height: 42,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      const Icon(Icons.add_location_alt),
                      ValueListenableBuilder<bool>(
                        valueListenable:
                            widget.labelingController.sessionActive,
                        builder: (context, isLabeling, _) {
                          if (!isLabeling) {
                            return const SizedBox.shrink();
                          }
                          return const Positioned(
                            top: 6,
                            right: 25,
                            child: Icon(
                              Icons.circle,
                              size: 10,
                              color: Colors.green,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                label: 'Labeling',
              ),
              const BottomNavigationBarItem(
                icon: SizedBox(
                  width: 42,
                  height: 42,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [Icon(Icons.settings)],
                  ),
                ),
                label: 'Settings',
              ),
            ],
            currentIndex: _selectedIndex,
            onTap: _onItemTapped,
          );
        },
      ),
    );
  }
}
