import 'package:flutter/material.dart';

import 'config.dart';

/// One reusable horizontal page-swipe engine for every module.
///
/// A screen with a `swipe.pages` list becomes a [PageView]: each page
/// renders another screen through [pageBuilder]. Page order, ids,
/// visibility and swipe enable/disable all come from JSON — pages can
/// be added, removed or reordered without rebuilding the APK (as long
/// as the referenced screens already have components).
///
/// The current page index lives in the app shell (keyed by module id)
/// so it survives navigating away and back; each page's vertical scroll
/// position is preserved via `PageStorageKey` on the page scroll views.
class ModulePager extends StatefulWidget {
  const ModulePager({
    super.key,
    required this.config,
    required this.swipe,
    required this.moduleId,
    required this.pageBuilder,
    this.initialPage = 0,
    this.onPageChanged,
  });

  final RemoteConfig config;
  final SwipeConfig swipe;

  /// Used to persist the current page index in the app shell.
  final String moduleId;

  /// Renders one page (the app shell's screen router). Pages render
  /// without their own swipe config — pagers never nest.
  final Widget Function(String screenId) pageBuilder;

  final int initialPage;
  final ValueChanged<int>? onPageChanged;

  @override
  State<ModulePager> createState() => _ModulePagerState();
}

class _ModulePagerState extends State<ModulePager> {
  late final PageController _controller;
  late int _index;

  List<SwipePage> get _pages => widget.swipe.pages
      .where((page) => page.visible && page.screen.isNotEmpty)
      .toList();

  @override
  void initState() {
    super.initState();
    final count = _pages.length;
    _index = count == 0
        ? 0
        : widget.initialPage.clamp(0, count - 1).toInt();
    _controller = PageController(initialPage: _index);
  }

  @override
  void didUpdateWidget(covariant ModulePager oldWidget) {
    super.didUpdateWidget(oldWidget);
    final count = _pages.length;
    if (count == 0) return;
    final target = widget.initialPage.clamp(0, count - 1).toInt();
    if (target != _index && _controller.hasClients) {
      _controller.animateToPage(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
      _index = target;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = _pages;
    if (pages.isEmpty) return const SizedBox.shrink();
    // Single page: no pager chrome, render directly.
    if (pages.length == 1) return widget.pageBuilder(pages.first.screen);
    if (_index >= pages.length) _index = pages.length - 1;
    final palette = widget.config.palette;
    return Stack(
      children: [
        PageView(
          controller: _controller,
          physics: widget.swipe.enabled
              ? const AlwaysScrollableScrollPhysics()
              : const NeverScrollableScrollPhysics(),
          onPageChanged: (index) {
            if (!mounted) return;
            setState(() => _index = index);
            widget.onPageChanged?.call(index);
          },
          children: [
            for (final page in pages) widget.pageBuilder(page.screen),
          ],
        ),
        if (widget.swipe.indicator)
          Positioned(
            left: 0,
            right: 0,
            bottom: widget.swipe.indicatorBottomDp,
            child: Center(
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: widget.swipe.indicatorPaddingHDp,
                  vertical: widget.swipe.indicatorPaddingVDp,
                ),
                decoration: BoxDecoration(
                  color: palette.surface.withOpacity(
                    widget.swipe.indicatorBgOpacity.clamp(0.0, 1.0).toDouble(),
                  ),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: palette.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < pages.length; i++)
                      InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => _controller.animateToPage(
                          i,
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOutCubic,
                        ),
                        child: Padding(
                          padding: EdgeInsets.all(widget.swipe.indicatorGapDp),
                          child: Container(
                            width: widget.swipe.indicatorDotDp,
                            height: widget.swipe.indicatorDotDp,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: i == _index
                                  ? palette.primary
                                  : palette.border,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
