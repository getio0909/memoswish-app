import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/presentation/layout/labeled_field.dart';

/// 按输入框上方的标签找到那个框。
Finder fieldLabeled(String label) =>
    find.descendant(of: find.widgetWithText(LabeledField, label), matching: find.byType(TextField));
