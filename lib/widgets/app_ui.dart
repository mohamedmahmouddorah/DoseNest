import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../api/api_config.dart';
import '../api/api_exception.dart';
import '../localization/app_strings.dart';
import '../theme/app_colors.dart';
import '../utils/app_tap_guard.dart';

/// User-facing message for an API failure.
///
/// On Flutter web a connection failure against the local development proxy
/// gets an actionable, localized hint so the user knows how to start it.
String apiErrorMessage(Object error, AppStrings strings) {
  if (error is ApiException) {
    if (error.statusCode == 503 && kIsWeb && ApiConfig.usesLocalProxy) {
      return strings.text('proxyNotRunning');
    }
    return error.firstFieldError ?? error.message;
  }
  return strings.text('loadError');
}

void showApiError(BuildContext context, Object error) {
  final strings = AppStrings.of(context);
  final message = apiErrorMessage(error, strings);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

/// Consistent surface container using the shared palette.
class AppCard extends StatelessWidget {
  const AppCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 20,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: child,
    );
  }
}

/// Single loading / error / empty renderer for API-backed views.
class AppStateView extends StatelessWidget {
  const AppStateView({
    required this.isLoading,
    required this.error,
    required this.isEmpty,
    required this.onRetry,
    required this.child,
    this.emptyText,
    super.key,
  });

  final bool isLoading;
  final Object? error;
  final bool isEmpty;
  final VoidCallback onRetry;
  final Widget child;
  final String? emptyText;

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
      );
    }
    final Object? failure = error;
    if (failure != null) {
      final strings = AppStrings.of(context);
      final message = apiErrorMessage(failure, strings);
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off_rounded, size: 46, color: AppColors.error),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: AppTapGuard.protect(onRetry),
                icon: const Icon(Icons.refresh_rounded),
                label: Text(strings.text('retry')),
              ),
            ],
          ),
        ),
      );
    }
    if (isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            emptyText ?? '',
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.muted(context)),
          ),
        ),
      );
    }
    return child;
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill({required this.label, required this.color, super.key});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .13),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Responsive card grid: one column on phones, flowing columns on tablets.
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({
    required this.children,
    this.minWidth = 320,
    this.spacing = 12,
    super.key,
  });

  final List<Widget> children;
  final double minWidth;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth;
        final columns = availableWidth < minWidth + spacing
            ? 1
            : (availableWidth / (minWidth + spacing))
                  .floor()
                  .clamp(1, 4)
                  .toInt();
        final itemWidth = (availableWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final child in children)
              SizedBox(
                width: itemWidth.clamp(0, availableWidth).toDouble(),
                child: child,
              ),
          ],
        );
      },
    );
  }
}

/// Responsive grid backed by a lazy list so off-screen cards are not built.
class ResponsiveGridList extends StatelessWidget {
  const ResponsiveGridList({
    required this.itemCount,
    required this.itemBuilder,
    this.header,
    this.minWidth = 320,
    this.spacing = 12,
    this.padding = EdgeInsets.zero,
    this.physics,
    super.key,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final Widget? header;
  final double minWidth;
  final double spacing;
  final EdgeInsetsGeometry padding;
  final ScrollPhysics? physics;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final resolvedPadding = padding.resolve(Directionality.of(context));
        final availableWidth = (constraints.maxWidth -
                resolvedPadding.horizontal)
            .clamp(0.0, constraints.maxWidth);
        final columns = availableWidth < minWidth + spacing
            ? 1
            : (availableWidth / (minWidth + spacing))
                  .floor()
                  .clamp(1, 4)
                  .toInt();
        final rowCount = (itemCount + columns - 1) ~/ columns;
        final headerCount = header == null ? 0 : 1;

        return ListView.builder(
          physics: physics,
          padding: padding,
          itemCount: headerCount + rowCount,
          itemBuilder: (context, listIndex) {
            if (headerCount == 1 && listIndex == 0) {
              return Padding(
                padding: EdgeInsets.only(bottom: spacing),
                child: header,
              );
            }

            final rowIndex = listIndex - headerCount;
            return Padding(
              padding: EdgeInsets.only(bottom: spacing),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var column = 0; column < columns; column++) ...[
                    if (column > 0) SizedBox(width: spacing),
                    Expanded(
                      child: rowIndex * columns + column < itemCount
                          ? itemBuilder(context, rowIndex * columns + column)
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}
