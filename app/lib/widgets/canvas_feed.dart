import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'common.dart';

/// Null when [value] looks like a Canvas calendar feed, else what to fix. The
/// server makes its own checks; this only catches paste mistakes early.
String? canvasFeedProblem(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null || !uri.hasAuthority || !['https', 'webcal'].contains(uri.scheme)) {
    return 'Paste the whole link, starting with https://';
  }
  if (!uri.path.contains('/feeds/calendars/')) {
    return "That doesn't look like a Canvas calendar feed link.";
  }
  return null;
}

/// Canvas on some phones copies webcal:// links; they are the same feed.
String normalizeFeed(String v) => v.trim().replaceFirst(RegExp('^webcal://'), 'https://');

class CanvasFeedField extends StatelessWidget {
  const CanvasFeedField({super.key, required this.controller, this.error, this.onChanged});
  final TextEditingController controller;
  final String? error;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
              child: Text('Canvas calendar feed link',
                  style: text(13.5, color: C.muted, weight: 800))),
          const SizedBox(height: 7),
          Semantics(
            label: 'Canvas calendar feed link',
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              keyboardType: TextInputType.url,
              autocorrect: false,
              enableSuggestions: false,
              style: text(15),
              decoration: InputDecoration(
                  hintText: 'https://canvas.../feeds/calendars/...', errorText: error),
            ),
          ),
          LinkText('Where do I find it?', onTap: () => _help(context)),
        ],
      );

  void _help(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Find your feed link', style: display(22)),
                const SizedBox(height: 12),
                for (final (i, s) in const [
                  'Open Canvas in a web browser and sign in.',
                  'Choose Calendar from the menu.',
                  'Select Calendar Feed. It is near the bottom on the right.',
                  'Copy the link and paste it here.',
                ].indexed)
                  Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text('${i + 1}. $s', style: text(16))),
                const SizedBox(height: 4),
                Text('Treat the link like a password: anyone who has it can see your due dates. I store it encrypted.',
                    style: text(14, color: C.muted)),
                const SizedBox(height: 18),
                BigButton('Got it', onPressed: () => Navigator.pop(context)),
              ],
            ),
          ),
        ),
      );
}
