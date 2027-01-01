// Plays every talk with those in 3D among them, which need Flutter GPU.
@Tags(["guard", "space"])
library;

import "package:flutter_test/flutter_test.dart";
import "package:launcher/talks.g.dart";

import "support/costs.dart";

void main() => testCosts(talks);
