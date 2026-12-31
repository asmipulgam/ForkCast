import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../state/providers.dart';
import '../theme.dart';
import '../widgets/art.dart';
import '../widgets/common.dart';
import 'privacy_screen.dart';

class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});
  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  bool _busy = false;

  Future<void> _signIn() async {
    setState(() => _busy = true);
    await attempt(context, () => ref.read(authProvider.notifier).signIn());
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    const side = EdgeInsets.symmetric(horizontal: 28);
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                        padding: const EdgeInsets.fromLTRB(28, 14, 28, 36),
                        child: Text('ForkCast', style: display(22, color: C.maroon))),
                    const DesertScene(),
                    const SizedBox(height: 8),
                    Container(
                      margin: side,
                      padding: const EdgeInsets.fromLTRB(21, 20, 21, 20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: C.ink, width: 2),
                        borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(26),
                            topRight: Radius.circular(26),
                            bottomRight: Radius.circular(26),
                            bottomLeft: Radius.circular(7)),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Semantics(header: true, child: Text("Hi, I'm Tine!", style: display(28))),
                        const SizedBox(height: 5),
                        Text(
                            "I'll watch your deadlines, your bus and your favorite dining hall, so you can just enjoy campus.",
                            style: text(17, height: 1.45)),
                      ]),
                    ),
                    const Spacer(),
                    const SizedBox(height: 24),
                    Padding(
                      padding: side,
                      child: BigButton('Continue with Google',
                          icon: const GoogleG(), busy: _busy, onPressed: _signIn),
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: side,
                      child: Text(
                          'I never see your password, and location stays off until you say so.',
                          textAlign: TextAlign.center,
                          style: text(13.5, color: C.muted)),
                    ),
                    Center(
                        child: LinkText('How I use your data', onTap: () => openPrivacy(context))),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(28, 2, 28, 18),
                      child: Text('Independent student project, not affiliated with ASU.',
                          textAlign: TextAlign.center, style: text(12.5, color: C.muted)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
