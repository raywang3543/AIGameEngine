/// Fixed-rate accumulator. Time is in microseconds from a monotonic source.
final class TickClock {
  TickClock(this.rate, this.maxCatchUp, this._previous);

  final int rate, maxCatchUp;
  int _previous, _fraction = 0;
  int droppedTicks = 0;

  int advance(int now) {
    final elapsed = now - _previous;
    if (elapsed <= 0) return 0;
    _previous = now;
    final elapsedTicks = elapsed * rate + _fraction;
    final due = elapsedTicks ~/ Duration.microsecondsPerSecond;
    _fraction = elapsedTicks % Duration.microsecondsPerSecond;
    final steps = due.clamp(0, maxCatchUp);
    droppedTicks += due - steps;
    return steps;
  }
}
