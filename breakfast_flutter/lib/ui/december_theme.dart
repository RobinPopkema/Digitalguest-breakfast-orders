import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Local calendar dates, independent of order dates and saved preferences.
bool isDecember(DateTime date) => date.month == DateTime.december;

class DecemberTheme extends StatefulWidget {
  const DecemberTheme({
    super.key,
    required this.child,
    this.now = DateTime.now,
  });
  final Widget child;
  final DateTime Function() now;
  @override
  State<DecemberTheme> createState() => _DecemberThemeState();
}

class _DecemberThemeState extends State<DecemberTheme>
    with WidgetsBindingObserver {
  Timer? midnight;
  bool enabled = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  void refresh() {
    midnight?.cancel();
    final date = widget.now();
    enabled = isDecember(date);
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
      DecemberScope(enabled: enabled, child: widget.child);
}

class DecemberScope extends InheritedWidget {
  const DecemberScope({super.key, required this.enabled, required super.child});
  final bool enabled;
  static bool active(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DecemberScope>()?.enabled ??
      false;
  @override
  bool updateShouldNotify(DecemberScope oldWidget) =>
      enabled != oldWidget.enabled;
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
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!DecemberScope.active(context)) return widget.child;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: CustomPaint(painter: _WinterBackground(dark)),
            ),
          ),
        ),
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: RepaintBoundary(
                child: CustomPaint(painter: _Snowfall(seconds, dark)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class SnowCap extends StatelessWidget {
  const SnowCap({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => !DecemberScope.active(context)
      ? child
      : CustomPaint(
          foregroundPainter: _SnowCapPainter(
            Theme.of(context).brightness == Brightness.dark,
          ),
          child: child,
        );
}

class _Snowfall extends CustomPainter {
  _Snowfall(this.seconds, this.dark) : super(repaint: seconds);
  final ValueNotifier<double> seconds;
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final random = math.Random(1225);
    final count = (size.width / 28).round().clamp(18, 48);
    for (var i = 0; i < count; i++) {
      final x = random.nextDouble() * size.width;
      final y = random.nextDouble() * (size.height + 20);
      final speed = 8 + random.nextDouble() * 12;
      final radius = 1.1 + random.nextDouble() * 2.2;
      final drift = math.sin(seconds.value * .3 + i) * 13;
      final center = Offset(
        x + drift,
        (y + seconds.value * speed) % (size.height + 20) - 10,
      );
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
  bool shouldRepaint(_Snowfall oldDelegate) => dark != oldDelegate.dark;
}

class _WinterBackground extends CustomPainter {
  _WinterBackground(this.dark);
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
      canvas.drawCircle(Offset(x, y), 2, gold);
    }
  }

  @override
  bool shouldRepaint(_WinterBackground oldDelegate) => dark != oldDelegate.dark;
}

class _SnowCapPainter extends CustomPainter {
  _SnowCapPainter(this.dark);
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width;
    // Rounded banks with little corner overhangs; keep the control area clear.
    final path = Path()
      ..moveTo(1, 19)
      ..cubicTo(-3, 20, -3, 8, 1, 3)
      ..quadraticBezierTo(3, -2, 12, -1)
      ..cubicTo(width * .025, 0, width * .025, -7, width * .045, -6)
      ..cubicTo(width * .065, -8, width * .065, -1, width * .085, -2)
      ..cubicTo(width * .11, -7, width * .15, -8, width * .18, -3)
      ..cubicTo(width * .23, 1, width * .27, -1, width * .31, -3)
      ..cubicTo(width * .36, -8, width * .38, -6, width * .42, -2)
      ..cubicTo(width * .50, 1, width * .56, -1, width * .61, -2)
      ..cubicTo(width * .68, -8, width * .70, -7, width * .74, -3)
      ..cubicTo(width * .79, 1, width * .83, -7, width * .86, -5)
      ..cubicTo(width * .90, -8, width * .93, -1, width - 13, -1)
      ..cubicTo(width - 3, -3, width + 2, 4, width + 2, 12)
      ..cubicTo(width + 2, 22, width - 3, 22, width - 4, 13)
      ..quadraticBezierTo(width - 5, 6, width - 12, 6)
      ..cubicTo(width * .91, 9, width * .89, 4, width * .83, 6)
      ..cubicTo(width * .73, 9, width * .69, 4, width * .61, 6)
      ..cubicTo(width * .48, 8, width * .41, 4, width * .33, 6)
      ..cubicTo(width * .20, 9, width * .14, 4, 13, 6)
      ..quadraticBezierTo(4, 6, 4, 14)
      ..quadraticBezierTo(4, 20, 1, 19)
      ..close();
    canvas.drawShadow(
      path,
      const Color(0xff526e80).withValues(alpha: dark ? .2 : .45),
      2,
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
        ).createShader(Rect.fromLTWH(0, -7, width, 28)),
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
  bool shouldRepaint(_SnowCapPainter oldDelegate) => dark != oldDelegate.dark;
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
