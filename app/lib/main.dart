import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/setup_screen.dart';
import 'screens/shell.dart';
import 'screens/welcome_screen.dart';
import 'state/providers.dart';
import 'theme.dart';
import 'widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final (name, file) in [('Nunito', 'Nunito-OFL'), ('Fredoka One', 'FredokaOne-LICENSE')]) {
      yield LicenseEntryWithLineBreaks(
          [name], await rootBundle.loadString('assets/fonts/$file.txt'));
    }
  });
  final prefs = await SharedPreferences.getInstance();
  runApp(ProviderScope(
    retry: (_, _) => null, // Screens offer their own "Try again".
    overrides: [prefsProvider.overrideWithValue(prefs)],
    child: const ForkCastApp(),
  ));
}

class ForkCastApp extends StatelessWidget {
  const ForkCastApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'ForkCast',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        // Phone-width column when previewed in a desktop browser.
        builder: (context, child) => AnnotatedRegion(
          value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
          child: ColoredBox(
            color: C.track,
            child: Center(
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: ClipRect(child: child)),
            ),
          ),
        ),
        home: const _Gate(),
      );
}

/// Picks welcome, setup or the app itself from the sign-in state.
class _Gate extends ConsumerWidget {
  const _Gate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Close any pushed page (settings, privacy) when the session ends.
    ref.listen(authProvider, (before, after) {
      if (before?.value != null && after.hasValue && after.value == null) {
        Navigator.of(context).popUntil((r) => r.isFirst);
      }
    });
    final auth = ref.watch(authProvider);
    if (!auth.hasValue) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(gutter),
            child: Loadable(auth,
                onRetry: () => ref.invalidate(authProvider),
                builder: (_) => const SizedBox()),
          ),
        ),
      );
    }
    final me = auth.value;
    if (me == null) return const WelcomeScreen();
    return me.setupComplete ? const Shell() : const SetupScreen();
  }
}
