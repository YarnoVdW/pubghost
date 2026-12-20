import 'dart:async';
import 'dart:io';

class Spinner {
  final List<String> _frames = [
    '⠋',
    '⠙',
    '⠹',
    '⠸',
    '⠼',
    '⠴',
    '⠦',
    '⠧',
    '⠇',
    '⠏'
  ];
  final String message;

  /// Where the spinner is drawn. Use [stderr] when stdout carries a report.
  final IOSink sink;

  /// Whether [stop] erases the spinner line instead of leaving it for the
  /// check's output to follow on the same line.
  final bool clearOnStop;

  Timer? _timer;
  int _index = 0;

  Spinner(this.message, {IOSink? sink, this.clearOnStop = false})
      : sink = sink ?? stdout;

  void start() {
    sink.write('$message ');
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      sink.write('\r$message ${_frames[_index]}');
      _index = (_index + 1) % _frames.length;
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    if (clearOnStop) sink.write('\r\x1B[2K');
  }
}
