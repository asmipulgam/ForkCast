import 'package:flutter_test/flutter_test.dart';
import 'package:forkcast/core/time.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  testWidgets('sign in, set up and land on Today', (t) async {
    final h = Harness(signedIn: false);
    await h.pump(t);
    await tapText(t, 'Continue with Google');
    expect(find.text("Let's get to know you"), findsOneWidget);

    // A wrong link is caught and setup does not finish.
    await t.enterText(find.byType(TextField), 'https://canvas.asu.edu/courses/1');
    await tapText(t, "Let's go!");
    expect(find.textContaining("doesn't look like"), findsOneWidget);

    await t.enterText(find.byType(TextField), 'https://canvas.asu.edu/feeds/calendars/user_x.ics');
    await tapText(t, 'Not now');
    await tapText(t, 'I bike');
    expect(find.text('Not now. And I bike to class.'), findsOneWidget);
    await tapText(t, 'Art');
    await tapText(t, "Let's go!");

    expect(find.text('Leave by 10:50'), findsOneWidget);
    expect(h.backend.me['location_opt_in'], isFalse);
    expect(h.backend.me['has_bike'], isTrue);
    expect(h.backend.me['canvas_connected'], isTrue);
    expect(h.backend.interests, ['Art']);
  });

  testWidgets('setup can be skipped, leaving location off', (t) async {
    final h = Harness(signedIn: false);
    await h.pump(t);
    await tapText(t, 'Continue with Google');
    await tapText(t, "Let's go!");
    expect(find.text('Morning!'), findsOneWidget);
    expect(h.backend.me['location_opt_in'], isFalse);
    await tapText(t, 'Quests');
    expect(find.text('Connect Canvas'), findsOneWidget);
  });

  testWidgets('completing a quest updates XP and Today', (t) async {
    final h = Harness();
    await h.pump(t);
    expect(find.textContaining("day in 3 things"), findsOneWidget);
    await tapText(t, 'Quests');
    await tapText(t, 'Essay 2 draft');
    expect(find.text('340 / 400 XP'), findsOneWidget);
    expect(find.textContaining('Finished 3 days early'), findsOneWidget);
    expect(h.backend.deadlines.first['done'], isTrue);
    await tapText(t, 'Today');
    expect(find.textContaining("day in 2 things"), findsOneWidget);
  });

  testWidgets('"Plan it" schedules study time', (t) async {
    final h = Harness();
    await h.pump(t);
    await tapText(t, 'Plan it');
    expect(h.backend.activities.last['title'], 'Work on Essay 2');
    await tapText(t, 'Plan');
    expect(find.textContaining('Work on Essay 2', findRichText: true), findsOneWidget);
  });

  testWidgets('"Later" hides the quest card', (t) async {
    await Harness().pump(t);
    await tapText(t, 'Later');
    expect(find.text('Plan it'), findsNothing);
  });

  testWidgets('"Add both" puts both ideas on the plan', (t) async {
    final h = Harness();
    await h.pump(t);
    await tapText(t, 'Plan');
    await tapText(t, 'Add both');
    expect(find.text('Add both'), findsNothing);
    expect(h.backend.activities.map((a) => a['title']),
        containsAll(['Work on Essay 2', 'Clay Club open studio']));
    expect(find.textContaining('Free until', findRichText: true), findsNothing);
  });

  testWidgets('adding a class validates, warns about overlap and shows it', (t) async {
    final h = Harness();
    await h.pump(t);
    await tapText(t, 'Plan');
    await t.tap(find.byIcon(LucideIcons.plus));
    await t.pumpAndSettle();
    await tapText(t, 'Add it');
    expect(find.text('Add the course name.'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'PHY 121');
    await tapText(t, 'Add it');
    expect(find.text('Pick a building.'), findsOneWidget);
    await t.tap(find.byType(DropdownButtonFormField<String>));
    await t.pumpAndSettle();
    await t.tap(find.text('Noble Library').last);
    await t.pumpAndSettle();
    await tapText(t, 'Add it');
    // The default 9:00 slot collides with MAT 243.
    expect(find.text('Added, but PHY 121 overlaps with MAT 243.'), findsOneWidget);
    expect(h.backend.classes.last['rrule'], 'FREQ=WEEKLY;BYDAY=MO');
    expect(find.textContaining('PHY 121', findRichText: true), findsWidgets);
  });

  testWidgets('skipping a class affects only that day', (t) async {
    final h = Harness();
    await h.pump(t);
    await tapText(t, 'Plan');
    await t.tap(find.textContaining('MAT 243', findRichText: true));
    await t.pumpAndSettle();
    await tapText(t, 'Skip just Monday');
    expect(find.textContaining('MAT 243', findRichText: true), findsNothing);
    await tapText(t, 'Wed');
    expect(find.textContaining('MAT 243', findRichText: true), findsOneWidget);
    expect(h.backend.classes, hasLength(3));
  });

  testWidgets('removing an activity asks first, then removes it', (t) async {
    final h = Harness();
    await h.pump(t);
    await tapText(t, 'Plan');
    await t.tap(find.textContaining('Fitness complex', findRichText: true));
    await t.pumpAndSettle();
    await tapText(t, 'Remove');
    expect(find.textContaining('Fitness complex', findRichText: true), findsNothing);
    expect(h.backend.activities, hasLength(1));
  });

  testWidgets('events can be dismissed, liked and added', (t) async {
    final h = Harness();
    await h.pump(t);
    await tapText(t, 'Explore');
    await t.tap(find.byTooltip('Not for me'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Add to my plan'));
    await t.pumpAndSettle();
    expect(h.backend.activities.last['title'], 'Intro to Flutter workshop');
    await t.tap(find.byTooltip('More like this'));
    await t.pumpAndSettle();
    expect(find.textContaining('every side quest', findRichText: true), findsOneWidget);
  });

  testWidgets('students without a bike are never told to bike', (t) async {
    final h = Harness();
    h.backend.me['has_bike'] = false;
    await h.pump(t);
    expect(find.textContaining('Bus 11 min'), findsOneWidget);
    await tapText(t, 'Show my route');
    expect(find.byIcon(LucideIcons.bike), findsNothing);
  });

  testWidgets('after the last class the travel card and page say so', (t) async {
    await Harness(now: fromAz(2027, 1, 11, 21)).pump(t);
    expect(find.text('Evening!'), findsOneWidget);
    expect(find.textContaining('Leave'), findsNothing);
  });

  testWidgets('offline shows saved data with a banner, and a failed change says why', (t) async {
    final h = Harness();
    await h.pump(t);
    await tapText(t, 'Quests');
    h.backend.offline = true;
    await tapText(t, 'Quiz 3');
    expect(find.textContaining("You're offline"), findsOneWidget);
    expect(find.textContaining("can't reach the internet"), findsOneWidget);
    expect(h.backend.deadlines[1]['done'], isFalse);
    await tapText(t, 'Today');
    expect(find.text('Leave by 10:50'), findsOneWidget);
  });

  testWidgets('settings save, and sign out returns to welcome', (t) async {
    final h = Harness();
    await h.pump(t);
    await t.tap(find.byTooltip('Settings'));
    await t.pumpAndSettle();
    await tapText(t, 'Dining heads-ups');
    expect((h.backend.me['nudges'] as Map)['dining'], isFalse);
    expect((h.backend.me['nudges'] as Map)['travel'], isTrue);
    await tapText(t, 'Use my location on campus');
    expect(h.backend.me['location_opt_in'], isFalse);
    await tapText(t, 'Canvas deadlines');
    await tapText(t, 'Remove Canvas link');
    expect(h.backend.me['canvas_connected'], isFalse);
    // Let the confirmation message clear the bottom of the page.
    await t.pump(const Duration(seconds: 4));
    await tapText(t, 'Sign out');
    expect(find.text("Hi, I'm Tine!"), findsOneWidget);
    expect(h.tokens.token, isNull);
  });

  testWidgets('deleting the account needs confirmation', (t) async {
    final h = Harness();
    await h.pump(t);
    await t.tap(find.byTooltip('Settings'));
    await t.pumpAndSettle();
    await tapText(t, 'Delete account');
    await tapText(t, 'Cancel');
    expect(h.tokens.token, isNotNull);
    await tapText(t, 'Delete account');
    await tapText(t, 'Delete everything');
    expect(find.text("Hi, I'm Tine!"), findsOneWidget);
    expect(h.tokens.token, isNull);
  });

  testWidgets('only admins can correct dining hours', (t) async {
    await Harness().pump(t);
    await tapText(t, 'Eat');
    await tapText(t, 'Hassayampa');
    expect(find.text('Save hours'), findsNothing);
  });

  testWidgets('an admin correction reopens a hall', (t) async {
    await Harness(role: 'admin').pump(t);
    await tapText(t, 'Eat');
    await tapText(t, 'Hassayampa');
    await tapText(t, 'Closed all day');
    await tapText(t, 'Save hours');
    expect(find.text('Open now'), findsNWidgets(2));
  });

  testWidgets('every tab meets tap-target, label and contrast guidelines', (t) async {
    final handle = t.ensureSemantics();
    await Harness().pump(t);
    for (final tab in ['Today', 'Quests', 'Plan', 'Eat', 'Explore']) {
      await tapText(t, tab);
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline), reason: tab);
      await expectLater(t, meetsGuideline(textContrastGuideline), reason: tab);
    }
    handle.dispose();
  });

  testWidgets('no overflow at double text size on a small phone', (t) async {
    await Harness().pump(t, size: const Size(320, 640), textScale: 2);
    for (final tab in ['Quests', 'Plan', 'Eat', 'Explore', 'Today']) {
      await tapText(t, tab);
      expect(t.takeException(), isNull, reason: tab);
    }
  });
}
