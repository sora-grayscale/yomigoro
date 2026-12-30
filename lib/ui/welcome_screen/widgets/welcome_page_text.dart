import 'package:flutter/material.dart';

class WelcomePageText extends StatelessWidget {
  const WelcomePageText({
    super.key,
    required this.descriptions,
    required this.image,
  });

  final List<String> descriptions;
  final Widget image;

  @override
  Widget build(BuildContext context) {
    // all of it is seen with large words or on a small screen, by scrolling
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(children: [
                  for (final description in descriptions)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 24),
                      child: Text(
                        description,
                        style: const TextStyle(fontSize: 20),
                        textAlign: TextAlign.center,
                      ),
                    ),
                ]),
                image,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
