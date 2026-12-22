import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../milestones/data/models/local/person_collection.dart';

const kProfileTimelineHint =
    'Añade tu fecha de nacimiento y una foto para situarte en tu línea del tiempo.';

bool profileNeedsTimelineHint(PersonCollection person) {
  final missingBirth = person.birthDate == null;
  final missingPhoto = (person.faceImagePath ?? '').trim().isEmpty;
  return missingBirth || missingPhoto;
}

class ProfileTimelineHint extends StatelessWidget {
  const ProfileTimelineHint({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Text(
        kProfileTimelineHint,
        style: AppTheme.uiSecondary.copyWith(color: AppTheme.sepia),
      ),
    );
  }
}
