// Plays every talk, so CI runs it when core or the launcher changes and
// every night, not for a change to one talk.
@Tags(["guard"])
library;

import "package:flutter_test/flutter_test.dart";

import "support/costs.dart";
import "support/talk_lists.dart";

void main() => testCosts(flatTalks);
