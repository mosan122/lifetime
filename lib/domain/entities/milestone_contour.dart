import 'package:equatable/equatable.dart';

class ContourPoint extends Equatable {
  final double latitude;
  final double longitude;

  const ContourPoint({
    required this.latitude,
    required this.longitude,
  });

  @override
  List<Object?> get props => [latitude, longitude];
}

class MilestoneContour extends Equatable {
  final String? name;
  final List<ContourPoint> ring;

  const MilestoneContour({
    this.name,
    required this.ring,
  });

  bool get hasRing => ring.length >= 3;

  @override
  List<Object?> get props => [name, ring];
}
