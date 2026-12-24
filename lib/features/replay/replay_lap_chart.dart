import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/models/replay_models.dart';
import '../../core/theme/app_theme.dart';
import 'replay_panel.dart' show replayEventColor;

/// Yarış boyunca tüm pilotların tur tur sıralama değişimini gösteren F1 Lap Chart ekranı.
/// Bir pilota dokunulduğunda onun çizgisi vurgulanır, diğerleri soluklaşır.
class ReplayLapChartScreen extends StatefulWidget {
  const ReplayLapChartScreen({
    super.key,
    required this.data,
    this.initialSelected,
  });

  final ReplayData data;
  final String? initialSelected;

  @override
  State<ReplayLapChartScreen> createState() => _ReplayLapChartScreenState();
}

class _ReplayLapChartScreenState extends State<ReplayLapChartScreen> {
  String? _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialSelected;
  }

  void _toggleDriver(String code) {
    setState(() => _selected = _selected == code ? null : code);
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final lapCount = data.lapChartLapCount;
    final seriesByCode = <String, List<int?>>{};
    final activeDrivers = <ReplayDriver>[];
    var maxPos = 1;

    for (final driver in data.drivers) {
      final series = data.lapPositionsFor(driver);
      if (series.isEmpty || series.every((p) => p == null)) continue;
      seriesByCode[driver.code] = series;
      activeDrivers.add(driver);
      for (final pos in series) {
        if (pos != null && pos > maxPos) maxPos = pos;
      }
    }
    maxPos = math.max(maxPos, activeDrivers.length);

    final bands = [
      for (final period in data.periods)
        _ChartBand(
          firstLap: data.lapAt(period.time),
          lastLap: data.lapAt(period.end ?? period.time),
          color: replayEventColor(period.kind),
        ),
    ];

    final selectedDriver = _selected == null ? null : data.driverByCode(_selected);
    final selectedSeries = selectedDriver == null ? null : seriesByCode[selectedDriver.code];

    return Scaffold(
      appBar: AppBar(title: Text('Pozisyon grafiği · ${data.event.name}')),
      body: SafeArea(
        child: activeDrivers.isEmpty || lapCount <= 0
            ? Center(
                child: Text(
                  'Bu seansta tur bazlı sıralama verisi yok.',
                  style: TextStyle(color: AppColors.muted),
                ),
              )
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // Pilot seçim şeridi
                SizedBox(
                  height: 44,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    scrollDirection: Axis.horizontal,
                    itemCount: activeDrivers.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (context, i) {
                      final d = activeDrivers[i];
                      final selected = d.code == _selected;
                      final color = Color(d.colorValue);
                      return InkWell(
                        key: Key('lap-chart-chip-${d.code}'),
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => _toggleDriver(d.code),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: selected ? color.withValues(alpha: .22) : AppColors.surface,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: selected ? color : AppColors.border, width: selected ? 1.5 : 1),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                            const SizedBox(width: 6),
                            Text(
                              d.code,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                              ),
                            ),
                          ]),
                        ),
                      );
                    },
                  ),
                ),
                // Açıklama satırı
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Wrap(spacing: 14, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text('Vurgulamak için pilota dokunun', style: TextStyle(color: AppColors.muted, fontSize: 11)),
                    if (data.pits.isNotEmpty)
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.surface,
                            border: Border.all(color: AppColors.amber, width: 2),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text('Pit stop', style: TextStyle(color: AppColors.muted, fontSize: 11)),
                      ]),
                    if (data.periods.isNotEmpty) ...[
                      _LegendSwatch(color: replayEventColor(ReplayEventKind.safetyCar).withValues(alpha: .45), label: 'SC / VSC'),
                      _LegendSwatch(color: replayEventColor(ReplayEventKind.redFlag).withValues(alpha: .45), label: 'Kırmızı bayrak'),
                    ],
                  ]),
                ),
                // Ana grafik alanı
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final size = Size(constraints.maxWidth, constraints.maxHeight);
                          return GestureDetector(
                            key: const Key('lap-chart-canvas'),
                            behavior: HitTestBehavior.opaque,
                            onTapDown: (details) => _handleTap(
                              details.localPosition,
                              size,
                              activeDrivers,
                              seriesByCode,
                              lapCount,
                              maxPos,
                            ),
                            child: CustomPaint(
                              size: size,
                              painter: _LapChartPainter(
                                drivers: activeDrivers,
                                seriesByCode: seriesByCode,
                                pitLapsByCode: {for (final d in activeDrivers) d.code: data.pitLapsFor(d.code)},
                                lapCount: lapCount,
                                maxPos: maxPos,
                                selected: _selected,
                                bands: bands,
                                gridColor: AppColors.border,
                                labelColor: AppColors.muted,
                                surfaceColor: AppColors.surface,
                                pitColor: AppColors.amber,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                // Seçili pilot özet şeridi
                if (selectedDriver != null && selectedSeries != null)
                  _SelectedDriverSummary(
                    driver: selectedDriver,
                    series: selectedSeries,
                    pitCount: data.pitLapsFor(selectedDriver.code).length,
                    onClear: () => setState(() => _selected = null),
                  ),
              ]),
      ),
    );
  }

  void _handleTap(
    Offset local,
    Size size,
    List<ReplayDriver> drivers,
    Map<String, List<int?>> seriesByCode,
    int lapCount,
    int maxPos,
  ) {
    final layout = _ChartGeometry(size: size, lapCount: lapCount, maxPos: maxPos);
    String? closest;
    var bestDist = 20.0;

    for (final driver in drivers) {
      final series = seriesByCode[driver.code];
      if (series == null) continue;
      for (var i = 0; i < series.length; i++) {
        final pos = series[i];
        if (pos == null) continue;
        final pt = Offset(layout.xOf(i), layout.yOf(pos));
        final d = (pt - local).distance;
        if (d < bestDist) {
          bestDist = d;
          closest = driver.code;
        }
        if (i + 1 < series.length && series[i + 1] != null) {
          final nextPt = Offset(layout.xOf(i + 1), layout.yOf(series[i + 1]!));
          final segDist = _distanceToSegment(local, pt, nextPt);
          if (segDist < bestDist) {
            bestDist = segDist;
            closest = driver.code;
          }
        }
      }
    }

    if (closest != null) _toggleDriver(closest);
  }
}

double _distanceToSegment(Offset p, Offset a, Offset b) {
  final ab = b - a;
  final lenSq = ab.dx * ab.dx + ab.dy * ab.dy;
  if (lenSq <= 0.0001) return (p - a).distance;
  final t = (((p.dx - a.dx) * ab.dx + (p.dy - a.dy) * ab.dy) / lenSq).clamp(0.0, 1.0);
  return (p - Offset(a.dx + ab.dx * t, a.dy + ab.dy * t)).distance;
}

class _ChartBand {
  const _ChartBand({required this.firstLap, required this.lastLap, required this.color});

  final int firstLap;
  final int lastLap;
  final Color color;
}

class _ChartGeometry {
  _ChartGeometry({required this.size, required this.lapCount, required this.maxPos});

  final Size size;
  final int lapCount;
  final int maxPos;

  static const leftPad = 56.0;
  static const rightPad = 42.0;
  static const topPad = 14.0;
  static const bottomPad = 24.0;

  double get plotWidth => math.max(size.width - leftPad - rightPad, 1.0);
  double get plotHeight => math.max(size.height - topPad - bottomPad, 1.0);

  double xOf(int lapIndex) => lapCount <= 0 ? leftPad : leftPad + (lapIndex / lapCount) * plotWidth;

  double yOf(int pos) => maxPos <= 1 ? topPad : topPad + ((pos - 1) / (maxPos - 1)) * plotHeight;
}

class _LapChartPainter extends CustomPainter {
  _LapChartPainter({
    required this.drivers,
    required this.seriesByCode,
    required this.pitLapsByCode,
    required this.lapCount,
    required this.maxPos,
    required this.selected,
    required this.bands,
    required this.gridColor,
    required this.labelColor,
    required this.surfaceColor,
    required this.pitColor,
  });

  final List<ReplayDriver> drivers;
  final Map<String, List<int?>> seriesByCode;
  final Map<String, Set<int>> pitLapsByCode;
  final int lapCount;
  final int maxPos;
  final String? selected;
  final List<_ChartBand> bands;
  final Color gridColor;
  final Color labelColor;
  final Color surfaceColor;
  final Color pitColor;

  @override
  void paint(Canvas canvas, Size size) {
    final geo = _ChartGeometry(size: size, lapCount: lapCount, maxPos: maxPos);

    // SC / VSC / Kırmızı bayrak bantları
    for (final band in bands) {
      final left = geo.xOf(math.max(0, band.firstLap - 1));
      final right = geo.xOf(math.min(lapCount, band.lastLap));
      canvas.drawRect(
        Rect.fromLTRB(left, _ChartGeometry.topPad - 4, math.max(right, left + 4), size.height - _ChartGeometry.bottomPad + 4),
        Paint()..color = band.color.withValues(alpha: .16),
      );
    }

    // Yatay sıra çizgileri ve sol eksende sıra numaraları
    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: .5)
      ..strokeWidth = 0.8;

    for (var pos = 1; pos <= maxPos; pos++) {
      final y = geo.yOf(pos);
      canvas.drawLine(Offset(_ChartGeometry.leftPad, y), Offset(size.width - _ChartGeometry.rightPad, y), gridPaint);
      // Çok kalabalık gridde her zaman 1, 5, 10, 15, 20 veya sığıyorsa hepsi
      final rowStep = geo.plotHeight / math.max(maxPos - 1, 1);
      if (rowStep >= 13 || pos == 1 || pos == maxPos || pos % 5 == 0) {
        _paintText(canvas, 'P$pos', Offset(4, y - 6), TextStyle(color: labelColor, fontSize: 9.5, fontWeight: FontWeight.w700));
      }
    }

    // Alt eksende tur işaretleri
    final lapStep = lapCount > 45 ? 10 : (lapCount > 15 ? 5 : 1);
    final marks = <int>[0, for (var l = lapStep; l < lapCount; l += lapStep) l, lapCount];
    for (final mark in marks.toSet()) {
      final label = mark == 0 ? 'Start' : 'T$mark';
      final tp = TextPainter(
        text: TextSpan(text: label, style: TextStyle(color: labelColor, fontSize: 9.5, fontWeight: FontWeight.w700)),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = (geo.xOf(mark) - tp.width / 2).clamp(0.0, math.max(0.0, size.width - tp.width)).toDouble();
      tp.paint(canvas, Offset(x, size.height - _ChartGeometry.bottomPad + 6));
    }

    // Pilot çizgileri: seçili pilot en son (en üstte) çizilir.
    final ordered = [
      for (final d in drivers)
        if (d.code != selected) d,
      for (final d in drivers)
        if (d.code == selected) d,
    ];

    final hasSelection = selected != null;
    for (final driver in ordered) {
      final series = seriesByCode[driver.code];
      if (series == null || series.isEmpty) continue;
      final isSelected = driver.code == selected;
      final color = Color(driver.colorValue);
      final alpha = isSelected ? 1.0 : (hasSelection ? 0.22 : 0.82);

      final path = Path();
      var penDown = false;
      int? startPos;
      int? endPos;
      for (var i = 0; i < series.length; i++) {
        final pos = series[i];
        if (pos == null) {
          penDown = false;
          continue;
        }
        startPos ??= pos;
        endPos = pos;
        final x = geo.xOf(i);
        final y = geo.yOf(pos);
        if (penDown) {
          path.lineTo(x, y);
        } else {
          path.moveTo(x, y);
          penDown = true;
        }
      }

      if (isSelected) {
        canvas.drawPath(
          path,
          Paint()
            ..color = surfaceColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6.0
            ..strokeJoin = StrokeJoin.round
            ..strokeCap = StrokeCap.round,
        );
      }

      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSelected ? 3.2 : 1.7
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );

      // Pit stop işaretleri (seçili pilotta belirgin, seçili yoksa tümünde küçük)
      final pitLaps = pitLapsByCode[driver.code] ?? const <int>{};
      if (pitLaps.isNotEmpty && (isSelected || !hasSelection)) {
        for (final pitLap in pitLaps) {
          if (pitLap >= 0 && pitLap < series.length && series[pitLap] != null) {
            final center = Offset(geo.xOf(pitLap), geo.yOf(series[pitLap]!));
            canvas.drawCircle(center, isSelected ? 4.5 : 3.0, Paint()..color = surfaceColor);
            canvas.drawCircle(
              center,
              isSelected ? 4.5 : 3.0,
              Paint()
                ..color = isSelected ? pitColor : color.withValues(alpha: alpha)
                ..style = PaintingStyle.stroke
                ..strokeWidth = isSelected ? 2.2 : 1.5,
            );
          }
        }
      }

      // Sol (başlangıç) ve sağ (bitiş) eksen etiketleri
      final rowStep = geo.plotHeight / math.max(maxPos - 1, 1);
      final showLabel = isSelected || rowStep >= 13;
      if (showLabel && startPos != null) {
        _paintText(
          canvas,
          driver.code,
          Offset(26, geo.yOf(startPos) - 6),
          TextStyle(
            color: color.withValues(alpha: isSelected ? 1.0 : (hasSelection ? 0.35 : 0.9)),
            fontSize: isSelected ? 10.5 : 9.5,
            fontWeight: isSelected ? FontWeight.w900 : FontWeight.w700,
          ),
        );
      }
      if (showLabel && endPos != null) {
        _paintText(
          canvas,
          driver.code,
          Offset(size.width - _ChartGeometry.rightPad + 6, geo.yOf(endPos) - 6),
          TextStyle(
            color: color.withValues(alpha: isSelected ? 1.0 : (hasSelection ? 0.35 : 0.9)),
            fontSize: isSelected ? 10.5 : 9.5,
            fontWeight: isSelected ? FontWeight.w900 : FontWeight.w700,
          ),
        );
      }
    }
  }

  void _paintText(Canvas canvas, String text, Offset offset, TextStyle style) {
    final tp = TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr)..layout();
    tp.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _LapChartPainter old) =>
      old.selected != selected ||
      old.drivers != drivers ||
      old.lapCount != lapCount ||
      old.maxPos != maxPos ||
      old.gridColor != gridColor;
}

class _SelectedDriverSummary extends StatelessWidget {
  const _SelectedDriverSummary({
    required this.driver,
    required this.series,
    required this.pitCount,
    required this.onClear,
  });

  final ReplayDriver driver;
  final List<int?> series;
  final int pitCount;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final valid = [for (final p in series) if (p != null) p];
    if (valid.isEmpty) return const SizedBox.shrink();
    final start = valid.first;
    final finish = valid.last;
    final best = valid.reduce(math.min);
    final worst = valid.reduce(math.max);
    final delta = start - finish; // pozitif: sıra kazandı
    final deltaText = delta > 0 ? '+$delta' : '$delta';
    final deltaColor = delta > 0 ? AppColors.green : (delta < 0 ? AppColors.red : AppColors.muted);

    return Container(
      key: const Key('lap-chart-summary'),
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Color(driver.colorValue).withValues(alpha: .6)),
      ),
      child: Row(children: [
        Container(
          width: 4,
          height: 30,
          decoration: BoxDecoration(color: Color(driver.colorValue), borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Wrap(spacing: 14, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(
              '${driver.code} · ${driver.surname}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
            ),
            Text('P$start → P$finish', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: deltaColor.withValues(alpha: .14),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(deltaText, style: TextStyle(color: deltaColor, fontSize: 11, fontWeight: FontWeight.w900)),
            ),
            Text('En iyi P$best · En düşük P$worst', style: TextStyle(color: AppColors.muted, fontSize: 11.5)),
            Text('$pitCount pit', style: TextStyle(color: AppColors.muted, fontSize: 11.5)),
          ]),
        ),
        IconButton(
          tooltip: 'Seçimi temizle',
          visualDensity: VisualDensity.compact,
          onPressed: onClear,
          icon: Icon(Icons.close_rounded, size: 18, color: AppColors.muted),
        ),
      ]),
    );
  }
}

class _LegendSwatch extends StatelessWidget {
  const _LegendSwatch({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(color: AppColors.muted, fontSize: 11)),
      ]);
}
