import "package:presentor/presentor.dart";

/// Helpers on lists.
extension ListX<T> on List<T> {
  /// Every valid index of this list, from 0.
  List<int> get indices => List.generate(length, (index) => index);
}

/// Helpers on iterables.
extension IterableX<T> on Iterable<T> {
  /// A random element, or `null` when empty.
  T? randomOrNull() {
    if (isEmpty) return null;
    return elementAt(random.nextInt(length));
  }

  /// A random element; throws when empty.
  T randomElement() {
    if (isEmpty) throw Exception("List is empty");
    return elementAt(random.nextInt(length));
  }
}

/// Helpers on whole numbers.
extension IntExtension on int {
  /// The numbers from 0 up to, but not including, this one.
  List<int> get indices => List.generate(this, (index) => index);
}
