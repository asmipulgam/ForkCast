import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

Paint _fill(Color c) => Paint()..color = c;
Paint _stroke(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;
Path _poly(List<Offset> p) => Path()..addPolygon(p, true);

/// Tine, the ForkCast mascot. Decorative, so hidden from screen readers.
class Tine extends StatelessWidget {
  const Tine({super.key, this.size = 34, this.sad = false, this.scarf = false});
  final double size;
  final bool sad, scarf;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
      child: CustomPaint(
          size: Size(size, size * (scarf ? 1.33 : 1.2)),
          painter: _TinePainter(sad, scarf)));
}

class _TinePainter extends CustomPainter {
  _TinePainter(this.sad, this.scarf);
  final bool sad, scarf;

  @override
  void paint(Canvas canvas, Size s) => paintTine(canvas, s.width, sad: sad, scarf: scarf);

  @override
  bool shouldRepaint(_TinePainter o) => o.sad != sad || o.scarf != scarf;
}

/// Draws Tine in a box [w] wide, on a 100-unit grid.
void paintTine(Canvas canvas, double w, {bool sad = false, bool scarf = false}) {
  canvas.save();
  canvas.scale(w / 100);
  for (final (x, y) in [(33.5, 11.0), (50.0, 4.5), (66.5, 11.0)]) {
    canvas.drawLine(Offset(x, y), Offset(x, 30), _stroke(C.maroon, scarf ? 8.5 : 6.5));
  }
  final body = RRect.fromRectAndRadius(
      const Rect.fromLTRB(2, 24, 98, 118), const Radius.circular(44));
  canvas.drawRRect(body, _fill(C.gold));
  canvas.drawRRect(body, _stroke(C.maroon, scarf ? 4 : 3.4));

  final eyeY = scarf ? 63.0 : 64.0, dx = scarf ? 16.5 : 18.0;
  for (final x in [50 - dx, 50 + dx]) {
    canvas.drawCircle(Offset(x, eyeY), scarf ? 8.2 : 6.8, _fill(C.ink));
    if (scarf) canvas.drawCircle(Offset(x + 3, eyeY - 3), 2.7, _fill(Colors.white));
  }
  if (scarf) {
    for (final x in [17.5, 82.5]) {
      canvas.drawCircle(Offset(x, 77), 7, _fill(C.rose));
    }
  }
  final my = scarf ? 77.5 : 84.0;
  final mouth = sad
      ? (Path()
        ..moveTo(39, 91)
        ..quadraticBezierTo(50, 81, 61, 91))
      : (Path()
        ..moveTo(37.5, my)
        ..quadraticBezierTo(50, my + 13, 62.5, my));
  canvas.drawPath(mouth, _stroke(C.ink, 5.5));

  if (scarf) {
    const band = Rect.fromLTRB(3, 91.5, 96.5, 109.5);
    canvas.drawRRect(RRect.fromRectAndRadius(band, const Radius.circular(9)), _fill(C.maroon));
    for (final x in [19.0, 37.0, 56.0, 74.5]) {
      canvas.drawRect(Rect.fromLTWH(x, 91.5, 4.6, 18), _fill(C.gold));
    }
    canvas.save();
    canvas.translate(75, 101);
    canvas.rotate(-0.2);
    canvas.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(-9, 0, 18, 33), const Radius.circular(6)),
        _fill(C.maroon));
    canvas.restore();
  }
  canvas.restore();
}

void _bird(Canvas c, Offset at, double w) => c.drawPath(
    Path()
      ..moveTo(at.dx - w, at.dy + 4)
      ..quadraticBezierTo(at.dx - w * .45, at.dy - 5, at.dx, at.dy + 4)
      ..quadraticBezierTo(at.dx + w * .45, at.dy - 5, at.dx + w, at.dy + 4),
    _stroke(C.maroon, 4));

/// A saguaro whose trunk is [w] wide, standing with its base at [base].
void _cactus(Canvas c, Offset base, double w, double h) {
  final p = _stroke(C.green, w);
  final arm = _stroke(C.green, w * .6);
  c.drawLine(base.translate(0, -w / 2), base.translate(0, -h + w / 2), p);
  c.drawPath(
      Path()
        ..moveTo(base.dx, base.dy - h * .53)
        ..lineTo(base.dx - w * 1.2, base.dy - h * .53)
        ..lineTo(base.dx - w * 1.2, base.dy - h * .76),
      arm);
  c.drawPath(
      Path()
        ..moveTo(base.dx, base.dy - h * .64)
        ..lineTo(base.dx + w * 1.25, base.dy - h * .64)
        ..lineTo(base.dx + w * 1.25, base.dy - h * .84),
      arm);
}

/// The desert sunrise on the welcome screen, with Tine in front of the sun.
class DesertScene extends StatelessWidget {
  const DesertScene({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
        image: true,
        label: 'Tine, a smiling yellow fork mascot in a scarf, in the desert at sunrise',
        child: AspectRatio(
            aspectRatio: 724 / 520, child: CustomPaint(painter: _DesertPainter())),
      );
}

class _DesertPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 724);
    c.translate(0, -221);
    c.clipRect(const Rect.fromLTWH(0, 221, 724, 520));
    c.drawCircle(const Offset(362, 461), 222, _fill(C.sun));
    c.drawCircle(const Offset(594, 272), 41, _fill(C.pink));
    _bird(c, const Offset(130, 291), 23);
    _bird(c, const Offset(576, 388), 19);
    c.drawPath(
        _poly(const [
          Offset(0, 613), Offset(130, 503), Offset(227, 569), Offset(340, 480),
          Offset(468, 558), Offset(566, 497), Offset(724, 597), Offset(724, 741), Offset(0, 741),
        ]),
        _fill(C.pink));
    c.drawPath(
        _poly(const [
          Offset(0, 651), Offset(110, 594), Offset(241, 640), Offset(385, 588),
          Offset(538, 629), Offset(724, 595), Offset(724, 741), Offset(0, 741),
        ]),
        _fill(C.rose));
    c.drawPath(
        Path()
          ..moveTo(0, 681)
          ..quadraticBezierTo(362, 622, 724, 681)
          ..lineTo(724, 741)
          ..lineTo(0, 741)
          ..close(),
        _fill(C.sand));
    _cactus(c, const Offset(109.5, 681), 33, 186);
    _cactus(c, const Offset(624, 689), 22, 123);
    c.drawPath(
        Path()
          ..moveTo(553, 681)
          ..quadraticBezierTo(544, 560, 572, 472),
        _stroke(C.brown, 13));
    for (final (dx, dy, a) in [(-38.0, -4.0, .2), (38.0, -4.0, -.2), (-18.0, -30.0, -.95), (18.0, -30.0, .95)]) {
      c.save();
      c.translate(572 + dx, 471 + dy);
      c.rotate(a);
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: dy < -10 ? 62 : 80, height: 28), _fill(C.palm));
      c.restore();
    }
    c.save();
    c.translate(270, 374);
    paintTine(c, 184, scarf: true);
    c.restore();
  }

  @override
  bool shouldRepaint(_) => false;
}

/// The small landscape behind the message at the top of Today.
class HorizonPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    // Drawn on the design's 657 x 156 banner and pinned to the bottom right.
    // It keeps its size when large text makes the banner taller.
    const k = 84 / 156;
    c.translate(s.width - 657 * k, s.height - 84);
    c.scale(k);
    c.drawCircle(const Offset(541, 111), 65, _fill(C.paleSun));
    _bird(c, const Offset(460, 39), 15);
    c.drawPath(
        _poly(const [
          Offset(279, 156), Offset(372, 97), Offset(427, 124), Offset(520, 75),
          Offset(607, 121), Offset(657, 91), Offset(657, 156),
        ]),
        _fill(C.pink));
    c.drawPath(
        _poly(const [
          Offset(335, 156), Offset(427, 123), Offset(539, 145), Offset(657, 119), Offset(657, 156),
        ]),
        _fill(C.rose));
    _cactus(c, const Offset(607, 158), 19, 95);
  }

  @override
  bool shouldRepaint(_) => false;
}

/// Pottery for Art events, a laptop for Tech, a sunrise for everything else.
class EventArt extends StatelessWidget {
  const EventArt(this.interest, {super.key});
  final String? interest;
  @override
  Widget build(BuildContext context) =>
      ExcludeSemantics(child: CustomPaint(painter: _EventPainter(interest)));
}

class _EventPainter extends CustomPainter {
  _EventPainter(this.interest);
  final String? interest;

  @override
  void paint(Canvas c, Size s) {
    c.clipRect(Offset.zero & s);
    c.drawColor(C.maroon, BlendMode.src);
    c.scale(s.width / 651);
    final h = s.height / (s.width / 651);
    c.drawCircle(const Offset(557, 37), 86, _fill(C.maroonLight));
    c.translate(0, h - 246);
    switch (interest) {
      case 'Art':
        c.drawPath(
            Path()
              ..moveTo(98, 95)
              ..cubicTo(112, 140, 90, 145, 90, 182)
              ..cubicTo(90, 210, 106, 220, 122, 220)
              ..lineTo(145, 220)
              ..cubicTo(161, 220, 177, 210, 177, 182)
              ..cubicTo(177, 145, 155, 140, 169, 95)
              ..close(),
            _fill(C.gold));
        c.drawRRect(
            RRect.fromLTRBR(89, 82, 178, 100, const Radius.circular(9)), _fill(C.butter));
        c.drawPath(
            Path()
              ..moveTo(267, 123)
              ..lineTo(304, 123)
              ..cubicTo(304, 158, 325, 160, 325, 188)
              ..cubicTo(325, 210, 312, 220, 298, 220)
              ..lineTo(273, 220)
              ..cubicTo(259, 220, 246, 210, 246, 188)
              ..cubicTo(246, 160, 267, 158, 267, 123)
              ..close(),
            _fill(C.pink));
        c.drawOval(const Rect.fromLTRB(367, 165, 508, 223), _fill(C.butter));
        c.drawArc(const Rect.fromLTRB(390, 144, 486, 228), math.pi, math.pi, true, _fill(C.gold));
      case 'Tech':
        c.drawRRect(
            RRect.fromLTRBR(200, 88, 420, 204, const Radius.circular(14)), _fill(C.butter));
        c.drawRRect(
            RRect.fromLTRBR(214, 102, 406, 194, const Radius.circular(8)), _fill(C.ink));
        c.drawRRect(
            RRect.fromLTRBR(168, 204, 452, 222, const Radius.circular(9)), _fill(C.gold));
        for (final (y, w, col) in [(120.0, 80.0, C.gold), (142.0, 130.0, C.pink), (164.0, 100.0, C.butter)]) {
          c.drawLine(Offset(236, y), Offset(236 + w, y), _stroke(col, 9));
        }
      default:
        c.drawCircle(const Offset(300, 180), 70, _fill(C.gold));
        c.drawPath(
            _poly(const [
              Offset(0, 246), Offset(120, 130), Offset(230, 200), Offset(380, 110),
              Offset(520, 205), Offset(651, 150), Offset(651, 246),
            ]),
            _fill(C.pink));
        c.drawPath(
            _poly(const [
              Offset(0, 246), Offset(0, 215), Offset(170, 185), Offset(400, 222),
              Offset(651, 190), Offset(651, 246),
            ]),
            _fill(C.rose));
        _cactus(c, const Offset(110, 246), 20, 105);
    }
  }

  @override
  bool shouldRepaint(_EventPainter o) => o.interest != interest;
}

/// Small food picture for a dining hall card.
class FoodIcon extends StatelessWidget {
  const FoodIcon(this.kind, {super.key});
  final String kind;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
      child: CustomPaint(size: const Size.square(36), painter: _FoodPainter(kind)));
}

class _FoodPainter extends CustomPainter {
  _FoodPainter(this.kind);
  final String kind;

  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 66);
    final ink = _stroke(C.ink, 4);
    switch (kind) {
      case 'pizza':
        final slice = Path()
          ..moveTo(4, 14)
          ..quadraticBezierTo(33, -4, 62, 14)
          ..lineTo(34, 63)
          ..close();
        c.drawPath(slice, _fill(C.sun));
        c.save();
        c.clipPath(slice);
        c.drawOval(const Rect.fromLTRB(0, -10, 66, 14), _fill(C.sand));
        c.restore();
        c.drawPath(slice, ink);
        for (final o in const [Offset(24, 23), Offset(42, 29), Offset(32, 44)]) {
          c.drawCircle(o, 5.5, _fill(const Color(0xFFC43B2A)));
        }
      case 'burger':
        c.drawRRect(RRect.fromLTRBR(5, 50, 61, 60, const Radius.circular(5)), _fill(C.sand));
        c.drawRRect(RRect.fromLTRBR(5, 50, 61, 60, const Radius.circular(5)), ink);
        c.drawLine(const Offset(7, 44), const Offset(59, 44), _stroke(C.maroon, 8));
        c.drawLine(const Offset(5, 34), const Offset(61, 34), _stroke(C.green, 8));
        final bun = Path()
          ..moveTo(5, 27)
          ..cubicTo(5, 0, 61, 0, 61, 27)
          ..close();
        c.drawPath(bun, _fill(C.sand));
        c.drawPath(bun, ink);
      case 'mug':
        const g = Color(0xFF877A74);
        final p = _stroke(g, 4);
        c.drawArc(const Rect.fromLTRB(42, 30, 63, 48), -math.pi / 2, math.pi, false, p);
        final mug = RRect.fromLTRBAndCorners(8, 24, 49, 62,
            topLeft: const Radius.circular(3),
            topRight: const Radius.circular(3),
            bottomLeft: const Radius.circular(12),
            bottomRight: const Radius.circular(12));
        c.drawRRect(mug, _fill(const Color(0xFFDCCFC9)));
        c.drawRRect(mug, p);
        for (final x in [22.0, 34.0]) {
          c.drawPath(
              Path()
                ..moveTo(x, 16)
                ..quadraticBezierTo(x - 5, 11, x, 7)
                ..quadraticBezierTo(x + 3, 4, x, 1),
              _stroke(const Color(0xFFBDB0AA), 3.5));
        }
      default:
        c.drawLine(const Offset(36, 26), const Offset(48, 2), _stroke(C.brown, 3.5));
        c.drawLine(const Offset(42, 28), const Offset(60, 5), _stroke(C.brown, 3.5));
        c.drawCircle(const Offset(35, 24), 8, _fill(C.rose));
        c.drawCircle(const Offset(20, 28), 8, _fill(C.green));
        c.drawCircle(const Offset(49, 28), 8, _fill(const Color(0xFFFF7A3D)));
        final bowl = Path()
          ..moveTo(3, 33)
          ..lineTo(63, 33)
          ..cubicTo(63, 68, 3, 68, 3, 33)
          ..close();
        c.drawPath(bowl, _fill(C.gold));
        c.drawPath(bowl, ink);
    }
  }

  @override
  bool shouldRepaint(_FoodPainter o) => o.kind != kind;
}

/// Artwork for a quest badge: early_bird, streak, trophy or locked.
class BadgeArt extends StatelessWidget {
  const BadgeArt(this.kind, {super.key, this.size = 38});
  final String kind;
  final double size;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
      child: CustomPaint(size: Size.square(size), painter: _BadgePainter(kind)));
}

class _BadgePainter extends CustomPainter {
  _BadgePainter(this.kind);
  final String kind;

  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 70);
    switch (kind) {
      case 'streak':
        c.drawCircle(const Offset(35, 35), 32, _fill(const Color(0xFFFFE0D1)));
        paintFlame(c, const Rect.fromLTRB(16, 6, 54, 62));
      case 'trophy':
        final m = _stroke(C.maroon, 4.5);
        c.drawArc(const Rect.fromLTRB(5, 12, 30, 34), math.pi / 2, math.pi, false, m);
        c.drawArc(const Rect.fromLTRB(40, 12, 65, 34), -math.pi / 2, math.pi, false, m);
        final cup = Path()
          ..moveTo(18, 7)
          ..lineTo(52, 7)
          ..lineTo(52, 24)
          ..cubicTo(52, 48, 18, 48, 18, 24)
          ..close();
        c.drawPath(cup, _fill(C.gold));
        c.drawPath(cup, m);
        c.drawLine(const Offset(35, 43), const Offset(35, 55), _stroke(C.maroon, 7));
        c.drawRRect(
            RRect.fromLTRBR(19, 54, 51, 66, const Radius.circular(4)), _fill(C.maroon));
      case 'early_bird':
        c.drawPath(
            _poly(const [Offset(20, 0), Offset(32, 0), Offset(39, 18), Offset(27, 20)]), _fill(C.maroon));
        c.drawPath(
            _poly(const [Offset(50, 0), Offset(38, 0), Offset(31, 18), Offset(43, 20)]), _fill(C.maroon));
        c.drawCircle(const Offset(35, 43), 24, _fill(C.gold));
        c.drawCircle(const Offset(35, 43), 24, _stroke(C.maroon, 4.5));
        c.drawCircle(const Offset(35, 43), 11, _fill(C.butter));
        c.drawPath(
            Path()
              ..moveTo(29, 42)
              ..lineTo(35, 36)
              ..lineTo(41, 42),
            _stroke(C.maroon, 4));
      default:
        const g = Color(0xFF877A74);
        final ring = _stroke(const Color(0xFFB9ACA4), 3.5);
        for (var i = 0; i < 14; i++) {
          c.drawArc(const Rect.fromLTRB(6, 6, 64, 64), i * math.pi / 7, .24, false, ring);
        }
        c.drawArc(const Rect.fromLTRB(26, 17, 44, 41), math.pi, math.pi, false, _stroke(g, 4.5));
        c.drawRRect(RRect.fromLTRBR(21, 30, 49, 51, const Radius.circular(5)), _fill(g));
    }
  }

  @override
  bool shouldRepaint(_BadgePainter o) => o.kind != kind;
}

void paintFlame(Canvas c, Rect r, {bool inner = true}) {
  Path flame(Rect r) => Path()
    ..moveTo(r.left + r.width * .5, r.top)
    ..cubicTo(r.left + r.width * .55, r.top + r.height * .25, r.right, r.top + r.height * .4,
        r.right, r.top + r.height * .66)
    ..cubicTo(r.right, r.bottom - r.height * .1, r.left + r.width * .75, r.bottom,
        r.left + r.width * .5, r.bottom)
    ..cubicTo(r.left + r.width * .25, r.bottom, r.left, r.bottom - r.height * .1, r.left,
        r.top + r.height * .64)
    ..cubicTo(r.left, r.top + r.height * .48, r.left + r.width * .12, r.top + r.height * .38,
        r.left + r.width * .22, r.top + r.height * .32)
    ..cubicTo(r.left + r.width * .26, r.top + r.height * .42, r.left + r.width * .32,
        r.top + r.height * .44, r.left + r.width * .36, r.top + r.height * .42)
    ..cubicTo(r.left + r.width * .3, r.top + r.height * .25, r.left + r.width * .38,
        r.top + r.height * .1, r.left + r.width * .5, r.top)
    ..close();
  c.drawPath(flame(r), _fill(const Color(0xFFFF7A3D)));
  if (inner) {
    c.drawPath(
        flame(Rect.fromLTRB(r.left + r.width * .27, r.top + r.height * .45,
            r.right - r.width * .27, r.bottom - r.height * .05)),
        _fill(C.gold));
  }
}

class Flame extends StatelessWidget {
  const Flame({super.key});
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
      child: CustomPaint(size: const Size(10, 14), painter: _FlamePainter()));
}

class _FlamePainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) => paintFlame(c, Offset.zero & s, inner: false);
  @override
  bool shouldRepaint(_) => false;
}

/// The plain one-color "G" from the design's sign-in button.
class GoogleG extends StatelessWidget {
  const GoogleG({super.key});
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
      child: CustomPaint(size: const Size.square(15), painter: _GPainter()));
}

class _GPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final p = _stroke(Colors.white, 2.6)..strokeCap = StrokeCap.butt;
    final r = Rect.fromLTRB(1.5, 1.5, s.width - 1.5, s.height - 1.5);
    c.drawArc(r, 0, 2 * math.pi - .75, false, p);
    c.drawLine(s.center(Offset.zero), Offset(s.width - .2, s.height / 2), p);
  }

  @override
  bool shouldRepaint(_) => false;
}

class DashedBorderPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius((Offset.zero & s).deflate(1), const Radius.circular(18)));
    final p = _stroke(const Color(0xFFC9BBB0), 1.5)..strokeCap = StrokeCap.butt;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 5) {
        c.drawPath(m.extractPath(d, d + 3), p);
      }
    }
  }

  @override
  bool shouldRepaint(_) => false;
}
