import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Local calendar dates, independent of order dates and saved preferences.
bool isDecember(DateTime date) => date.month == DateTime.december;

enum WinterOccasion { ordinary, christmas, newYear }

WinterOccasion winterOccasion(DateTime date) => !isDecember(date)
    ? WinterOccasion.ordinary
    : date.day == 24 || date.day == 25
    ? WinterOccasion.christmas
    : date.day >= 26
    ? WinterOccasion.newYear
    : WinterOccasion.ordinary;

/// A bounded, gentle displacement; no input or order state is changed.
Offset snowMouseOffset(Offset flake, Offset? pointer) {
  if (pointer == null) return Offset.zero;
  final delta = flake - pointer;
  final distance = delta.distance;
  if (distance >= 95 || distance < .01) return Offset.zero;
  final strength = 1 - distance / 95;
  return delta / distance * (18 * strength * strength);
}

class DecemberTheme extends StatefulWidget {
  const DecemberTheme({
    super.key,
    required this.child,
    this.now = DateTime.now,
    this.enabledOverride,
  });
  final bool? enabledOverride;
  final Widget child;
  final DateTime Function() now;
  @override
  State<DecemberTheme> createState() => _DecemberThemeState();
}

class _DecemberThemeState extends State<DecemberTheme>
    with WidgetsBindingObserver {
  Timer? midnight;
  bool enabled = false;
  late DateTime localDate;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void didUpdateWidget(DecemberTheme oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.now != oldWidget.now ||
        widget.enabledOverride != oldWidget.enabledOverride) {
      refresh();
    }
  }

  void refresh() {
    midnight?.cancel();
    final date = widget.now();
    enabled = widget.enabledOverride ?? isDecember(date);
    localDate = date;
    midnight = Timer(
      DateTime(date.year, date.month, date.day + 1).difference(date),
      () {
        if (mounted) setState(refresh);
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(refresh);
  }

  @override
  void dispose() {
    midnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      DecemberScope(enabled: enabled, date: localDate, child: widget.child);
}

class DecemberScope extends InheritedWidget {
  const DecemberScope({
    super.key,
    required this.enabled,
    this.date,
    required super.child,
  });
  final bool enabled;
  final DateTime? date;
  static WinterOccasion occasion(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<DecemberScope>();
    return scope?.enabled == true && scope?.date != null
        ? winterOccasion(scope!.date!)
        : WinterOccasion.ordinary;
  }

  static bool active(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DecemberScope>()?.enabled ??
      false;
  @override
  bool updateShouldNotify(DecemberScope oldWidget) =>
      enabled != oldWidget.enabled || date != oldWidget.date;
}

class DecemberScene extends StatefulWidget {
  const DecemberScene({super.key, required this.child});
  final Widget child;
  @override
  State<DecemberScene> createState() => _DecemberSceneState();
}

class _DecemberSceneState extends State<DecemberScene>
    with WidgetsBindingObserver {
  final seconds = ValueNotifier<double>(0);
  final pointer = ValueNotifier<Offset?>(null);
  Offset? pointerTarget;
  final snowSeed = math.Random().nextInt(1 << 30);
  Timer? snowfall;
  bool foreground = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    updateSnow();
  }

  void updateSnow() {
    snowfall?.cancel();
    snowfall = null;
    if (DecemberScope.active(context) &&
        foreground &&
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context)) {
      // Repaint only the decoration, never rebuild order rows on animation ticks.
      snowfall = Timer.periodic(const Duration(milliseconds: 40), (_) {
        if (pointerTarget == null) {
          pointer.value = null;
        } else {
          pointer.value = pointer.value == null
              ? pointerTarget
              : Offset.lerp(pointer.value, pointerTarget, .18);
        }
        seconds.value += .04;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    updateSnow();
  }

  @override
  void dispose() {
    snowfall?.cancel();
    seconds.dispose();
    pointer.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!DecemberScope.active(context)) return widget.child;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final occasion = DecemberScope.occasion(context);
    return MouseRegion(
      opaque: false,
      onHover: reduced ? null : (event) => pointerTarget = event.localPosition,
      onExit: (_) {
        pointerTarget = null;
        pointer.value = null;
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _WinterBackground(dark, seconds)),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _DistantSnow(seconds, dark, snowSeed),
                  ),
                ),
              ),
            ),
          ),
          widget.child,
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _Snowfall(
                      seconds,
                      dark,
                      snowSeed,
                      pointer,
                      reduced,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _HeaderFestivities(seconds, dark, occasion),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SnowCap extends StatefulWidget {
  const SnowCap({
    super.key,
    required this.child,
    this.seed,
    this.button = false,
  });
  final Widget child;
  final String? seed;
  final bool button;
  @override
  State<SnowCap> createState() => _SnowCapState();
}

class _SnowCapState extends State<SnowCap> {
  static final sessionSeed = math.Random().nextInt(1 << 30);
  late final randomSeed = math.Random().nextInt(1 << 30);
  @override
  Widget build(BuildContext context) => !DecemberScope.active(context)
      ? widget.child
      : CustomPaint(
          foregroundPainter: _SnowCapPainter(
            Theme.of(context).brightness == Brightness.dark,
            widget.seed == null
                ? randomSeed
                : widget.seed.hashCode ^ sessionSeed,
            widget.button,
          ),
          child: widget.child,
        );
}

class _Snowfall extends CustomPainter {
  _Snowfall(this.seconds, this.dark, this.seed, this.pointer, this.reduced)
    : super(repaint: Listenable.merge([seconds, pointer]));
  final ValueNotifier<double> seconds;
  final bool dark;
  final int seed;
  final ValueNotifier<Offset?> pointer;
  final bool reduced;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final random = math.Random(seed);
    final count = (size.width / 28).round().clamp(18, 48);
    for (var i = 0; i < count; i++) {
      final x = random.nextDouble() * size.width;
      final y = random.nextDouble() * (size.height + 20);
      final speed = 8 + random.nextDouble() * 12;
      final radius = 1.1 + random.nextDouble() * 2.2;
      final drift = math.sin(seconds.value * .3 + i) * 13;
      var center = Offset(
        x + drift,
        (y + seconds.value * speed) % (size.height + 20) - 10,
      );
      if (!reduced) center += snowMouseOffset(center, pointer.value);
      final softness = Paint()
        ..color = (dark ? const Color(0xfff5edf1) : const Color(0xff607f94))
            .withValues(alpha: dark ? .18 : .55)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * .45);
      canvas.drawCircle(center, radius * 1.35, softness);
      final snow = Paint()
        ..color = const Color(0xfffffcfa).withValues(alpha: dark ? .48 : .8);
      canvas.drawCircle(center, radius * .455, snow);
      for (var tuft = 0; tuft < 5; tuft++) {
        final angle = tuft * math.pi * 2 / 5 + i;
        canvas.drawCircle(
          center + Offset(math.cos(angle), math.sin(angle)) * radius * .5,
          radius * .38,
          snow,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Snowfall oldDelegate) =>
      dark != oldDelegate.dark ||
      seed != oldDelegate.seed ||
      reduced != oldDelegate.reduced;
}

class _WinterBackground extends CustomPainter {
  _WinterBackground(this.dark, this.seconds) : super(repaint: seconds);
  final ValueNotifier<double> seconds;
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    final tint = dark ? const Color(0xff70a59b) : const Color(0xff315e58);
    // A quiet evergreen silhouette tucked into the lower-right margin.
    final width = math.min(220.0, size.width * .25);
    final height = width * 1.7;
    final center = size.width - width * .43;
    final top = size.height - height - 22;
    final paint = Paint()..color = tint.withValues(alpha: dark ? .12 : .07);
    for (var tier = 0; tier < 4; tier++) {
      final y = top + tier * height * .18;
      final half = width * (.18 + tier * .11);
      canvas.drawPath(
        Path()
          ..moveTo(center, y)
          ..lineTo(center + half, y + height * .38)
          ..quadraticBezierTo(
            center,
            y + height * .33,
            center - half,
            y + height * .38,
          )
          ..close(),
        paint,
      );
      final snow = Path()
        ..moveTo(center - half * .85, y + height * .365)
        ..quadraticBezierTo(
          center,
          y + height * .32,
          center + half * .85,
          y + height * .365,
        );
      canvas.drawPath(
        snow,
        Paint()
          ..color = const Color(0xffb7cbd3).withValues(alpha: dark ? .25 : .35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(center - 4, top + height * .88, 8, 28),
        const Radius.circular(2),
      ),
      paint,
    );
    final gold = Paint()
      ..color = const Color(0xffbb9857).withValues(alpha: dark ? .38 : .28);
    final star = Path();
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4 - math.pi / 2;
      final radius = i.isEven ? 8.0 : 2.8;
      final x = center + math.cos(a) * radius;
      final y = top - 7 + math.sin(a) * radius;
      if (i == 0) {
        star.moveTo(x, y);
      } else {
        star.lineTo(x, y);
      }
    }
    canvas.drawPath(star..close(), gold);
    for (var i = 0; i < 9; i++) {
      final y = top + height * (.28 + i * .065);
      final x = center + math.sin(i * 2.4) * width * (.09 + i * .018);
      final glow = .7 + .15 * math.sin(seconds.value * .22 + i * 2);
      canvas.drawCircle(
        Offset(x, y),
        7,
        Paint()
          ..color = const Color(0xffefc879).withValues(alpha: .08 * glow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawCircle(Offset(x, y), 2.3, gold);
      if (i.isEven) {
        canvas.drawCircle(
          Offset(x + 10, y + 9),
          3.5,
          Paint()
            ..color = const Color(0xffab6952)
                .withValues(alpha: dark ? .4 : .25),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_WinterBackground oldDelegate) => dark != oldDelegate.dark;
}

class _SnowCapPainter extends CustomPainter {
  _SnowCapPainter(this.dark, this.seed, this.button);
  final bool dark;
  final int seed;
  final bool button;
  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width;
    final random = math.Random(seed);
    final scale = button ? .45 : 1.0;
    final left = (9 + random.nextDouble() * 12) * scale;
    final right = (9 + random.nextDouble() * 12) * scale;
    final count = (width / (button ? 30 : 100)).round().clamp(3, 14);
    final weights = List.generate(count, (_) => .5 + random.nextDouble());
    final total = weights.reduce((a, b) => a + b);
    final edge = button ? 5.0 : 10.0;
    final path = Path()
      ..moveTo(1, left)
      ..cubicTo(-2, left + 1, -3, 5, 1, 2)
      ..quadraticBezierTo(3, -1, edge, 0);
    var x = edge;
    for (final weight in weights) {
      final span = (width - edge * 2) * weight / total;
      final peak = -(1.5 + random.nextDouble() * 7) * scale;
      final middle = x + span * (.3 + random.nextDouble() * .4);
      final end = (random.nextDouble() * 2 - 1) * scale;
      path.cubicTo(
        x + (middle - x) * .4,
        0,
        x + (middle - x) * .55,
        peak,
        middle,
        peak,
      );
      path.cubicTo(
        middle + (x + span - middle) * .5,
        peak,
        x + span * .85,
        end,
        x + span,
        end,
      );
      x += span;
    }
    path
      ..cubicTo(width - 2, -1, width + 2, 4, width + 2, right - 3)
      ..cubicTo(
        width + 2,
        right + 3,
        width - 3,
        right + 3,
        width - 4,
        right - 3,
      )
      ..quadraticBezierTo(width - 5, 4 * scale, width - edge, 4 * scale);
    for (var i = count - 1; i >= 0; i--) {
      final end = edge + (width - edge * 2) * i / count;
      final start = edge + (width - edge * 2) * (i + 1) / count;
      path.quadraticBezierTo(
        (start + end) / 2,
        (4 + random.nextDouble() * 4) * scale,
        end,
        4 * scale,
      );
    }
    path
      ..quadraticBezierTo(4, 4 * scale, 4, left - 4)
      ..quadraticBezierTo(4, left + 1, 1, left)
      ..close();
    canvas.drawShadow(
      path,
      const Color(0xff526e80).withValues(alpha: dark ? .2 : .45),
      button ? 1 : 2,
      false,
    );
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? [const Color(0xfffbfdff), const Color(0xffc3d3df)]
              : [const Color(0xffffffff), const Color(0xffc2d3df)],
        ).createShader(Rect.fromLTWH(0, -7 * scale, width, 28 * scale)),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xff7896aa).withValues(alpha: dark ? .15 : .4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .65,
    );
  }

  @override
  bool shouldRepaint(_SnowCapPainter oldDelegate) =>
      dark != oldDelegate.dark ||
      seed != oldDelegate.seed ||
      button != oldDelegate.button;
}

/// The regular application mark returns automatically outside December.
class SeasonalEggLogo extends StatelessWidget {
  const SeasonalEggLogo({super.key});
  @override
  Widget build(BuildContext context) => DecemberScope.active(context)
      ? Semantics(
          label: 'Breakfast Orders Christmas egg',
          image: true,
          child: SizedBox(
            width: 52,
            height: 52,
            child: CustomPaint(painter: _ChristmasEgg()),
          ),
        )
      : Image.asset(
          'assets/icon-256.png',
          width: 52,
          height: 52,
          semanticLabel: 'Breakfast Orders',
        );
}

class _ChristmasEgg extends CustomPainter {
  const _ChristmasEgg();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 52, size.height / 52);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, 52, 52),
        const Radius.circular(12),
      ),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff942c22), Color(0xff481610)],
        ).createShader(const Rect.fromLTWH(0, 0, 52, 52)),
    );
    canvas.drawOval(
      const Rect.fromLTWH(12, 15, 29, 31),
      Paint()..color = const Color(0xffdbc5c4),
    );
    canvas.drawOval(
      const Rect.fromLTWH(13, 14, 26, 30),
      Paint()..color = const Color(0xfffffcf3),
    );
    canvas.drawCircle(
      const Offset(26, 31),
      7.5,
      Paint()..color = const Color(0xffefb241),
    );
    canvas.drawCircle(
      const Offset(23.5, 28.5),
      2,
      Paint()..color = const Color(0xffffdda0),
    );
    final hat = Path()
      ..moveTo(14, 20)
      ..quadraticBezierTo(19, 4, 27, 6)
      ..quadraticBezierTo(37, 5, 40, 16)
      ..quadraticBezierTo(34, 12, 32, 13)
      ..lineTo(35, 21)
      ..close();
    canvas.drawPath(hat, Paint()..color = const Color(0xffb6382a));
    canvas.drawPath(
      Path()
        ..moveTo(18, 16)
        ..quadraticBezierTo(23, 6, 28, 8),
      Paint()
        ..color = const Color(0xffe1755a)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3,
    );
    final fur = Paint()..color = const Color(0xfffff9ef);
    for (var i = 0; i < 8; i++) {
      canvas.drawCircle(Offset(15 + i * 2.8, 20 + math.sin(i * .5)), 2.8, fur);
    }
    canvas.drawCircle(const Offset(40, 16), 3.8, fur);
    canvas.drawCircle(const Offset(42, 15), 2, fur);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ChristmasEgg oldDelegate) => false;
}

class _DistantSnow extends CustomPainter {
  _DistantSnow(this.seconds, this.dark, this.seed) : super(repaint: seconds);
  final ValueNotifier<double> seconds;
  final bool dark;
  final int seed;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final random = math.Random(seed + 71);
    for (var i = 0; i < 9; i++) {
      final x = random.nextDouble() * size.width;
      final y =
          (random.nextDouble() * (size.height + 40) +
                  seconds.value * (3 + i % 3)) %
              (size.height + 40) -
          20;
      final opacity = (.55 + .45 * math.sin(seconds.value * .08 + i)).clamp(
        0.0,
        1.0,
      );
      canvas.drawCircle(
        Offset(x + math.sin(seconds.value * .1 + i) * 18, y),
        5 + random.nextDouble() * 4,
        Paint()
          ..color = (dark ? const Color(0xfffff7e8) : const Color(0xff829caa))
              .withValues(alpha: opacity * (dark ? .09 : .12))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
    }
  }

  @override
  bool shouldRepaint(_DistantSnow old) => dark != old.dark || seed != old.seed;
}

class _HeaderFestivities extends CustomPainter {
  _HeaderFestivities(this.seconds, this.dark, this.occasion)
    : super(repaint: seconds);
  final ValueNotifier<double> seconds;
  final bool dark;
  final WinterOccasion occasion;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final cable = Paint()
      ..color = const Color(0xff6e795f).withValues(alpha: dark ? .42 : .3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    final path = Path()..moveTo(12, 6);
    final count = (size.width / 42).floor().clamp(4, 45);
    final step = (size.width - 24) / count;
    for (var i = 0; i < count; i++) {
      final x = 12 + i * step;
      path.quadraticBezierTo(x + step / 2, 12, x + step, 6);
      final bulb = Offset(x + step / 2, 13);
      // Slow, occasional shimmer, never flashing or a full brightness pulse.
      final shimmer = math
          .pow(math.max(0.0, math.sin(seconds.value * .18 + i * 1.7)), 12)
          .toDouble();
      canvas.drawCircle(
        bulb,
        6 + shimmer * 2,
        Paint()
          ..color = const Color(0xfff6cd76)
              .withValues(alpha: (dark ? .12 : .09) + shimmer * .06)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawLine(
        bulb - const Offset(0, 4),
        bulb - const Offset(0, 1),
        cable,
      );
      canvas.drawOval(
        Rect.fromCenter(center: bulb, width: 3.4, height: 4.5),
        Paint()
          ..color = (dark ? const Color(0xffffdf9f) : const Color(0xffb48b44))
              .withValues(alpha: .72 + shimmer * .18),
      );
    }
    canvas.drawPath(path, cable);
    // Evergreen sprigs stay in the outer corners, away from header controls.
    for (final right in [false, true]) {
      canvas.save();
      if (right) {
        canvas.translate(size.width, 0);
        canvas.scale(-1, 1);
      }
      final green = Paint()
        ..color = (dark ? const Color(0xff658c75) : const Color(0xff416b54))
            .withValues(alpha: .5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(
        Path()
          ..moveTo(3, 3)
          ..quadraticBezierTo(12, 19, 8, 66),
        green,
      );
      for (var i = 0; i < 10; i++) {
        final y = 8.0 + i * 5;
        canvas.drawLine(Offset(8, y + 5), Offset(1, y - 1), green);
        canvas.drawLine(Offset(8, y + 5), Offset(17, y), green);
      }
      final ribbon = Paint()
        ..color = const Color(0xffa54638).withValues(alpha: dark ? .8 : .65);
      canvas.drawPath(
        Path()
          ..moveTo(10, 45)
          ..quadraticBezierTo(-1, 34, 3, 47)
          ..lineTo(10, 45)
          ..quadraticBezierTo(22, 34, 19, 47)
          ..close(),
        ribbon,
      );
      canvas.drawLine(
        const Offset(9, 45),
        const Offset(5, 55),
        ribbon..strokeWidth = 2,
      );
      canvas.drawLine(const Offset(11, 45), const Offset(16, 55), ribbon);
      canvas.restore();
    }
    if (occasion != WinterOccasion.ordinary) {
      for (var i = 0; i < (occasion == WinterOccasion.christmas ? 1 : 3); i++) {
        final center = Offset(
          size.width / 2 +
              (i - (occasion == WinterOccasion.christmas ? 0 : 1)) * 19,
          13,
        );
        final star = Path();
        for (var n = 0; n < 8; n++) {
          final a = n * math.pi / 4;
          final r = n.isEven ? 5.0 : 1.8;
          final point = center + Offset(math.cos(a), math.sin(a)) * r;
          if (n == 0) {
            star.moveTo(point.dx, point.dy);
          } else {
            star.lineTo(point.dx, point.dy);
          }
        }
        canvas.drawPath(
          star..close(),
          Paint()..color = const Color(0xffc7a158),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_HeaderFestivities old) =>
      dark != old.dark || occasion != old.occasion;
}

class WinterDateDetail extends StatelessWidget {
  const WinterDateDetail({super.key});
  @override
  Widget build(BuildContext context) {
    final occasion = DecemberScope.occasion(context);
    if (occasion == WinterOccasion.ordinary) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.auto_awesome_outlined,
            size: 13,
            color: Theme.of(context).colorScheme.tertiary,
          ),
          const SizedBox(width: 5),
          Text(
            occasion == WinterOccasion.christmas
                ? 'A little Christmas sparkle'
                : 'A little New Year sparkle',
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class WinterPendingEmpty extends StatelessWidget {
  const WinterPendingEmpty({super.key});
  @override
  Widget build(BuildContext context) {
    if (!DecemberScope.active(context)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          const ExcludeSemantics(
            child: SizedBox(
              width: 88,
              height: 64,
              child: CustomPaint(painter: _GiftEgg()),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'All wrapped up',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 3),
                Text(
                  'No pending orders to review.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GiftEgg extends CustomPainter {
  const _GiftEgg();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(0, 6);
    const _ChristmasEgg().paint(canvas, const Size(52, 52));
    canvas.restore();
    final red = Paint()..color = const Color(0xff8b2924);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(55, 30, 30, 29),
        const Radius.circular(3),
      ),
      red,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(53, 27, 34, 8),
        const Radius.circular(2),
      ),
      red..color = const Color(0xffaa4335),
    );
    final gold = Paint()
      ..color = const Color(0xffd4b66f)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    canvas.drawLine(const Offset(70, 28), const Offset(70, 59), gold);
    canvas.drawPath(
      Path()
        ..moveTo(70, 29)
        ..cubicTo(49, 19, 64, 12, 70, 27)
        ..cubicTo(76, 12, 91, 19, 70, 29),
      gold,
    );
  }

  @override
  bool shouldRepaint(_GiftEgg old) => false;
}
