import 'dart:async';

import 'package:flutter/material.dart';
import 'package:halo_apu_mobile/core/utils/date_formatter.dart';

/// Menampilkan teks sapaan berbasis waktu lokal yang otomatis diperbarui
/// saat melewati pergantian waktu atau ketika aplikasi kembali aktif.
class TimeGreetingText extends StatefulWidget {
  final String suffix;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final DateTime Function()? nowProvider;

  const TimeGreetingText({
    super.key,
    this.suffix = ', ada yang bisa dibantu?',
    this.style,
    this.maxLines,
    this.overflow,
    this.nowProvider,
  });

  @override
  State<TimeGreetingText> createState() => _TimeGreetingTextState();
}

class _TimeGreetingTextState extends State<TimeGreetingText>
    with WidgetsBindingObserver {
  late String _greeting;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _greeting = getTimeGreeting(widget.nowProvider?.call());
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _syncGreeting(),
    );
  }

  @override
  void didUpdateWidget(covariant TimeGreetingText oldWidget) {
    super.didUpdateWidget(oldWidget);
    _greeting = getTimeGreeting(widget.nowProvider?.call());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncGreeting();
    }
  }

  void _syncGreeting() {
    final nextGreeting = getTimeGreeting(widget.nowProvider?.call());
    if (nextGreeting != _greeting && mounted) {
      setState(() {
        _greeting = nextGreeting;
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      '$_greeting${widget.suffix}',
      style: widget.style,
      maxLines: widget.maxLines,
      overflow: widget.overflow,
    );
  }
}
