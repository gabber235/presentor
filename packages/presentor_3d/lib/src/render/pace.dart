/// How finely the solids are drawn: on a slower card their picture gets
/// fewer dots than the screen has, while everything flat stays sharp.
class Pace {
  Pace._();

  /// The one pace of the app: a card is as fast for every space.
  static final Pace shared = Pace._();

  /// The dots of the picture for each dot of the screen, along one side.
  double dots = 1;
}
