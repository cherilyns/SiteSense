import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'controller.dart';
import 'licenses.dart';
import 'sample.dart';

abstract final class AppColors {
  static const background = Color(0xfffaf8f5);
  static const surface = Color(0xfffffefd);
  static const text = Color(0xff303c42);
  static const muted = Color(0xff59686e);
  static const primary = Color(0xff476b60);
  static const peach = Color(0xfffbe4d9);
  static const lavender = Color(0xffeee6fa);
  static const mint = Color(0xffdff1e9);
  static const temperature = Color(0xff95543d);
  static const solar = Color(0xff735895);
  static const wind = Color(0xff356f60);
  static const warning = Color(0xff846022);
  static const grid = Color(0xffe5e4e0);
}

void main() {
  registerSiteSenseLicenses();
  runApp(const SiteSenseApp());
}

class SiteSenseApp extends StatelessWidget {
  const SiteSenseApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'SiteSense',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        brightness: Brightness.light,
      ),
      scaffoldBackgroundColor: AppColors.background,
      fontFamily: 'Roboto',
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.text,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: const CardThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20)),
        ),
      ),
    ),
    home: const Dashboard(),
  );
}

class Dashboard extends StatefulWidget {
  const Dashboard({super.key});
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> with WidgetsBindingObserver {
  final controller = SensorController();
  Timer? clock;
  int minutes = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(controller.initialize());
    clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(controller.refresh());
  }

  @override
  void dispose() {
    clock?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    controller.dispose();
    super.dispose();
  }

  Future<void> export(BuildContext buttonContext) async {
    final messenger = ScaffoldMessenger.of(context);
    final data = controller.history;
    try {
      final box = buttonContext.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(
        ShareParams(
          title: controller.demo ? 'SiteSense DEMO data' : 'SiteSense readings',
          files: [
            XFile.fromData(
              Uint8List.fromList(utf8.encode(samplesCsv(data))),
              mimeType: 'text/csv',
            ),
          ],
          fileNameOverrides: [
            controller.demo ? 'sitesense_DEMO.csv' : 'sitesense.csv',
          ],
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('Export failed: $error')));
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final history = controller.history;
      final selectedDevice =
          controller.deviceId ?? (history.isEmpty ? null : history.last.device);
      final deviceHistory = history
          .where((s) => s.device == selectedDevice)
          .toList();
      final sample =
          controller.latest ??
          (deviceHistory.isEmpty ? null : deviceHistory.last);
      final age = sample == null
          ? null
          : DateTime.now().difference(sample.time).inSeconds;
      final active = controller.connected || controller.demo;
      final stale = !active || (age != null && age > 30);
      final visible = deviceHistory
          .where(
            (s) =>
                minutes == 0 ||
                s.time.isAfter(
                  DateTime.now().subtract(Duration(minutes: minutes)),
                ),
          )
          .toList();
      return Scaffold(
        appBar: AppBar(
          title: const Text('SiteSense'),
          actions: [
            IconButton(
              tooltip: 'Open-source licenses',
              onPressed: () => showLicensePage(
                context: context,
                applicationName: 'SiteSense',
                applicationVersion: '1.0.0',
              ),
              icon: const Icon(Icons.info_outline),
            ),
            Builder(
              builder: (buttonContext) => IconButton(
                tooltip: 'Export CSV',
                onPressed: history.isEmpty ? null : () => export(buttonContext),
                icon: const Icon(Icons.ios_share),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const Text(
                    'Sensor dashboard',
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                controller.demo
                                    ? Icons.science_outlined
                                    : Icons.bluetooth,
                                color: active
                                    ? AppColors.wind
                                    : AppColors.muted,
                              ),
                              const SizedBox(width: 10),
                              Expanded(child: Text(controller.message)),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (!controller.demo) ...[
                            Text(
                              controller.historyFrom == null
                                  ? 'Choose dates or one hour (phone local time)'
                                  : '${controller.historyFrom!.toLocal()} to ${controller.historyTo!.toLocal()}',
                            ),
                            Wrap(
                              spacing: 8,
                              children: [
                                FilledButton.tonal(
                                  onPressed:
                                      !controller.connected ||
                                          controller.loadingHistory
                                      ? null
                                      : () => controller.loadHistory(),
                                  child: Text(
                                    controller.loadingHistory
                                        ? 'Reading SD…'
                                        : 'Load last 24 hours',
                                  ),
                                ),
                                OutlinedButton(
                                  onPressed:
                                      !controller.connected ||
                                          controller.loadingHistory
                                      ? null
                                      : () async {
                                          final now = DateTime.now();
                                          final range =
                                              await showDateRangePicker(
                                                context: context,
                                                firstDate: DateTime(2020),
                                                lastDate: now,
                                                initialDateRange: DateTimeRange(
                                                  start: now.subtract(
                                                    const Duration(days: 1),
                                                  ),
                                                  end: now,
                                                ),
                                              );
                                          if (range == null || !mounted) return;
                                          final end = range.end;
                                          await controller.loadHistory(
                                            from: range.start,
                                            to: DateTime(
                                              end.year,
                                              end.month,
                                              end.day + 1,
                                            ),
                                          );
                                        },
                                  child: const Text('Choose dates'),
                                ),
                                OutlinedButton(
                                  onPressed:
                                      !controller.connected ||
                                          controller.loadingHistory
                                      ? null
                                      : () async {
                                          final now = DateTime.now();
                                          final date = await showDatePicker(
                                            context: context,
                                            initialDate: now,
                                            firstDate: DateTime(2020),
                                            lastDate: now,
                                          );
                                          if (date == null ||
                                              !context.mounted) {
                                            return;
                                          }
                                          final time = await showTimePicker(
                                            helpText: 'Select hour (minutes are ignored)',
                                            context: context,
                                            initialTime: TimeOfDay(
                                              hour: now.hour,
                                              minute: 0,
                                            ),
                                          );
                                          if (time == null || !mounted) return;
                                          final start = DateTime(
                                            date.year,
                                            date.month,
                                            date.day,
                                            time.hour,
                                          );
                                          await controller.loadHistory(
                                            from: start,
                                            to: start.add(
                                              const Duration(hours: 1),
                                            ),
                                          );
                                        },
                                  child: const Text('Choose hour'),
                                ),
                                if (controller.loadingHistory)
                                  TextButton(
                                    onPressed: controller.cancelHistory,
                                    child: const Text('Cancel download'),
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              FilledButton.icon(
                                onPressed: controller.scanning
                                    ? null
                                    : controller.scan,
                                icon: const Icon(Icons.search),
                                label: Text(
                                  controller.scanning
                                      ? 'Searching…'
                                      : 'Find SiteSense',
                                ),
                              ),
                              if (active || controller.scanning)
                                OutlinedButton(
                                  onPressed: controller.disconnect,
                                  child: const Text('Disconnect'),
                                ),
                              if (controller.connected)
                                TextButton(
                                  onPressed: controller.refresh,
                                  child: const Text('Refresh'),
                                ),
                              if (!active && !controller.scanning)
                                TextButton(
                                  onPressed: controller.startDemo,
                                  child: const Text('Try demo'),
                                ),
                            ],
                          ),
                          if (controller.demo)
                            const Padding(
                              padding: EdgeInsets.only(top: 10),
                              child: Text(
                                'SIMULATED DATA · Demo readings are never saved as sensor history.',
                                style: TextStyle(color: AppColors.warning),
                              ),
                            ),
                          if (!controller.mobile && !controller.demo)
                            const Padding(
                              padding: EdgeInsets.only(top: 10),
                              child: Text(
                                'Browser preview supports demo mode. Live BLE requires the mobile app.',
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (!active)
                    ...controller.devices.values.map(
                      (d) => Card(
                        child: ListTile(
                          leading: const Icon(Icons.sensors),
                          title: Text(d.name.isEmpty ? 'SiteSense' : d.name),
                          subtitle: Text('${d.id}\n${d.rssi} dBm'),
                          isThreeLine: true,
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => controller.connect(d),
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    sample == null
                        ? 'Waiting for your first sample'
                        : '${stale ? 'Saved / stale reading' : 'Latest reading'} · ${timeLabel(sample.time)}'
                              '${age == null ? '' : ' · ${age < 0 ? 0 : age}s ago'}',
                    style: TextStyle(
                      color: stale ? AppColors.warning : AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final width = constraints.maxWidth >= 650
                          ? (constraints.maxWidth - 24) / 3
                          : constraints.maxWidth;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          metric(
                            width,
                            'Temperature',
                            '°C',
                            2,
                            sample,
                            AppColors.temperature,
                          ),
                          metric(
                            width,
                            'Solar irradiance',
                            'W/m²',
                            3,
                            sample,
                            AppColors.solar,
                          ),
                          metric(
                            width,
                            'Wind speed',
                            'm/s',
                            12,
                            sample,
                            AppColors.wind,
                          ),
                          metric(
                            width,
                            'Solar panel voltage',
                            'V',
                            14,
                            sample,
                            AppColors.solar,
                          ),
                          metric(
                            width,
                            'Battery voltage',
                            'V',
                            15,
                            sample,
                            AppColors.wind,
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'Over time',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final m in [5, 30, 0])
                        ChoiceChip(
                          label: Text(m == 0 ? 'All loaded' : '$m min'),
                          selected: minutes == m,
                          onSelected: (_) => setState(() => minutes = m),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'SD recording time · gaps indicate missing or invalid readings.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  for (final spec in [
                    (2, 'Temperature · °C', AppColors.temperature),
                    (3, 'Solar irradiance · W/m²', AppColors.solar),
                    (12, 'Wind speed · m/s', AppColors.wind),
                    (14, 'Solar panel voltage / V', AppColors.solar),
                    (15, 'Battery voltage / V', AppColors.wind),
                  ])
                    chart(visible, spec.$1, spec.$2, spec.$3),
                  const SizedBox(height: 8),
                  Card(
                    child: ExpansionTile(
                      title: const Text('All sensor fields'),
                      subtitle: Text(
                        'SD: ${sample?.values[10] ?? '—'} · ${history.length} SD points loaded',
                      ),
                      children: [
                        for (final field in fieldNames.entries)
                          ListTile(
                            dense: true,
                            title: Text(field.value),
                            trailing: Text(sample?.values[field.key] ?? '—'),
                          ),
                      ],
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'The node logs to SD every minute without a phone connection. '
                      'History is downloaded from SD and kept only in memory. '
                      'Connect once after each node restart to set its clock. '
                      'Undated records are excluded from date searches.',
                      style: TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                  ),
                  if (!controller.demo && history.isNotEmpty)
                    TextButton(
                      onPressed: () async {
                        final clear = await showDialog<bool>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('Clear downloaded history?'),
                            content: const Text(
                              'This clears the current download from memory. '
                              'This does not affect the node’s SD card.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context, false),
                                child: const Text('Cancel'),
                              ),
                              TextButton(
                                onPressed: () => Navigator.pop(context, true),
                                child: const Text('Delete'),
                              ),
                            ],
                          ),
                        );
                        if (clear == true) await controller.clearHistory();
                      },
                      child: const Text('Clear downloaded history'),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget metric(
    double width,
    String title,
    String unit,
    int id,
    Sample? sample,
    Color color,
  ) {
    final value = sample?.measurement(id);
    final raw = sample?.values[id];
    return SizedBox(
      width: width,
      child: Card(
        margin: EdgeInsets.zero,
        color: id == 2
            ? AppColors.peach
            : id == 3
            ? AppColors.lavender
            : AppColors.mint,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(color: AppColors.muted)),
              const SizedBox(height: 8),
              Text(
                value == null ? '—' : value.toStringAsFixed(id == 3 ? 0 : 2),
                style: TextStyle(
                  fontSize: 38,
                  fontWeight: FontWeight.w500,
                  color: color,
                ),
              ),
              Text(
                value == null
                    ? (raw == null ? 'Waiting for data' : 'Sensor: $raw')
                    : unit,
                style: const TextStyle(color: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget chart(List<Sample> samples, int id, String title, Color color) {
    final start = samples.isEmpty ? DateTime.now() : samples.first.time;
    final spots = <FlSpot>[];
    DateTime? previous;
    for (final s in samples) {
      final value = s.measurement(id);
      if (previous != null &&
          s.time.difference(previous).inSeconds > (controller.demo ? 25 : 90)) {
        spots.add(FlSpot.nullSpot);
      }
      spots.add(
        value == null
            ? FlSpot.nullSpot
            : FlSpot(s.time.difference(start).inMilliseconds / 1000, value),
      );
      previous = s.time;
    }
    final hasData = spots.any((p) => p != FlSpot.nullSpot);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 24, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 170,
              child: !hasData
                  ? const Center(
                      child: Text(
                        'No valid readings in this time range.',
                        style: TextStyle(color: AppColors.muted),
                      ),
                    )
                  : LineChart(
                      LineChartData(
                        minX: 0,
                        maxX: samples.length < 2
                            ? 10
                            : samples.last.time
                                          .difference(start)
                                          .inMilliseconds /
                                      1000 +
                                  1,
                        lineBarsData: [
                          LineChartBarData(
                            spots: spots,
                            color: color,
                            isCurved: false,
                            barWidth: 2,
                            dotData: const FlDotData(show: true),
                            belowBarData: BarAreaData(
                              show: true,
                              color: color.withValues(alpha: .08),
                            ),
                          ),
                        ],
                        gridData: FlGridData(
                          drawVerticalLine: false,
                          getDrawingHorizontalLine: (_) => const FlLine(
                            color: AppColors.grid,
                            strokeWidth: 1,
                          ),
                        ),
                        borderData: FlBorderData(show: false),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 45,
                              getTitlesWidget: (value, meta) => Text(
                                value.toStringAsFixed(id == 3 ? 0 : 1),
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: AppColors.muted,
                                ),
                              ),
                            ),
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 25,
                              interval: samples.length < 2
                                  ? 10
                                  : (samples.last.time
                                                .difference(start)
                                                .inSeconds /
                                            3)
                                        .clamp(1, double.infinity),
                              getTitlesWidget: (value, meta) => Padding(
                                padding: const EdgeInsets.only(top: 7),
                                child: Text(
                                  timeLabel(
                                    start.add(Duration(seconds: value.round())),
                                  ),
                                  style: const TextStyle(
                                    fontSize: 9,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        lineTouchData: LineTouchData(
                          touchTooltipData: LineTouchTooltipData(
                            getTooltipColor: (_) => AppColors.surface,
                            getTooltipItems: (items) => items
                                .map(
                                  (p) => LineTooltipItem(
                                    '${timeLabel(start.add(Duration(seconds: p.x.round())))}\n${p.y.toStringAsFixed(2)}',
                                    TextStyle(color: color),
                                  ),
                                )
                                .toList(),
                          ),
                        ),
                      ),
                      duration: Duration.zero,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

String timeLabel(DateTime time) {
  final local = time.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
}
