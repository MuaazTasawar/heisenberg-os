import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../utils/dea.dart';

/// The DEA's threat score over time on the same 0-100 scale as everywhere else, with a line at
/// the edge of each risk band.
class ThreatChart extends StatelessWidget {
  const ThreatChart(this.points, {super.key});

  final List<ThreatPoint> points;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 160,
      width: double.infinity,
      child: CustomPaint(painter: _ChartPainter(points)),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(this.points);

  final List<ThreatPoint> points;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = Colors.white12
      ..strokeWidth = 1;
    for (final edge in const <double>[0, 25, 50, 75, 100]) {
      final y = size.height - size.height * edge / 100;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    if (points.isEmpty) return;

    final firstTime = points.first.time.millisecondsSinceEpoch;
    final span = points.last.time.millisecondsSinceEpoch - firstTime;
    Offset at(ThreatPoint point) {
      final x = points.length == 1 || span == 0 ? size.width / 2 : size.width * (point.time.millisecondsSinceEpoch - firstTime) / span;
      return Offset(x, size.height - size.height * point.score / 100);
    }

    final start = at(points.first);
    final path = Path()..moveTo(start.dx, start.dy);
    for (final point in points.skip(1)) {
      final next = at(point);
      path.lineTo(next.dx, next.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.gold
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
    final dot = Paint()..color = AppColors.gold;
    for (final point in points) {
      canvas.drawCircle(at(point), 3, dot);
    }
  }

  @override
  bool shouldRepaint(_ChartPainter oldDelegate) => oldDelegate.points != points;
}
