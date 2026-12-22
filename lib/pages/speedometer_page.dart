import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../controllers/tracking_controller.dart';
import '../core/app_colors.dart';
import '../utils/speed_calculator.dart';
import '../widgets/speed_gauge.dart';

class SpeedometerPage extends StatefulWidget {
  const SpeedometerPage({super.key});

  @override
  State<SpeedometerPage> createState() => _SpeedometerPageState();
}

class _SpeedometerPageState extends State<SpeedometerPage>
    with WidgetsBindingObserver {
  final _controller = TrackingController();
  static const double _maxSpeedKmh = SpeedCalculator.maxSpeedKmh;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _controller.handleLifecycle(state);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_refresh);
    _controller.dispose();
    super.dispose();
  }

  double get _speedKmh => _controller.speedKmh ?? 0;
  Duration get _elapsed => _controller.elapsed;
  double get _distanceMeters => _controller.distanceMeters;
  double get _averageSpeedKmh => _controller.averageSpeedKmh;
  bool get _isTracking => _controller.state == TrackingState.tracking;
  bool get _hasSession => _controller.hasSession;
  String get _statusMessage => _controller.statusMessage;

  String _formatDuration(Duration duration) {
    final hours = duration.inHours.toString().padLeft(2, '0');
    final minutes = (duration.inMinutes % 60).toString().padLeft(2, '0');
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }

  String _formatDistance(double meters) {
    if (meters >= 1000) {
      return '${(meters / 1000).toStringAsFixed(2)} km';
    }
    return '${meters.toStringAsFixed(0)} m';
  }

  // 注意：ButtonStyle.textStyle 会整体替换主题文字样式而非合并，
  // 因此必须显式基于主题样式派生，否则会丢失主题字体族。
  TextStyle _buttonTextStyle(
    BuildContext context, {
    required FontWeight weight,
  }) {
    final base = Theme.of(context).textTheme.labelLarge ?? const TextStyle();
    return base.copyWith(fontSize: 15, fontWeight: weight, letterSpacing: 0.6);
  }

  ButtonStyle _primaryButtonStyle(BuildContext context) =>
      FilledButton.styleFrom(
        backgroundColor: AppColors.accent,
        foregroundColor: const Color(0xFF04211D),
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: _buttonTextStyle(context, weight: FontWeight.w700),
      );

  ButtonStyle _secondaryButtonStyle(BuildContext context) =>
      OutlinedButton.styleFrom(
        foregroundColor: AppColors.textPrimary,
        backgroundColor: AppColors.card,
        side: const BorderSide(color: AppColors.border),
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: _buttonTextStyle(context, weight: FontWeight.w600),
      );

  Widget _card({required Widget child, required EdgeInsets padding}) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }

  Widget _stat(String label, String value) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            maxLines: 1,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            letterSpacing: 1.2,
            color: AppColors.textMuted,
          ),
        ),
      ],
    );
  }

  Widget _statsCard() {
    return _card(
      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
      child: Row(
        children: [
          Expanded(child: _stat('时间', _formatDuration(_elapsed))),
          const _StatDivider(),
          Expanded(child: _stat('距离', _formatDistance(_distanceMeters))),
          const _StatDivider(),
          Expanded(
            child: _stat('平均速度', '${_averageSpeedKmh.toStringAsFixed(1)} km/h'),
          ),
        ],
      ),
    );
  }

  Widget _statusPill() {
    final Color color =
        _controller.state == TrackingState.error ||
            (_isTracking && _controller.speedKmh == null)
        ? AppColors.arcMid
        : _isTracking
        ? AppColors.accent
        : (_hasSession ? AppColors.arcMid : AppColors.textMuted);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(color: color.withValues(alpha: 0.9), blurRadius: 9),
              ],
            ),
          ),
          const SizedBox(width: 9),
          Flexible(
            child: Text(
              _statusMessage,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _coordinates() {
    final position = _controller.lastPosition;
    final lat = position?.latitude.toStringAsFixed(6) ?? '-';
    final lng = position?.longitude.toStringAsFixed(6) ?? '-';

    return Text(
      'LAT $lat   LNG $lng',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 11,
        letterSpacing: 0.6,
        color: AppColors.textMuted,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    );
  }

  Widget _speedReadout(double speedKmh) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // FittedBox 兜底：极窄屏或超大系统字号下把读数整体等比缩小，避免溢出
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                _controller.speedKmh == null
                    ? '--'
                    : speedKmh.toStringAsFixed(1),
                style: const TextStyle(
                  fontSize: 52,
                  height: 1.05,
                  fontWeight: FontWeight.w300,
                  letterSpacing: -1.0,
                  color: AppColors.textPrimary,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'km/h',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.0,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        const Text(
          '实时速度',
          style: TextStyle(
            fontSize: 11,
            letterSpacing: 3.0,
            color: AppColors.textMuted,
          ),
        ),
      ],
    );
  }

  Widget _controls(BuildContext context) {
    if (_controller.isBusy) {
      return SizedBox(
        width: double.infinity,
        child: FilledButton(
          style: _primaryButtonStyle(context),
          onPressed: null,
          child: Text(
            _controller.state == TrackingState.starting
                ? '正在检查定位权限…'
                : '正在停止测速…',
          ),
        ),
      );
    }
    if (_isTracking) {
      return SizedBox(
        width: double.infinity,
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: _secondaryButtonStyle(context),
                onPressed: _controller.pause,
                icon: const Icon(Icons.pause_rounded, size: 20),
                label: const Text('暂停测速'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                style: _primaryButtonStyle(context),
                onPressed: _controller.end,
                icon: const Icon(Icons.stop_rounded, size: 20),
                label: const Text('结束测速'),
              ),
            ),
          ],
        ),
      );
    }

    if (_hasSession) {
      return SizedBox(
        width: double.infinity,
        child: Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: _primaryButtonStyle(context),
                onPressed: _controller.start,
                icon: const Icon(Icons.play_arrow_rounded, size: 20),
                label: const Text('继续测速'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                style: _secondaryButtonStyle(context),
                onPressed: _controller.end,
                icon: const Icon(Icons.stop_rounded, size: 20),
                label: const Text('结束测速'),
              ),
            ),
          ],
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        style: _primaryButtonStyle(context),
        onPressed: _controller.start,
        icon: const Icon(Icons.play_arrow_rounded, size: 20),
        label: const Text('开始测速'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final speedKmh = _speedKmh;

    return Scaffold(
      backgroundColor: AppColors.bgTop,
      appBar: AppBar(
        centerTitle: true,
        title: const Text(
          'SimpleSpeedometer',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            letterSpacing: 2.8,
            color: AppColors.textMuted,
          ),
        ),
      ),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.bgTop, AppColors.bgBottom],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final contentWidth = math.min(constraints.maxWidth, 420.0);
              final viewportHeight = constraints.maxHeight;

              // 表盘以外内容（读数/统计/状态/坐标/按钮及间距）的估算高度，
              // 用于在矮屏上优先压缩表盘，保证功能按钮一屏可见；高屏上限制上限，
              // 避免表盘被拉伸后四周留白过多。
              const double fixedContentHeight = 300.0;
              const double gaugeBlockMinHeight = 168.0;
              const double gaugeBlockMaxHeight = 340.0;
              final gaugeBlockHeight = (viewportHeight - fixedContentHeight)
                  .clamp(gaugeBlockMinHeight, gaugeBlockMaxHeight);

              return SingleChildScrollView(
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: contentWidth,
                      minHeight: math.max(0, viewportHeight - 16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            height: gaugeBlockHeight,
                            child: SpeedGauge(
                              speedKmh: speedKmh,
                              maxSpeedKmh: _maxSpeedKmh,
                              hasReading: _controller.speedKmh != null,
                            ),
                          ),
                          _speedReadout(speedKmh),
                          const SizedBox(height: 14),
                          _statsCard(),
                          const SizedBox(height: 12),
                          _statusPill(),
                          const SizedBox(height: 8),
                          _coordinates(),
                          const SizedBox(height: 14),
                          _controls(context),
                          if (_controller.canOpenSettings)
                            TextButton(
                              onPressed: _controller.openSettings,
                              child: const Text('打开系统设置'),
                            ),
                          const SizedBox(height: 6),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _StatDivider extends StatelessWidget {
  const _StatDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      color: AppColors.border,
    );
  }
}
