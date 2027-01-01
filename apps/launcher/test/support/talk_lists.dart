import "package:launcher/talks.g.dart";
import "package:presentor/presentor.dart";
import "package:presentor_cli/presentor_cli.dart";

final _folder = TalksFolder.find();

final _withSpace = {
  for (final talk in _folder.talks)
    if (_folder.hasSpace(talk)) talk.id,
};

/// The talks that draw 3D, by their id. Their tests need Flutter GPU, which
/// also draws what is flat a little differently.
final talksWithSpace = {
  for (final MapEntry(key: id, value: deck) in talks.entries)
    if (_withSpace.contains(id)) id: deck,
};

/// The talks that draw nothing in 3D, by their id.
final flatTalks = <String, Deck>{
  for (final MapEntry(key: id, value: deck) in talks.entries)
    if (!_withSpace.contains(id)) id: deck,
};
