import 'dart:async';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

bool perfNoBackground = false;

class PerfMeter extends StatefulWidget {
  const PerfMeter({super.key, required this.child});
  final Widget child;
  @override
  State<PerfMeter> createState() => _PerfMeterState();
}

class _PerfMeterState extends State<PerfMeter> {
  int frames = 0, fps = 0;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addPersistentFrameCallback((_) { frames++; SchedulerBinding.instance.addPostFrameCallback((_) => SchedulerBinding.instance.scheduleFrame()); });
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() {
        fps = frames;
        frames = 0;
      });
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Stack(textDirection: TextDirection.ltr, children: [
        widget.child,
        Positioned(
          top: 0,
          left: 0,
          child: GestureDetector(
            onTap: () => perfNoBackground = !perfNoBackground,
            child: Container(
              color: const Color(0xFFFFFFFF),
              padding: const EdgeInsets.all(4),
              child: Text('$fps FPS${perfNoBackground ? ' no bg' : ''}',
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF245C49),
                      decoration: TextDecoration.none)),
            ),
          ),
        ),
      ]);
}

