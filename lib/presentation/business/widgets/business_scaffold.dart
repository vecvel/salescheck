import 'package:flutter/material.dart';

import '../../../core/layout/adaptive.dart';
import '../../../core/theme/colors.dart';
import '../../common/page_header.dart';

/// Page frame for the Business pages: back button, title, optional trailing
/// action and a body on the page background.
class BusinessScaffold extends StatelessWidget {
  final String title;
  final Widget body;
  final Widget? trailing;

  const BusinessScaffold({
    super.key,
    required this.title,
    required this.body,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.page,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Lines up with the body's readable column on tablets.
            ReadableGutter(
              builder: (context, gutter) =>
                  PageHeader(title: title, trailing: trailing, inset: gutter),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}
