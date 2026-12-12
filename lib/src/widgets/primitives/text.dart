import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

/// A [Text] that shows the current value of a string [signal].
///
/// An empty value is replaced by [placeholder], a single space by default, so
/// the text keeps its line height while the signal starts from an empty
/// string. To type text, use [LetterText], which types it where it ends. Pass an empty [placeholder] to collapse
/// instead.
class SignaledText extends ConsumerWidget {
  /// Creates a text that follows [signal].
  const SignaledText(
    this.signal, {
    this.style,
    this.placeholder = " ",
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.softWrap,
    super.key,
  });

  /// The text shown.
  final Signal<String> signal;

  /// The style of the text.
  final TextStyle? style;

  /// What is shown while the value is empty, see [SignaledText].
  final String placeholder;

  /// How the text is aligned.
  final TextAlign? textAlign;

  /// The most lines the text may take.
  final int? maxLines;

  /// How text that does not fit ends.
  final TextOverflow? overflow;

  /// Whether the text wraps at the end of a line.
  final bool? softWrap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = ref.watch(signal);
    return Text(
      text.isEmpty ? placeholder : text,
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
      softWrap: softWrap,
    );
  }
}
