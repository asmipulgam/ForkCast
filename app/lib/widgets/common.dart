import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/api.dart';
import '../theme.dart';
import 'art.dart';

/// Horizontal page margin.
const gutter = 18.0;

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.color = Colors.white,
    this.border,
    this.borderWidth = 1.5,
    this.padding = const EdgeInsets.all(18),
    this.radius = 22,
    this.onTap,
  });
  final Widget child;
  final Color color;
  final Color? border;
  final double borderWidth, radius;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: border == null
            ? BorderSide.none
            : BorderSide(color: border!, width: borderWidth),
      ),
      child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    );
  }
}

/// White text on maroon and so on; the full-width button at the bottom.
class BigButton extends StatelessWidget {
  const BigButton(this.label,
      {super.key, required this.onPressed, this.color = C.maroon, this.icon, this.busy = false});
  final String label;
  final VoidCallback? onPressed;
  final Color color;
  final Widget? icon;
  final bool busy;

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: busy ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          disabledBackgroundColor: color.withValues(alpha: .55),
          disabledForegroundColor: Colors.white,
          minimumSize: const Size.fromHeight(57),
          shape: const StadiumBorder(),
          textStyle: text(18, weight: 800),
        ),
        child: busy
            ? const SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(
                    strokeWidth: 3, color: Colors.white, semanticsLabel: 'Working'))
            : Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[icon!, const SizedBox(width: 12)],
                Flexible(child: Text(label, textAlign: TextAlign.center)),
              ]),
      );
}

/// The small rounded buttons inside cards.
class PillButton extends StatelessWidget {
  const PillButton(this.label,
      {super.key,
      required this.onPressed,
      this.fill = Colors.white,
      this.ink = C.ink,
      this.outline,
      this.selected});
  final String label;
  final VoidCallback? onPressed;
  final Color fill, ink;
  final Color? outline;

  /// Set for a pill that acts as a choice, so screen readers announce it.
  final bool? selected;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        child: TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            backgroundColor: fill,
            foregroundColor: ink,
            disabledForegroundColor: ink.withValues(alpha: .5),
            minimumSize: const Size(48, 36),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 6),
            tapTargetSize: MaterialTapTargetSize.padded,
            visualDensity: VisualDensity.standard,
            shape: StadiumBorder(
                side: outline == null
                    ? BorderSide.none
                    : BorderSide(color: outline!, width: 2)),
            textStyle: text(14.5, weight: 800),
          ),
          child: Text(label),
        ),
      );
}

/// A small colored label such as "+40 XP" or "Closed".
class Tag extends StatelessWidget {
  const Tag(this.label, {super.key, this.fill = C.butter, this.ink = C.brownText});
  final String label;
  final Color fill, ink;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
        decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(12)),
        child: Text(label, style: text(12.5, color: ink, weight: 800)),
      );
}

/// Something Tine says.
class TineBubble extends StatelessWidget {
  const TineBubble({super.key, required this.child, this.sad = false});
  TineBubble.rich(List<InlineSpan> spans, {super.key, this.sad = false})
      : child = Text.rich(TextSpan(children: spans, style: text(15)));
  final Widget child;
  final bool sad;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Padding(
              padding: const EdgeInsets.only(left: 3, right: 11, bottom: 2),
              child: Tine(size: 30, sad: sad)),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(15, 11, 13, 11),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: C.line, width: 1.5),
                borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(20),
                    topRight: Radius.circular(20),
                    bottomRight: Radius.circular(20),
                    bottomLeft: Radius.circular(5)),
              ),
              child: child,
            ),
          ),
        ],
      );
}

TextSpan bold(String s) => TextSpan(text: s, style: text(15, weight: 800));

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.label, {super.key});
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 17, bottom: 10),
        child: Semantics(header: true, child: Text(label, style: display(17))),
      );
}

class Overline extends StatelessWidget {
  const Overline(this.label, {super.key, this.color = C.gold});
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Text(label.toUpperCase(),
      semanticsLabel: label, style: text(13, color: color, weight: 800));
}

class LinkText extends StatelessWidget {
  const LinkText(this.label, {super.key, required this.onTap, this.underline = true, this.size = 13.5});
  final String label;
  final VoidCallback onTap;
  final bool underline;
  final double size;
  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: C.maroon,
          padding: EdgeInsets.zero,
          minimumSize: const Size(44, 40),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
          alignment: Alignment.centerLeft,
          textStyle: text(size, weight: 800).copyWith(
              decoration: underline ? TextDecoration.underline : null),
        ),
        child: Text(label),
      );
}

/// Shows loading, error-with-retry or data. Keeps old data while refreshing.
class Loadable<T> extends StatelessWidget {
  const Loadable(this.value, {super.key, required this.onRetry, required this.builder});
  final AsyncValue<T> value;
  final VoidCallback onRetry;
  final Widget Function(T data) builder;

  @override
  Widget build(BuildContext context) {
    if (value.hasValue) return builder(value.value as T);
    if (value.hasError) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(children: [
          TineBubble(sad: true, child: Text(messageFor(value.error!), style: text(15.5))),
          const SizedBox(height: 14),
          PillButton('Try again', onPressed: onRetry, fill: C.maroon, ink: Colors.white),
        ]),
      );
    }
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 60),
      child: Center(
          child: CircularProgressIndicator(color: C.maroon, semanticsLabel: 'Loading')),
    );
  }
}

String messageFor(Object e) =>
    e is ApiException ? e.message : 'Something went wrong. Try again in a bit.';

void say(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
        content: Text(message), duration: const Duration(seconds: 3)));
}

/// Runs a change, reporting success or failure. Returns whether it worked.
Future<bool> attempt(BuildContext context, Future<void> Function() f, {String? done}) async {
  try {
    await f();
    if (done != null && context.mounted) say(context, done);
    return true;
  } catch (e) {
    if (context.mounted) say(context, messageFor(e));
    return false;
  }
}

/// Scrolling page body with the standard margins.
class PageList extends StatelessWidget {
  const PageList({super.key, required this.children, this.onRefresh, this.bottom = 24});
  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  final double bottom;
  @override
  Widget build(BuildContext context) {
    final list = SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(gutter, 14, gutter, bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
    return onRefresh == null
        ? list
        : RefreshIndicator(color: C.maroon, onRefresh: onRefresh!, child: list);
  }
}
