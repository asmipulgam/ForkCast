import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/common.dart';

void openPrivacy(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => const PrivacyScreen()));

/// The notice from the product document. The contact address and date are
/// still blank there and must be filled in before release.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  static const _sections = [
    ('What we collect', [
      'Your name, email address and Google account ID when you sign in with Google. We never see or store your password.',
      'Your Canvas calendar feed link, if you add it, so we can read assignment due dates. We store it encrypted.',
      'Classes, activities, goals and interests that you add yourself.',
      "Your device's push notification token, so we can send you reminders.",
      'Your location, only if you turn on location sharing. We use it to find your nearest bus stop and to count which dining halls you visit.',
    ]),
    ('What we do not collect', [
      'Grades, course content, messages or files from Canvas.',
      'A history of where you have been. Location pings are deleted within 24 hours; we keep only a count of visits per dining hall.',
    ]),
    ('How we use it', [
      "Only to send you reminders, travel suggestions, dining alerts and event suggestions inside this app. We do not sell your data, show ads or share it with anyone, except the services that run the app (hosting, databases and Google's push notification service) under their own security terms.",
    ]),
    ('Your choices', [
      'Turn location sharing on or off anytime in Settings.',
      'Remove your Canvas link anytime.',
      'Set quiet hours for notifications.',
      'Delete your account in Settings. This removes all of your data within 30 days, including backups.',
    ]),
    ('Contact', ['Questions or requests: [project contact email]. Last updated: [date].']),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: PageList(children: [
            Align(
                alignment: Alignment.centerLeft,
                child: LinkText('Back',
                    size: 15.5, underline: false, onTap: () => Navigator.pop(context))),
            const SizedBox(height: 6),
            Semantics(header: true, child: Text('Privacy notice', style: display(29))),
            const SizedBox(height: 8),
            Text(
                'ForkCast is an independent student project. It is not run by or affiliated with Arizona State University.',
                style: text(15.5)),
            for (final (title, items) in _sections) ...[
              SectionTitle(title),
              for (final i in items)
                Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: items.length == 1
                        ? Text(i, style: text(15.5))
                        : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            ExcludeSemantics(child: Text('•  ', style: text(15.5, color: C.maroon))),
                            Expanded(child: Text(i, style: text(15.5))),
                          ])),
            ],
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: LinkText('Open source licenses',
                  onTap: () => showLicensePage(context: context, applicationName: 'ForkCast')),
            ),
          ]),
        ),
      );
}
