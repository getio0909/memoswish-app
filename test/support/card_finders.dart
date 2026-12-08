import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/presentation/feed/widgets/card_view.dart';

Finder activeCardGesture(WidgetTester tester) {
  final card = tester.widget<LearnCardView>(
    find.byWidgetPredicate((widget) => widget is LearnCardView && widget.isActive),
  );
  return find.byKey(ValueKey(('card-gesture', card.key)));
}
