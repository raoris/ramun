import 'package:flutter/material.dart';

import 'config.dart';
import 'shell.dart';
import 'ui_kit.dart';

class HomeView extends StatelessWidget {
  const HomeView({super.key, required this.config, required this.onAction});

  final RemoteConfig config;
  final void Function(String) onAction;

  @override
  Widget build(BuildContext context) {
    final palette = config.palette;
    final banner = config.banner;
    final items = config.grid.items.where((item) => item.visible).toList();
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 9, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(banner.cornerRadius),
            onTap: () => onAction(banner.action),
            child: CornerBrackets(
              color: palette.primary,
              child: Container(
                height: banner.height,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colorFromHex(banner.backgroundColor, palette.surface),
                  borderRadius: BorderRadius.circular(banner.cornerRadius),
                  border: Border.all(color: palette.border),
                ),
                child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          banner.title,
                          style: TextStyle(
                            color: palette.primary,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          banner.headline,
                          style: TextStyle(
                            color: palette.onSurface,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          banner.body,
                          maxLines: 2,
                          style: TextStyle(color: palette.muted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    iconFor(banner.image),
                    size: 66,
                    color: palette.primary,
                  ),
                ],
              ),
            ),
            ),
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 1300
                  ? 8
                  : constraints.maxWidth >= 900
                      ? 6
                      : constraints.maxWidth >= 600
                          ? 4
                          : config.grid.columns;
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: items.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns < 1 ? 1 : columns,
                  crossAxisSpacing: config.grid.spacing,
                  mainAxisSpacing: config.grid.spacing,
                  childAspectRatio: 1,
                ),
                itemBuilder: (context, index) {
                  final item = items[index];
                  return Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(config.grid.cornerRadius),
                      onTap: () => onAction(item.action),
                      child: CornerBrackets(
                        color: palette.primary,
                        child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(config.grid.cornerRadius),
                          border: Border.all(color: palette.border),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(iconFor(item.icon), size: 32, color: palette.primary),
                            const SizedBox(height: 8),
                            Text(
                              item.label,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              style: TextStyle(
                                color: palette.onSurface,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}
