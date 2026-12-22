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

class LabelingControlsCard extends StatelessWidget {
  final bool isEnabled;
  final bool enableUndo;
  final bool enableErase;
  final int eraseSeconds;
  final VoidCallback onErase;
  final VoidCallback onUndo;
  final VoidCallback onPothole;
  final ValueChanged<RoadLabel> onPick;
  final RoadLabel? currentLabel;
  final Color? color;
  final Color? accentColor;

  const LabelingControlsCard({
    super.key,
    required this.isEnabled,
    required this.enableUndo,
    required this.enableErase,
    required this.eraseSeconds,
    required this.onErase,
    required this.onUndo,
    required this.onPothole,
    required this.onPick,
    required this.currentLabel,
    this.color,
    this.accentColor,
  });

  Widget _labelColumn() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _BreathingLabelDot(
          text: 'Bad',
          color: Colors.red[900] ?? Colors.red,
          pulseColor: accentColor,
          active: currentLabel == RoadLabel.bad,
          enabled: isEnabled,
          onTap: () => onPick(RoadLabel.bad),
        ),
        const SizedBox(height: 40),
        _BreathingLabelDot(
          text: 'Medium',
          color: Colors.amber[700] ?? Colors.amber,
          pulseColor: accentColor,
          active: currentLabel == RoadLabel.medium,
          enabled: isEnabled,
          onTap: () => onPick(RoadLabel.medium),
        ),
        const SizedBox(height: 40),
        _BreathingLabelDot(
          text: 'Good',
          color: Colors.green[800] ?? Colors.green,
          pulseColor: accentColor,
          active: currentLabel == RoadLabel.good,
          enabled: isEnabled,
          onTap: () => onPick(RoadLabel.good),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Card(
      elevation: 3,
      color: color ?? scheme.surface,
      shadowColor: Colors.black45,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 260),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 18),
          child: Row(
            children: [
              // Left mini control (Erase)
              SizedBox(
                width: 78,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.start,
                  children: [
                    Tooltip(
                      message: 'Erase recent data',
                      child: IconButton.filledTonal(
                        style: IconButton.styleFrom(
                          backgroundColor: scheme.tertiary.withAlpha(60),
                        ),
                        onPressed: isEnabled && enableErase ? onErase : null,
                        icon: const Icon(Icons.delete_sweep_outlined),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Erase ${eraseSeconds}s',
                      textAlign: TextAlign.center,
                      style: Theme.of(
                        context,
                      ).textTheme.labelSmall?.copyWith(color: Colors.grey),
                    ),
                  ],
                ),
              ),

              // Center traffic light
              Expanded(child: Center(child: _labelColumn())),

              // Right mini control (Pothole and Undo)
              SizedBox(
                width: 78,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      children: [
                        Tooltip(
                          message: 'Add pothole (BAD)',
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color:
                                    isEnabled
                                        ? Colors.red.shade900
                                        : Colors.grey,
                                width: 1.0,
                              ),
                            ),
                            child: IconButton.filled(
                              style: IconButton.styleFrom(
                                backgroundColor:
                                    (Colors.red[900] ?? Colors.red),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.all(10),
                              ),
                              onPressed: isEnabled ? onPothole : null,
                              icon: const Icon(Icons.warning_amber_rounded),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Pothole',
                          textAlign: TextAlign.center,
                          style:
                              isEnabled
                                  ? Theme.of(context).textTheme.labelSmall
                                  : Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(color: Colors.grey),
                        ),
                        const SizedBox(height: 22),
                      ],
                    ),

                    Column(
                      children: [
                        Tooltip(
                          message: 'Undo last action',
                          child: IconButton.filledTonal(
                            style: IconButton.styleFrom(
                              backgroundColor: scheme.tertiary.withAlpha(60),
                            ),
                            onPressed: isEnabled && enableUndo ? onUndo : null,
                            icon: const Icon(Icons.undo),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Undo action',
                          textAlign: TextAlign.center,
                          style: Theme.of(
                            context,
                          ).textTheme.labelSmall?.copyWith(color: Colors.grey),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BreathingLabelDot extends StatefulWidget {
  final String text;
  final Color color;
  final bool active;
  final bool enabled;
  final VoidCallback? onTap;
  final Color pulseColor;

  const _BreathingLabelDot({
    required this.text,
    required this.color,
    required this.active,
    required this.enabled,
    required this.onTap,
    Color? pulseColor,
  }) : pulseColor = pulseColor ?? Colors.blue;

  @override
  State<_BreathingLabelDot> createState() => _BreathingLabelDotState();
}

class _BreathingLabelDotState extends State<_BreathingLabelDot>
    with SingleTickerProviderStateMixin {
  static const _diameter = 68.0;

  late final AnimationController _ctrl;
  late final Animation<double> _scale;
  bool _disableAnimations = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    );
    _scale = Tween<double>(
      begin: 1.0,
      end: 1.15,
    ).chain(CurveTween(curve: Curves.easeInOut)).animate(_ctrl);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _disableAnimations = MediaQuery.disableAnimationsOf(context);
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant _BreathingLabelDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  void _syncAnimation() {
    final shouldPulse = widget.active && widget.enabled && !_disableAnimations;
    if (shouldPulse && !_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    } else if (!shouldPulse && _ctrl.isAnimating) {
      _ctrl.stop();
      _ctrl.reset();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dot = AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) {
        final isActive = widget.active && widget.enabled;
        final pulseGlowColor =
            isActive ? widget.pulseColor.withAlpha(175) : Colors.transparent;

        return Transform.scale(
          scale: isActive ? _scale.value : 1.0,
          child: Container(
            width: _diameter,
            height: _diameter,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.color,
              border: Border.all(color: Colors.black.withAlpha(100), width: 1),
              boxShadow: [
                // Base shadow for elevation
                BoxShadow(
                  color: Colors.black.withAlpha(125),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
                // Soft reflection (lighter highlight at top)
                BoxShadow(
                  color: Colors.white.withAlpha(125),
                  blurRadius: 3,
                  spreadRadius: -1,
                  offset: const Offset(0, -2),
                ),
                // Breathing glow when active
                if (isActive)
                  BoxShadow(
                    color: pulseGlowColor,
                    blurRadius: 28,
                    spreadRadius: 3,
                  ),
              ],
            ),
          ),
        );
      },
    );

    final label = Text(
      widget.text,
      style: Theme.of(context).textTheme.labelSmall,
    );

    return Opacity(
      opacity: widget.enabled ? 1.0 : 0.5,
      child: GestureDetector(
        onTap: widget.enabled ? widget.onTap : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [dot, const SizedBox(height: 8), label],
        ),
      ),
    );
  }
}
