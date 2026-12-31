import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../state/providers.dart';
import '../theme.dart';
import 'eat_screen.dart';
import 'explore_screen.dart';
import 'plan_screen.dart';
import 'quests_screen.dart';
import 'today_screen.dart';

/// The five tabs and the floating navigation bar.
class Shell extends ConsumerWidget {
  const Shell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(tabProvider);
    final offline = ref.watch(offlineProvider);
    final location = ref.watch(locationProvider);
    final optedIn = ref.watch(authProvider.select((a) => a.value?.locationOptIn ?? false));
    optedIn ? location.start() : location.stop();

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          if (offline)
            Semantics(
              liveRegion: true,
              child: Container(
                width: double.infinity,
                color: C.butter,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
                child: Text("You're offline. Showing what I saved last.",
                    textAlign: TextAlign.center,
                    style: text(13.5, color: C.brownText, weight: 800)),
              ),
            ),
          Expanded(
            child: switch (tab) {
              AppTab.today => const TodayScreen(),
              AppTab.quests => const QuestsScreen(),
              AppTab.plan => const PlanScreen(),
              AppTab.eat => const EatScreen(),
              AppTab.explore => const ExploreScreen(),
            },
          ),
        ]),
      ),
      bottomNavigationBar: _NavBar(tab),
    );
  }
}

class _NavBar extends ConsumerWidget {
  const _NavBar(this.current);
  final AppTab current;

  static const _items = {
    AppTab.today: (LucideIcons.house, 'Today'),
    AppTab.quests: (LucideIcons.flag, 'Quests'),
    AppTab.plan: (LucideIcons.calendar, 'Plan'),
    AppTab.eat: (LucideIcons.utensils, 'Eat'),
    AppTab.explore: (LucideIcons.compass, 'Explore'),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) => SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Material(
          color: C.ink,
          borderRadius: BorderRadius.circular(25),
          child: Padding(
            padding: const EdgeInsets.all(8),
            // Labels stop growing at 1.3x so five tabs still fit; screen
            // readers get the full label either way.
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Row(children: [
                for (final MapEntry(key: tab, value: (icon, label)) in _items.entries)
                  Expanded(
                    child: Semantics(
                      selected: tab == current,
                      button: true,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => ref.read(tabProvider.notifier).go(tab),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                              color: tab == current ? C.gold : C.gold.withValues(alpha: 0),
                              borderRadius: BorderRadius.circular(18)),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Icon(icon, size: 19, color: tab == current ? C.ink : C.onInkMuted),
                            const SizedBox(height: 2),
                            Text(label,
                                maxLines: 1,
                                overflow: TextOverflow.fade,
                                softWrap: false,
                                style: text(11.5,
                                    weight: 800,
                                    color: tab == current ? C.ink : C.onInkMuted)),
                          ]),
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      );
}
