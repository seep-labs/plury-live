// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';

/// Plury's logo with "Live" beside it.
class PluryLiveLogo extends StatelessWidget {
  const PluryLiveLogo({super.key, this.height = 44});

  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Semantics(
      label: 'Plury Live',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(dark ? 'assets/logo/plury_on_dark.png' : 'assets/logo/plury.png', height: height),
          SizedBox(width: height * 0.2),
          Container(
            // Level with the letters, which sit below the middle of the logo.
            margin: EdgeInsets.only(top: height * 0.3),
            padding: EdgeInsets.symmetric(horizontal: height * 0.18, vertical: height * 0.06),
            decoration: BoxDecoration(
              color: theme.colorScheme.tertiary,
              borderRadius: BorderRadius.circular(height * 0.16),
            ),
            child: Text(
              'Live',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: theme.colorScheme.onTertiary,
                fontSize: height * 0.32,
                height: 1.2,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The logo and name of Seep Labs, who make Plury.
class SeepLabsLogo extends StatelessWidget {
  const SeepLabsLogo({super.key, this.height = 28});

  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          dark ? 'assets/logo/seep_labs_on_dark.png' : 'assets/logo/seep_labs.png',
          height: height,
          excludeFromSemantics: true,
        ),
        SizedBox(width: height * 0.3),
        Text('Seep Labs', style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600)),
      ],
    );
  }
}
