import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/utils/money.dart';

double _niceMax(int maxCents) {
  // Minimum scale of 10.00 so tiny or empty data never shows odd ticks.
  if (maxCents <= 1000) return 1000;
  final v = maxCents / 100.0;
  final mag = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
  final n = v / mag;
  final step = n <= 1 ? 1 : n <= 2 ? 2 : n <= 5 ? 5 : 10;
  return step * mag * 100;
}

FlTitlesData _titles(
  AltraPalette p, {
  required double maxY,
  required String Function(int index) label,
  required bool Function(int index) showLabel,
}) {
  final style = TextStyle(color: p.muted, fontSize: 11);
  return FlTitlesData(
    topTitles: const AxisTitles(),
    rightTitles: const AxisTitles(),
    leftTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 40,
        interval: maxY / 2,
        getTitlesWidget: (value, meta) => SideTitleWidget(
          meta: meta,
          child: Text(Money.compact(value.round()), style: style),
        ),
      ),
    ),
    bottomTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 26,
        interval: 1,
        getTitlesWidget: (value, meta) {
          final i = value.round();
          if (value != i.toDouble() || !showLabel(i)) return const SizedBox.shrink();
          return SideTitleWidget(meta: meta, child: Text(label(i), style: style));
        },
      ),
    ),
  );
}

FlGridData _grid(AltraPalette p, double maxY) => FlGridData(
      drawVerticalLine: false,
      horizontalInterval: maxY / 2,
      getDrawingHorizontalLine: (_) =>
          FlLine(color: p.border.withValues(alpha: 0.7), strokeWidth: 1),
    );

/// Single-series bars (e.g. spending per day). Values in cents.
class SpendingBarChart extends StatelessWidget {
  const SpendingBarChart({
    super.key,
    required this.values,
    required this.labels,
    required this.tooltipLabels,
    required this.symbol,
    this.height = 170,
    this.highlightLast = true,
  });
  final List<int> values;
  final List<String> labels;
  final List<String> tooltipLabels;
  final String symbol;
  final double height;
  final bool highlightLast;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final maxY = _niceMax(values.fold(0, math.max));
    final n = values.length;
    final barWidth = n > 20 ? 5.0 : n > 10 ? 10.0 : 18.0;
    return SizedBox(
      height: height,
      child: BarChart(
        BarChartData(
          maxY: maxY,
          minY: 0,
          alignment: BarChartAlignment.spaceAround,
          gridData: _grid(p, maxY),
          borderData: FlBorderData(
              show: true, border: Border(bottom: BorderSide(color: p.border))),
          titlesData: _titles(
            p,
            maxY: maxY,
            label: (i) => i >= 0 && i < labels.length ? labels[i] : '',
            showLabel: (i) => n <= 10 || i % 5 == 0 || i == n - 1,
          ),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (_) => p.surface,
              tooltipBorder: BorderSide(color: p.border),
              getTooltipItem: (group, _, rod, _) => BarTooltipItem(
                '${tooltipLabels[group.x]}\n',
                TextStyle(color: p.muted, fontSize: 12),
                children: [
                  TextSpan(
                    text: Money.format(values[group.x], symbol),
                    style: TextStyle(color: p.text, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < n; i++)
              BarChartGroupData(x: i, barRods: [
                BarChartRodData(
                  toY: values[i].toDouble(),
                  width: barWidth,
                  color: highlightLast && i == n - 1 ? p.gold : p.gold.withValues(alpha: 0.55),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                ),
              ]),
          ],
        ),
        duration: const Duration(milliseconds: 250),
      ),
    );
  }
}

/// Daily spending trend as a line. Values in cents.
class TrendLineChart extends StatelessWidget {
  const TrendLineChart({
    super.key,
    required this.values,
    required this.labels,
    required this.tooltipLabels,
    required this.symbol,
    this.height = 180,
  });
  final List<int> values;
  final List<String> labels;
  final List<String> tooltipLabels;
  final String symbol;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final maxY = _niceMax(values.fold(0, math.max));
    final n = values.length;
    return SizedBox(
      height: height,
      child: LineChart(
        LineChartData(
          minY: 0,
          maxY: maxY,
          minX: 0,
          maxX: (n - 1).toDouble(),
          gridData: _grid(p, maxY),
          borderData: FlBorderData(
              show: true, border: Border(bottom: BorderSide(color: p.border))),
          titlesData: _titles(
            p,
            maxY: maxY,
            label: (i) => i >= 0 && i < labels.length ? labels[i] : '',
            showLabel: (i) => n <= 7 || i % 7 == 0 || i == n - 1,
          ),
          lineTouchData: LineTouchData(
            getTouchedSpotIndicator: (bar, idx) => [
              for (final _ in idx)
                TouchedSpotIndicatorData(
                  FlLine(color: p.muted, strokeWidth: 1, dashArray: [3, 3]),
                  FlDotData(
                    getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                        radius: 4.5, color: p.gold, strokeWidth: 2, strokeColor: p.card),
                  ),
                ),
            ],
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => p.surface,
              tooltipBorder: BorderSide(color: p.border),
              getTooltipItems: (spots) => [
                for (final s in spots)
                  LineTooltipItem(
                    '${tooltipLabels[s.x.round()]}\n',
                    TextStyle(color: p.muted, fontSize: 12),
                    children: [
                      TextSpan(
                        text: Money.format(values[s.x.round()], symbol),
                        style: TextStyle(color: p.text, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: [for (var i = 0; i < n; i++) FlSpot(i.toDouble(), values[i].toDouble())],
              color: p.gold,
              barWidth: 2,
              isCurved: false,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(show: true, color: p.gold.withValues(alpha: 0.10)),
            ),
          ],
        ),
        duration: const Duration(milliseconds: 250),
      ),
    );
  }
}

class DonutSlice {
  const DonutSlice(this.label, this.cents, this.color);
  final String label;
  final int cents;
  final Color color;
}

/// Spending by category: donut with a legend listing name, amount and share.
class CategoryDonut extends StatefulWidget {
  const CategoryDonut({super.key, required this.slices, required this.symbol});
  final List<DonutSlice> slices;
  final String symbol;

  @override
  State<CategoryDonut> createState() => _CategoryDonutState();
}

class _CategoryDonutState extends State<CategoryDonut> {
  int? _touched;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final total = widget.slices.fold<int>(0, (s, e) => s + e.cents);
    String pct(int c) => total == 0 ? '0%' : '${(c * 100 / total).toStringAsFixed(c * 100 ~/ total < 10 ? 1 : 0)}%';
    final t = _touched;
    return Column(
      children: [
        SizedBox(
          height: 190,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: 58,
                  startDegreeOffset: -90,
                  pieTouchData: PieTouchData(
                    touchCallback: (event, resp) {
                      final i = resp?.touchedSection?.touchedSectionIndex;
                      if (!event.isInterestedForInteractions || i == null || i < 0) {
                        if (_touched != null) setState(() => _touched = null);
                        return;
                      }
                      if (i != _touched) setState(() => _touched = i);
                    },
                  ),
                  sections: [
                    for (var i = 0; i < widget.slices.length; i++)
                      PieChartSectionData(
                        value: widget.slices[i].cents.toDouble(),
                        color: widget.slices[i].color,
                        radius: t == i ? 30 : 24,
                        showTitle: false,
                        borderSide: BorderSide(color: p.card, width: 0),
                      ),
                  ],
                ),
                duration: const Duration(milliseconds: 200),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    t == null ? 'Total spent' : widget.slices[t].label,
                    style: TextStyle(color: p.muted, fontSize: 12),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    Money.format(t == null ? total : widget.slices[t].cents, widget.symbol,
                        showCents: false),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                  ),
                  if (t != null)
                    Text(pct(widget.slices[t].cents),
                        style: TextStyle(color: p.muted, fontSize: 12)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < widget.slices.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                      color: widget.slices[i].color, borderRadius: BorderRadius.circular(3)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(widget.slices[i].label,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                Text(pct(widget.slices[i].cents),
                    style: TextStyle(color: p.muted, fontSize: 13)),
                const SizedBox(width: 12),
                SizedBox(
                  width: 96,
                  child: Text(
                    Money.format(widget.slices[i].cents, widget.symbol),
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Grouped income vs expense bars per month, with a legend.
class IncomeExpenseChart extends StatelessWidget {
  const IncomeExpenseChart({
    super.key,
    required this.labels,
    required this.tooltipLabels,
    required this.income,
    required this.expense,
    required this.symbol,
  });
  final List<String> labels;
  final List<String> tooltipLabels;
  final List<int> income;
  final List<int> expense;
  final String symbol;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final maxY = _niceMax([...income, ...expense].fold(0, math.max));
    Widget legend(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 6),
          Text(t, style: TextStyle(color: p.muted, fontSize: 12.5)),
        ]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          legend(p.chartIncome, 'Income'),
          const SizedBox(width: 16),
          legend(p.chartExpense, 'Expenses'),
        ]),
        const SizedBox(height: 14),
        SizedBox(
          height: 190,
          child: BarChart(
            BarChartData(
              maxY: maxY,
              minY: 0,
              gridData: _grid(p, maxY),
              borderData: FlBorderData(
                  show: true, border: Border(bottom: BorderSide(color: p.border))),
              titlesData: _titles(p,
                  maxY: maxY, label: (i) => labels[i], showLabel: (i) => i < labels.length),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => p.surface,
                  tooltipBorder: BorderSide(color: p.border),
                  getTooltipItem: (group, _, rod, rodIndex) => BarTooltipItem(
                    '${tooltipLabels[group.x]}\n',
                    TextStyle(color: p.muted, fontSize: 12),
                    children: [
                      TextSpan(
                        text:
                            '${rodIndex == 0 ? 'Income' : 'Expenses'}: ${Money.format(rodIndex == 0 ? income[group.x] : expense[group.x], symbol)}',
                        style: TextStyle(color: p.text, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
              barGroups: [
                for (var i = 0; i < labels.length; i++)
                  BarChartGroupData(x: i, barsSpace: 2, barRods: [
                    BarChartRodData(
                      toY: income[i].toDouble(),
                      width: 10,
                      color: p.chartIncome,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                    ),
                    BarChartRodData(
                      toY: expense[i].toDouble(),
                      width: 10,
                      color: p.chartExpense,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                    ),
                  ]),
              ],
            ),
            duration: const Duration(milliseconds: 250),
          ),
        ),
      ],
    );
  }
}
