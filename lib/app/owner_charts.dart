part of 'full_app.dart';

typedef _ChartBucket = ({
  String start,
  String end,
  int cents,
  int issued,
  int redeemed,
});

class _DashboardCharts extends StatelessWidget {
  const _DashboardCharts({super.key, required this.rawSeries});
  final Object? rawSeries;

  @override
  Widget build(BuildContext context) {
    final rows = rawSeries as List?;
    if (rows == null) return const SizedBox.shrink();
    final buckets = [
      for (final row in rows)
        (
          start: row['startDate'] as String,
          end: row['endDate'] as String,
          cents: row['purchaseCents'] as int,
          issued: row['pointsIssued'] as int,
          redeemed: row['pointsRedeemed'] as int,
        ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final purchase = _ChartCard(buckets: buckets, purchases: true);
        final loyalty = _ChartCard(buckets: buckets, purchases: false);
        if (constraints.maxWidth >= 840) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: purchase),
              const SizedBox(width: 16),
              Expanded(child: loyalty),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [purchase, const SizedBox(height: 16), loyalty],
        );
      },
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.buckets, required this.purchases});

  final List<_ChartBucket> buckets;
  final bool purchases;

  String get _title => purchases
      ? 'Recorded purchase value over time'
      : 'Loyalty points issued vs. redeemed';

  String _dateLabel(_ChartBucket bucket) => bucket.start == bucket.end
      ? bucket.start
      : '${bucket.start} – ${bucket.end}';

  String _valueLabel(_ChartBucket bucket) => purchases
      ? _usd(bucket.cents)
      : '${bucket.issued} issued · ${bucket.redeemed} redeemed';

  void _showValues(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_title),
        content: SizedBox(
          width: 400,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: buckets.length,
            itemBuilder: (context, index) => ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(_dateLabel(buckets[index])),
              subtitle: Text(_valueLabel(buckets[index])),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          if (purchases)
            const Text('USD · Phnom Penh dates')
          else
            const Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                _ChartLegend(PherkColors.espresso, 'Issued'),
                _ChartLegend(PherkColors.gold, 'Redeemed'),
              ],
            ),
          const SizedBox(height: 20),
          if (buckets.isEmpty)
            const SizedBox(
              height: 144,
              child: Center(child: Text('No recorded activity yet.')),
            )
          else ...[
            SizedBox(
              height: 184,
              child: ExcludeSemantics(
                child: LayoutBuilder(
                  builder: (context, constraints) =>
                      _plot(context, constraints.maxWidth),
                ),
              ),
            ),
            if (buckets.any((bucket) => bucket.start != bucket.end))
              const Text('Dates are grouped for longer periods.'),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => _showValues(context),
                child: const Text('View values'),
              ),
            ),
          ],
        ],
      ),
    ),
  );

  Widget _plot(BuildContext context, double width) {
    final peak = buckets.fold<double>(
      0,
      (peak, bucket) => max(
        peak,
        purchases
            ? bucket.cents / 100
            : max(bucket.issued, bucket.redeemed).toDouble(),
      ),
    );
    final step = max(1, (peak / 4).ceil()).toDouble();
    final maxY = step * 4;
    final last = buckets.length - 1;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    final marks = width < 360 ? 2 : 4;
    final indices = {
      for (var i = 0; i <= marks; i++) (i * last / marks).round(),
    };
    final style = Theme.of(context).textTheme.labelSmall!;
    final titles = FlTitlesData(
      topTitles: const AxisTitles(),
      rightTitles: const AxisTitles(),
      leftTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          interval: step,
          reservedSize: 46,
          getTitlesWidget: (value, _) => Text(
            '${purchases ? r'$' : ''}${_axisNumber(value.toInt())}',
            style: style,
          ),
        ),
      ),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          interval: 1,
          reservedSize: 24,
          getTitlesWidget: (value, meta) {
            final index = value.toInt();
            if (value != index || !indices.contains(index)) {
              return const SizedBox.shrink();
            }
            return SideTitleWidget(
              meta: meta,
              fitInside: SideTitleFitInsideData.fromTitleMeta(meta),
              child: Text(buckets[index].start.substring(5), style: style),
            );
          },
        ),
      ),
    );
    final grid = FlGridData(
      drawVerticalLine: false,
      horizontalInterval: step,
      getDrawingHorizontalLine: (_) =>
          const FlLine(color: PherkColors.line, strokeWidth: 1),
    );
    if (purchases) {
      return LineChart(
        LineChartData(
          minX: last == 0 ? -1 : 0,
          maxX: max(1, last).toDouble(),
          minY: 0,
          maxY: maxY,
          gridData: grid,
          titlesData: titles,
          borderData: FlBorderData(show: false),
          lineBarsData: [
            LineChartBarData(
              spots: [
                for (var i = 0; i <= last; i++)
                  FlSpot(i.toDouble(), buckets[i].cents / 100),
              ],
              color: PherkColors.caramel,
              barWidth: 2,
              dotData: FlDotData(show: last < 10),
              belowBarData: BarAreaData(
                show: true,
                color: PherkColors.gold.withValues(alpha: .22),
              ),
            ),
          ],
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              getTooltipItems: (spots) => [
                for (final spot in spots)
                  LineTooltipItem(
                    '${_dateLabel(buckets[spot.x.toInt()])}\n${_valueLabel(buckets[spot.x.toInt()])}',
                    const TextStyle(color: Colors.white),
                  ),
              ],
            ),
          ),
        ),
        duration: duration,
      );
    }
    final rodWidth = ((width - 46) / buckets.length / 3)
        .clamp(1.0, 12.0)
        .toDouble();
    return BarChart(
      BarChartData(
        minY: 0,
        maxY: maxY,
        gridData: grid,
        titlesData: titles,
        borderData: FlBorderData(show: false),
        barGroups: [
          for (var i = 0; i <= last; i++)
            BarChartGroupData(
              x: i,
              barsSpace: rodWidth > 3 ? 3 : 1,
              barRods: [
                BarChartRodData(
                  toY: buckets[i].issued.toDouble(),
                  color: PherkColors.espresso,
                  width: rodWidth,
                ),
                BarChartRodData(
                  toY: buckets[i].redeemed.toDouble(),
                  color: PherkColors.gold,
                  width: rodWidth,
                ),
              ],
            ),
        ],
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipItem: (group, _, rod, index) => BarTooltipItem(
              '${_dateLabel(buckets[group.x])}\n${rod.toY.toInt()} ${index == 0 ? 'issued' : 'redeemed'}',
              const TextStyle(color: Colors.white),
            ),
          ),
        ),
      ),
      duration: duration,
    );
  }

  String _axisNumber(int value) {
    if (value >= 1000000) return '${(value / 1000000).toStringAsFixed(1)}m';
    if (value >= 1000) return '${(value / 1000).toStringAsFixed(1)}k';
    return '$value';
  }
}

class _ChartLegend extends StatelessWidget {
  const _ChartLegend(this.color, this.label);
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 10, height: 10, color: color),
      const SizedBox(width: 6),
      Flexible(child: Text(label)),
    ],
  );
}
