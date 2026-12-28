import 'package:flutter/material.dart';

import '../../l10n/localization.dart';
import '../../layout/paper.dart';

class StudyLoadingCard extends StatelessWidget {
  const StudyLoadingCard({super.key});

  @override
  Widget build(BuildContext context) => DeskCard(title: stringsOf(context).loading, live: true);
}
