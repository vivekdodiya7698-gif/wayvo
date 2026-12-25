import 'dart:math' as math;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:material_ui/material_ui.dart';
import '../../../core/maps/road_matching.dart';
import '../../../core/theme/app_colors.dart';
import '../../stays/data/stays_model.dart';
import '../data/fuel_calculator_model.dart';

/// Maps the user's selected [TravelMode] (and EV option) to a clear icon.
IconData vehicleIconFor(TravelMode mode, {FuelType? fuelType}) {
  switch (mode) {
    case TravelMode.bike:
      return Icons.two_wheeler_rounded;
    case TravelMode.publicTransport:
      return Icons.directions_bus_rounded;
    case TravelMode.car:
      return fuelType == FuelType.ev
          ? Icons.electric_car_rounded
          : Icons.directions_car_rounded;
  }
}

/// Label for the currently selected navigation vehicle.
String vehicleLabelFor(TravelMode mode, {FuelType? fuelType}) {
  if (mode == TravelMode.car && fuelType == FuelType.ev) {
    return 'EV Car';
  }
  return mode.label;
}

/// Directional vehicle badge that rotates smoothly along [bearingDegrees].
/// At 0° (North), the directional pointer faces straight up.
class VehicleNavigationMarkerWidget extends StatelessWidget {
  const VehicleNavigationMarkerWidget({
    super.key,
    required this.travelMode,
    required this.bearingDegrees,
    this.fuelType,
    this.isSnappedToRoute = true,
  });

  final TravelMode travelMode;
  final double bearingDegrees;
  final FuelType? fuelType;
  final bool isSnappedToRoute;

  @override
  Widget build(BuildContext context) {
    final radians = bearingDegrees * math.pi / 180.0;
    final icon = vehicleIconFor(travelMode, fuelType: fuelType);
    final accent = isSnappedToRoute ? AppColors.primary : AppColors.warning;

    return Tooltip(
      message: vehicleLabelFor(travelMode, fuelType: fuelType),
      child: Transform.rotate(
        angle: radians,
        child: SizedBox(
          width: 56,
          height: 56,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Subtle forward direction cone/halo
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
              ),
              // Forward heading nose triangle (points North at 0°)
              Positioned(
                top: 0,
                child: CustomPaint(
                  size: const Size(14, 10),
                  painter: _DirectionNosePainter(color: accent),
                ),
              ),
              // Vehicle puck
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: accent, width: 3),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black38,
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Icon(
                  icon,
                  size: 19,
                  color: AppColors.navy,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DirectionNosePainter extends CustomPainter {
  const _DirectionNosePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final border = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    final path = Path()
      ..moveTo(size.width / 2, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(path, paint);
    canvas.drawPath(path, border);
  }

  @override
  bool shouldRepaint(covariant _DirectionNosePainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Smoothly animated [MarkerLayer] that interpolates the selected vehicle marker
/// along real GPS updates (never animates artificially when GPS is unavailable).
class AnimatedVehicleLayer extends StatefulWidget {
  const AnimatedVehicleLayer({
    super.key,
    required this.targetPosition,
    required this.targetBearingDegrees,
    required this.travelMode,
    this.fuelType,
    this.isSnappedToRoute = true,
  });

  final LatLng? targetPosition;
  final double targetBearingDegrees;
  final TravelMode travelMode;
  final FuelType? fuelType;
  final bool isSnappedToRoute;

  @override
  State<AnimatedVehicleLayer> createState() => _AnimatedVehicleLayerState();
}

class _AnimatedVehicleLayerState extends State<AnimatedVehicleLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _curved;

  LatLng? _fromPos;
  LatLng? _toPos;
  double _fromBearing = 0.0;
  double _toBearing = 0.0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );
    _curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    _fromPos = widget.targetPosition;
    _toPos = widget.targetPosition;
    _fromBearing = widget.targetBearingDegrees;
    _toBearing = widget.targetBearingDegrees;
    _controller.value = 1.0;
  }

  @override
  void didUpdateWidget(covariant AnimatedVehicleLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextPos = widget.targetPosition;
    if (nextPos == null) {
      _fromPos = null;
      _toPos = null;
      return;
    }

    if (_toPos == null) {
      _fromPos = nextPos;
      _toPos = nextPos;
      _fromBearing = widget.targetBearingDegrees;
      _toBearing = widget.targetBearingDegrees;
      _controller.value = 1.0;
      return;
    }

    final jumpMeters = RoadMatcher.distanceMeters(_toPos!, nextPos);
    final bearingDelta = RoadMatcher.shortestAngleDeltaDegrees(
      _toBearing,
      widget.targetBearingDegrees,
    ).abs();

    // Only animate when a meaningful real GPS coordinate or heading update arrives.
    if (jumpMeters < 0.5 && bearingDelta < 1.0) {
      return;
    }

    final currentPos = RoadMatcher.lerpLatLng(_fromPos!, _toPos!, _curved.value);
    final currentBearing = RoadMatcher.lerpBearingDegrees(
      _fromBearing,
      _toBearing,
      _curved.value,
    );

    // Avoid unrealistically slow slides across huge teleports (> 5 km).
    if (jumpMeters > 5000.0) {
      _fromPos = nextPos;
      _toPos = nextPos;
      _fromBearing = widget.targetBearingDegrees;
      _toBearing = widget.targetBearingDegrees;
      _controller.value = 1.0;
      return;
    }

    _fromPos = currentPos;
    _toPos = nextPos;
    _fromBearing = currentBearing;
    _toBearing = widget.targetBearingDegrees;
    _controller.forward(from: 0.0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_toPos == null || _fromPos == null) {
      return const MarkerLayer(markers: []);
    }

    return AnimatedBuilder(
      animation: _curved,
      builder: (context, _) {
        final pos = RoadMatcher.lerpLatLng(_fromPos!, _toPos!, _curved.value);
        final bearing = RoadMatcher.lerpBearingDegrees(
          _fromBearing,
          _toBearing,
          _curved.value,
        );
        return MarkerLayer(
          markers: [
            Marker(
              point: pos,
              width: 56,
              height: 56,
              child: VehicleNavigationMarkerWidget(
                travelMode: widget.travelMode,
                fuelType: widget.fuelType,
                bearingDegrees: bearing,
                isSnappedToRoute: widget.isSnappedToRoute,
              ),
            ),
          ],
        );
      },
    );
  }
}
