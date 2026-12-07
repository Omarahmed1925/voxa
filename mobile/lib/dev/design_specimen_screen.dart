import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_elevation.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/core/theme/app_radius.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/core/theme/status_colors.dart';
import 'package:voxa/widgets/app_button.dart';
import 'package:voxa/widgets/app_dialog.dart';
import 'package:voxa/widgets/app_list_row.dart';
import 'package:voxa/widgets/app_toast.dart';
import 'package:voxa/widgets/paginated_list_footer.dart';
import 'package:voxa/widgets/state_view.dart';

/// Development-only specimen of the design system (DESIGN_SYSTEM.md): type,
/// color, space, buttons, dialogs, feedback and states, one section per page.
/// Opened only from `lib/dev/main_specimen.dart`; never part of the app's
/// router, so it never ships in a release build of `lib/main.dart`.
class DesignSpecimenScreen extends StatefulWidget {
  const DesignSpecimenScreen({super.key, this.initialSection = 0});

  final int initialSection;

  static const List<String> sections = [
    'Type',
    'Color',
    'Space and motion',
    'Buttons',
    'Dialogs',
    'Feedback',
    'Lists and states',
  ];

  @override
  State<DesignSpecimenScreen> createState() => _DesignSpecimenScreenState();
}

class _DesignSpecimenScreenState extends State<DesignSpecimenScreen> {
  late final PageController _pages = PageController(
    initialPage: widget.initialSection,
  );
  late int _index = widget.initialSection;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int index) {
    final motion = AppMotion.of(context);
    final duration = AppMotion.resolve(context, motion.medium);
    if (duration == Duration.zero) {
      _pages.jumpToPage(index);
    } else {
      _pages.animateToPage(index, duration: duration, curve: motion.standard);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = DesignSpecimenScreen.sections.length;
    return Scaffold(
      appBar: AppBar(
        title: Text(DesignSpecimenScreen.sections[_index]),
        actions: [
          AppIconButton(
            icon: Icons.chevron_left,
            tooltip: 'Previous section',
            onPressed: _index == 0 ? null : () => _go(_index - 1),
          ),
          Text(
            '${_index + 1} of $count',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          AppIconButton(
            icon: Icons.chevron_right,
            tooltip: 'Next section',
            onPressed: _index == count - 1 ? null : () => _go(_index + 1),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: PageView(
        controller: _pages,
        onPageChanged: (i) => setState(() => _index = i),
        children: const [
          _TypePage(),
          _ColorPage(),
          _SpacePage(),
          _ButtonsPage(),
          _DialogsPage(),
          _FeedbackPage(),
          _StatesPage(),
        ],
      ),
    );
  }
}

/// One specimen page: a readable centered column that scrolls.
class _Page extends StatelessWidget {
  const _Page({required this.children, this.padded = true});

  final List<Widget> children;

  /// `false` for full-bleed rows that carry their own insets.
  final bool padded;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppSizes.contentMaxWidth),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              padded ? AppSpacing.lg : 0,
              AppSpacing.sm,
              padded ? AppSpacing.lg : 0,
              AppSpacing.xxxl,
            ),
            children: children,
          ),
        ),
      ),
    );
  }
}

/// A quiet label above each specimen group.
class _Label extends StatelessWidget {
  const _Label(this.text, {this.inset = false});

  final String text;

  /// Adds the page inset itself (on full-bleed pages).
  final bool inset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: inset ? AppSpacing.lg : 0,
        right: inset ? AppSpacing.lg : 0,
        top: AppSpacing.xl,
        bottom: AppSpacing.sm,
      ),
      child: Text(
        text,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

// --- Type -------------------------------------------------------------------

class _TypePage extends StatelessWidget {
  const _TypePage();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    Widget role(String name, TextStyle? style, String sample) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: t.labelMedium?.copyWith(color: muted)),
          Text(sample, style: style),
        ],
      ),
    );
    return _Page(
      children: [
        const _Label('Instrument Serif: the voice'),
        role('displayLarge 56', t.displayLarge, 'Voxa'),
        role('displaySmall 36', t.displaySmall, 'Say it once.'),
        role('headlineMedium 28', t.headlineMedium, 'Your conversations'),
        role('headlineSmall 24', t.headlineSmall, 'Delete conversation?'),
        const _Label('Instrument Sans: the work'),
        role('titleLarge 20', t.titleLarge, 'Weekly plan'),
        role('titleMedium 16', t.titleMedium, 'Trip to Lisbon in May'),
        role(
          'bodyLarge 16',
          t.bodyLarge,
          'Ask out loud, read it back later. Every conversation is kept '
              'here until you delete it.',
        ),
        role(
          'bodyMedium 14',
          t.bodyMedium,
          'This permanently deletes the conversation and its messages.',
        ),
        role('bodySmall 12', t.bodySmall, 'Updated 2 minutes ago'),
        role('labelLarge 14', t.labelLarge, 'New chat'),
        role('labelMedium 12', t.labelMedium, 'Yesterday'),
      ],
    );
  }
}

// --- Color ------------------------------------------------------------------

class _ColorPage extends StatelessWidget {
  const _ColorPage();

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final status = StatusColors.of(context);
    Widget tone(String name, StatusTone tone) => _Swatch(
      name: name,
      color: tone.container,
      on: tone.onContainer,
      accent: tone.color,
    );
    return _Page(
      children: [
        const _Label('Surfaces: paper, layered by tone'),
        _Swatch(name: 'surface', color: s.surface, on: s.onSurface),
        _Swatch(
          name: 'surfaceContainerLow',
          color: s.surfaceContainerLow,
          on: s.onSurface,
        ),
        _Swatch(
          name: 'surfaceContainer',
          color: s.surfaceContainer,
          on: s.onSurface,
        ),
        _Swatch(
          name: 'surfaceContainerHigh',
          color: s.surfaceContainerHigh,
          on: s.onSurface,
        ),
        _Swatch(
          name: 'surfaceContainerHighest',
          color: s.surfaceContainerHighest,
          on: s.onSurface,
        ),
        const _Label('Ink'),
        _Swatch(name: 'onSurface', color: s.onSurface, on: s.surface),
        _Swatch(
          name: 'onSurfaceVariant',
          color: s.onSurfaceVariant,
          on: s.surface,
        ),
        // Mid-grey reaches AA with neither black nor white text, so the
        // label sits on paper beside a chip of the color (specimen defect 6).
        _Swatch.chip(name: 'outline', color: s.outline),
        _Swatch(
          name: 'outlineVariant',
          color: s.outlineVariant,
          on: s.onSurface,
        ),
        const _Label('The one accent'),
        _Swatch(name: 'primary', color: s.primary, on: s.onPrimary),
        _Swatch(
          name: 'primaryContainer',
          color: s.primaryContainer,
          on: s.onPrimaryContainer,
        ),
        _Swatch(
          name: 'secondaryContainer (neutral)',
          color: s.secondaryContainer,
          on: s.onSecondaryContainer,
        ),
        const _Label('Status (StatusColors): container, text, icon'),
        tone('success', status.success),
        tone('info', status.info),
        tone('warning', status.warning),
        tone('danger (= error)', status.danger),
        _Swatch(name: 'error', color: s.error, on: s.onError),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.name,
    required this.color,
    required Color this.on,
    this.accent,
  }) : chip = false;

  /// The color as a chip on a paper swatch, with ink text.
  const _Swatch.chip({required this.name, required this.color})
    : on = null,
      accent = null,
      chip = true;

  final String name;
  final Color color;
  final Color? on;
  final Color? accent;
  final bool chip;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final fill = chip ? scheme.surfaceContainerLow : color;
    final on = this.on ?? scheme.onSurface;
    final hex = color
        .toARGB32()
        .toRadixString(16)
        .padLeft(8, '0')
        .substring(2)
        .toUpperCase();
    final accent = chip ? color : this.accent;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          borderRadius: const BorderRadius.all(Radius.circular(AppRadius.sm)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              if (accent != null) ...[
                Icon(Icons.circle, color: accent, size: AppSizes.iconSm),
                const SizedBox(width: AppSpacing.sm),
              ],
              // Name and hex share a line when they fit, else the hex wraps
              // under the name (large text) instead of breaking the name.
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.sm,
                  children: [
                    Text(name, style: t.bodyMedium?.copyWith(color: on)),
                    Text('#$hex', style: t.labelMedium?.copyWith(color: on)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// --- Space and motion ---------------------------------------------------------

class _SpacePage extends StatefulWidget {
  const _SpacePage();

  @override
  State<_SpacePage> createState() => _SpacePageState();
}

class _SpacePageState extends State<_SpacePage> {
  bool _moved = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final t = theme.textTheme;
    final motion = AppMotion.of(context);
    const spacing = {
      'xs 4': AppSpacing.xs,
      'sm 8': AppSpacing.sm,
      'md 12': AppSpacing.md,
      'lg 16': AppSpacing.lg,
      'xl 24': AppSpacing.xl,
      'xxl 32': AppSpacing.xxl,
      'xxxl 48': AppSpacing.xxxl,
    };
    const radii = {
      'sm 8': AppRadius.sm,
      'md 12': AppRadius.md,
      'lg 16': AppRadius.lg,
      'xl 28': AppRadius.xl,
    };
    const elevations = {
      'level0': AppElevation.level0,
      'level1': AppElevation.level1,
      'level2': AppElevation.level2,
      'level3': AppElevation.level3,
    };
    return _Page(
      children: [
        const _Label('Spacing (4dp grid)'),
        for (final entry in spacing.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: Row(
              children: [
                SizedBox(
                  width: AppSpacing.xxxl * 2,
                  child: Text(entry.key, style: t.labelMedium),
                ),
                SizedBox(
                  width: entry.value,
                  height: AppSpacing.md,
                  child: ColoredBox(color: s.primary),
                ),
              ],
            ),
          ),
        const _Label('Radius: buttons and fields md, dialogs lg'),
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.md,
          children: [
            for (final entry in radii.entries)
              _Tile(
                label: entry.key,
                radius: entry.value,
                color: s.surfaceContainerHighest,
              ),
          ],
        ),
        const _Label('Elevation: tone first, shadow only when floating'),
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.md,
          children: [
            // Tone first: each level also steps up the surface tone.
            for (final (i, entry) in elevations.entries.indexed)
              _Tile(
                label: entry.key,
                radius: AppRadius.md,
                color: [
                  s.surface,
                  s.surfaceContainerLow,
                  s.surfaceContainer,
                  s.surfaceContainerHigh,
                ][i],
                elevation: entry.value,
              ),
          ],
        ),
        _Label(
          'Motion: ${motion.short.inMilliseconds} / '
          '${motion.medium.inMilliseconds} / '
          '${motion.long.inMilliseconds} ms, M3 easing',
        ),
        Text(
          AppMotion.reduced(context)
              ? 'Reduced motion is on: changes are instant.'
              : 'Reduced motion is off.',
          style: t.bodyMedium?.copyWith(color: s.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacing.sm),
        AnimatedAlign(
          duration: AppMotion.resolve(context, motion.long),
          curve: motion.standard,
          alignment: _moved
              ? AlignmentDirectional.centerEnd
              : AlignmentDirectional.centerStart,
          child: SizedBox.square(
            dimension: AppSizes.minTouchTarget,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: s.primary,
                borderRadius: const BorderRadius.all(
                  Radius.circular(AppRadius.md),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppButton.secondary(
            label: 'Play',
            onPressed: () => setState(() => _moved = !_moved),
          ),
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.label,
    required this.radius,
    required this.color,
    this.elevation = AppElevation.level0,
  });

  final String label;
  final double radius;
  final Color color;
  final double elevation;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      elevation: elevation,
      borderRadius: BorderRadius.all(Radius.circular(radius)),
      child: SizedBox.square(
        dimension: AppSizes.minTouchTarget * 2,
        child: Center(
          child: Text(label, style: Theme.of(context).textTheme.labelMedium),
        ),
      ),
    );
  }
}

// --- Buttons ------------------------------------------------------------------

class _ButtonsPage extends StatelessWidget {
  const _ButtonsPage();

  @override
  Widget build(BuildContext context) {
    void noop() {}
    Widget row(List<Widget> children) => Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    );
    return _Page(
      children: [
        const _Label('Primary: the one main action'),
        row([
          AppButton.primary(
            label: 'New chat',
            icon: Icons.add,
            onPressed: noop,
          ),
          const AppButton.primary(label: 'Disabled', onPressed: null),
          AppButton.primary(label: 'Saving', loading: true, onPressed: noop),
        ]),
        const _Label('Secondary: tonal, neutral'),
        row([
          AppButton.secondary(
            label: 'Retry',
            icon: Icons.refresh_outlined,
            onPressed: noop,
          ),
          const AppButton.secondary(label: 'Disabled', onPressed: null),
          AppButton.secondary(label: 'Retry', loading: true, onPressed: noop),
        ]),
        const _Label('Tertiary: text'),
        row([
          AppButton.tertiary(label: 'Cancel', onPressed: noop),
          const AppButton.tertiary(label: 'Disabled', onPressed: null),
          AppButton.tertiary(label: 'Log out', loading: true, onPressed: noop),
        ]),
        const _Label('Destructive: names what it destroys'),
        row([
          AppButton.destructive(label: 'Delete', onPressed: noop),
          const AppButton.destructive(label: 'Disabled', onPressed: null),
          AppButton.destructive(
            label: 'Delete',
            loading: true,
            onPressed: noop,
          ),
        ]),
        const _Label('Icon: 48dp target, tooltip is the label'),
        row([
          AppIconButton(
            icon: Icons.more_vert_outlined,
            tooltip: 'More options',
            onPressed: noop,
          ),
          const AppIconButton(
            icon: Icons.more_vert_outlined,
            tooltip: 'More options',
            onPressed: null,
          ),
          AppIconButton(
            icon: Icons.more_vert_outlined,
            tooltip: 'More options',
            loading: true,
            onPressed: noop,
          ),
        ]),
        const _Label('Floating action: extended, shrinks on scroll'),
        row([
          FloatingActionButton.extended(
            heroTag: null,
            onPressed: noop,
            icon: const Icon(Icons.add),
            label: const Text('New chat'),
          ),
          FloatingActionButton(
            heroTag: null,
            tooltip: 'New chat',
            onPressed: noop,
            child: const Icon(Icons.add),
          ),
        ]),
      ],
    );
  }
}

// --- Dialogs ------------------------------------------------------------------

String? _validateTitle(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return "Title can't be empty";
  if (trimmed.runes.length > 100) return 'Up to 100 characters';
  return null;
}

class _DialogsPage extends StatelessWidget {
  const _DialogsPage();

  @override
  Widget build(BuildContext context) {
    void noop() {}
    return _Page(
      children: [
        const _Label('Destructive confirmation'),
        AppDialogFrame(
          title: 'Delete conversation?',
          message:
              'This permanently deletes the conversation and its messages.',
          confirmLabel: 'Delete',
          destructive: true,
          onCancel: noop,
          onConfirm: noop,
        ),
        const _Label('Input, inline validation: valid and error'),
        const InputDialog(
          title: 'Rename conversation',
          label: 'Title',
          confirmLabel: 'Rename',
          validator: _validateTitle,
          initialValue: 'Trip to Lisbon',
          autofocus: false,
        ),
        const InputDialog(
          title: 'Rename conversation',
          label: 'Title',
          confirmLabel: 'Rename',
          validator: _validateTitle,
          initialError: "Title can't be empty",
          autofocus: false,
        ),
        const _Label('Confirmation'),
        AppDialogFrame(
          title: 'Log out?',
          message: 'Your conversations stay saved to your account.',
          confirmLabel: 'Log out',
          onCancel: noop,
          onConfirm: noop,
        ),
        const _Label('Open as real dialogs'),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            AppButton.secondary(
              label: 'Open delete',
              onPressed: () => AppDialog.destructive(
                context,
                title: 'Delete conversation?',
                message:
                    'This permanently deletes the conversation and its '
                    'messages.',
                confirmLabel: 'Delete',
              ),
            ),
            AppButton.secondary(
              label: 'Open rename',
              onPressed: () => AppDialog.input(
                context,
                title: 'Rename conversation',
                label: 'Title',
                confirmLabel: 'Rename',
                initialValue: 'Trip to Lisbon',
                validator: _validateTitle,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// --- Feedback -----------------------------------------------------------------

class _FeedbackPage extends StatelessWidget {
  const _FeedbackPage();

  @override
  Widget build(BuildContext context) {
    void noop() {}
    const gap = SizedBox(height: AppSpacing.sm);
    return _Page(
      children: [
        const _Label('Toasts: one ink toast at a time, status by icon color'),
        const ToastCard(
          kind: ToastKind.success,
          message: 'Conversation renamed',
        ),
        gap,
        const ToastCard(kind: ToastKind.info, message: 'Conversation renamed'),
        gap,
        const ToastCard(
          kind: ToastKind.warning,
          message: 'You are offline. Showing saved conversations.',
        ),
        gap,
        ToastCard(
          kind: ToastKind.error,
          message: "Couldn't refresh conversations",
          action: ToastAction('Retry', noop),
          onAction: noop,
        ),
        const _Label('Show a real toast'),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            AppButton.secondary(
              label: 'Success',
              onPressed: () =>
                  AppToast.success(context, 'Conversation deleted'),
            ),
            AppButton.secondary(
              label: 'Error with Retry',
              onPressed: () => AppToast.error(
                context,
                "Couldn't delete the conversation",
                action: ToastAction('Retry', noop),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// --- Lists and states -----------------------------------------------------------

class _StatesPage extends StatelessWidget {
  const _StatesPage();

  static const String _longTitle =
      'Planning the spring trip to Lisbon and Porto with train times, '
      'museum hours, and a list of places';

  @override
  Widget build(BuildContext context) {
    void noop() {}
    final more = AppIconButton(
      icon: Icons.more_vert_outlined,
      tooltip: 'More options',
      onPressed: noop,
    );
    return _Page(
      padded: false,
      children: [
        const _Label('Rows: typography first, no cards', inset: true),
        const AppSectionHeader('Today'),
        AppListRow(
          title: 'Trip to Lisbon',
          meta: '10:42',
          trailing: more,
          onTap: noop,
        ),
        AppListRow(
          title: _longTitle,
          meta: '08:15',
          trailing: more,
          onTap: noop,
        ),
        const AppSectionHeader('Previous 7 days'),
        AppListRow(
          title: 'Weekly plan',
          meta: 'Mon',
          trailing: more,
          onTap: noop,
        ),
        const _Label(
          'Loading: skeleton rows with the same anatomy',
          inset: true,
        ),
        const AppListRowSkeleton(count: 3),
        const _Label('List footer: loading, error, end', inset: true),
        PaginatedListFooter(status: FooterStatus.loading, onRetry: noop),
        const SizedBox(height: AppSpacing.sm),
        PaginatedListFooter(status: FooterStatus.error, onRetry: noop),
        PaginatedListFooter(
          status: FooterStatus.end,
          onRetry: noop,
          endLabel: 'No more conversations',
        ),
        const _Label('Empty', inset: true),
        StateView.empty(
          icon: Icons.graphic_eq_outlined,
          title: 'Your conversations will appear here',
          actionLabel: 'New chat',
          actionIcon: Icons.add,
          onAction: noop,
          actionVariant: AppButtonVariant.primary,
        ),
        const _Label('Error', inset: true),
        StateView.error(
          title: 'Unable to load conversations',
          message: 'Check your connection and try again.',
          onAction: noop,
        ),
      ],
    );
  }
}
