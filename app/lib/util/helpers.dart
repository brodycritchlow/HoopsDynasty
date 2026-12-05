import 'dart:math' as math;

/// Ports of functions/general.dart helpers. All randomness goes through one [math.Random]
/// (the original's top-level `random`), injectable so tests can seed it.
class Rng {
  Rng([int? seed]) : r = math.Random(seed);
  final math.Random r;

  int nextInt(int max) => r.nextInt(max);
  double nextDouble() => r.nextDouble();
  bool nextBool() => r.nextBool();

  /// shuffleList: in-place Fisher-Yates, returns the same list.
  List<T> shuffleList<T>(List<T> list) {
    for (var i = list.length - 1; i > 0; i--) {
      final j = r.nextInt(i + 1);
      final t = list[i];
      list[i] = list[j];
      list[j] = t;
    }
    return list;
  }

  /// shuffleListSemi: one bubble pass, each neighbour pair swapped with probability 1/2.
  List<T> shuffleListSemi<T>(List<T> list) {
    for (var i = 0; i < list.length - 1; i++) {
      if (r.nextInt(2) < 1) {
        final t = list[i];
        list[i] = list[i + 1];
        list[i + 1] = t;
      }
    }
    return list;
  }

  /// randomFromList: null for an empty list.
  T? randomFromList<T>(Iterable<T> list) {
    if (list.isEmpty) return null;
    final l = list.toList();
    return l[r.nextInt(l.length)];
  }
}

/// bind(x, lo, hi) = max(min(x, hi), lo)
T bind<T extends num>(T x, T lo, T hi) => math.max(math.min(x, hi), lo);

/// mean: double average.
double mean(List<num> xs) => xs.fold<double>(0.0, (a, b) => a + b) / xs.length;

/// average: rounded mean.
int average(List<num> xs) => mean(xs).round();

num maxOf(List<num> xs) => xs.reduce(math.max);

/// Dart's `num.round()` on an int is the int itself; on a double it rounds half away from zero.
int r0(num x) => x.round();
