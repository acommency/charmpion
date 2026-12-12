import 'package:flutter/material.dart';

/// The Charmpion logo: the CH charm necklace above the wordmark and
/// "Handmade accessories".
class CharmpionLogo extends StatelessWidget {
  const CharmpionLogo({super.key, this.height = 120});
  final double height;

  @override
  Widget build(BuildContext context) => Image.asset('assets/brand/logo.png',
      height: height,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'Charmpion – Handmade accessories');
}

/// The CH mark beside the wordmark, for headers.
class CharmpionWordmark extends StatelessWidget {
  const CharmpionWordmark({super.key, this.height = 42});
  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Charmpion',
        image: true,
        child: ExcludeSemantics(
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Image.asset('assets/brand/logo_mark.png',
                height: height, filterQuality: FilterQuality.medium),
            SizedBox(width: height * .14),
            Image.asset('assets/brand/logo_wordmark.png',
                height: height * .6, filterQuality: FilterQuality.medium),
          ]),
        ),
      );
}
