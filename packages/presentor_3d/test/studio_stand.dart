import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/engine.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/src/render/engine.dart";
import "package:presentor_3d/src/render/space_view.dart";

/// The slide with its handles, changed as Studio does it.
class StudioStand extends StatefulWidget {
  const StudioStand(
    this.slide, {
    this.stage = 1,
    this.saved = const {},
    this.settings = const [],
    super.key,
  });

  final Slide slide;

  /// The knobs whose lines of the settings lie at the top left of the slide.
  final List<Knob<Object>> settings;

  final int stage;
  final Map<String, Object> saved;

  @override
  State<StudioStand> createState() => StudioStandState();
}

class StudioStandState extends State<StudioStand> {
  late final _deck = Deck(
    title: "Studio",
    designSize: const Size(960, 540),
    credit: false,
    slides: [widget.slide],
  );

  /// Has the settings live on when a change builds the slide anew, as the ones
  /// of Studio do, which stand beside it.
  final _settings = GlobalKey();

  late final saved = {...widget.saved};
  int kept = 0;

  Overrides get _overrides => Overrides({
    for (final MapEntry(key: name, :value) in saved.entries)
      StudioSetting.knob.on(name): value,
  });

  KnobValues _values(Knob<Object> knob) =>
      KnobValues.saved([knob], (knob) => saved[knob.name]);

  T read<T extends Object>(Knob<T> knob) => _values(knob).read(knob);

  KnobEdit<KnobValues> _edit(Knob<Object> knob) => KnobEdit(
    label: knob.label,
    value: () => _values(knob),
    original: KnobValues.new,
    onChange: (next) => setState(() => saved[knob.name] = next.savedOf(knob)),
    onDone: () => kept++,
    onCancel: () {},
  );

  @override
  Widget build(BuildContext context) => LiveMode(
    enabled: false,
    child: _deck.buildSlide(
      context,
      0,
      stage: widget.stage,
      overrides: _overrides,
      overlay: Stack(
        fit: StackFit.expand,
        children: [
          KnobHandles(
            controls: {
              for (final knob in widget.slide.controls.cast<Knob<Object>>())
                knob: _edit(knob),
            },
          ),
          if (widget.settings.isNotEmpty)
            Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 300,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: 300,
                    child: Material(
                      key: _settings,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final knob in widget.settings)
                            knob.build(context, _edit(knob)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// The grip that does [name], or the one that moves the value called that.
Finder gripOf(String name) => find.byWidgetPredicate(
  (widget) =>
      widget is KnobGrip && (widget.action ?? widget.edit.spoken) == name,
  description: "the grip $name",
);

Finder _dotOf(String name) =>
    find.descendant(of: gripOf(name), matching: find.byType(CustomPaint));

extension StudioStands on WidgetTester {
  Future<StudioStandState> stand(
    Slide slide, {
    int stage = 1,
    Map<String, Object> saved = const {},
    List<Knob<Object>> settings = const [],
  }) async {
    view
      ..physicalSize = const Size(960, 540)
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
    await runAsync(() async {
      await Engine.load();
      await pumpWidget(
        MaterialApp(
          home: StudioStand(
            slide,
            stage: stage,
            saved: saved,
            settings: settings,
          ),
        ),
      );
    });
    await rest();
    return state(find.byType(StudioStand));
  }

  /// Lets the handles follow the slide.
  Future<void> rest() async {
    for (var frame = 0; frame < 4; frame++) {
      await pump(16.ms);
    }
  }

  Offset dot(String name) => getCenter(_dotOf(name));

  Future<void> pull(String name, Offset by) async {
    await dragFrom(dot(name), by);
    await rest();
  }

  RenderSpace get space =>
      RenderSpace.of(renderObject(find.byType(StudioStand)))!;
}
