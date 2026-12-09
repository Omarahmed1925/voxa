/// Component tokens and breakpoints (DESIGN_SYSTEM.md, Components and Layout).
abstract final class AppSizes {
  /// Minimum touch target (M3 48dp; also covers the iOS 44pt minimum).
  static const double minTouchTarget = 48;

  /// Height of text buttons, filled buttons and the FAB.
  static const double buttonHeight = 48;

  static const double iconSm = 20;
  static const double iconMd = 24;

  /// Largest size an icon grows to when it follows the text scale.
  static const double iconMaxScaled = 32;

  /// The icon of an empty or error state.
  static const double stateIcon = 40;

  /// Spinner inside a button or an inline action.
  static const double spinner = 20;
  static const double spinnerStroke = 2.5;

  /// The spinner's full track ring, as a fraction of its color's opacity, so
  /// a loading button always shows a whole circle, not just a short arc.
  static const double spinnerTrackOpacity = 0.3;

  /// Minimum height of a one-line list row; rows grow with large text.
  static const double rowMinHeight = 56;

  /// Readable width of lists and text on medium and expanded windows.
  static const double contentMaxWidth = 680;

  /// Readable width of forms.
  static const double formMaxWidth = 480;

  /// Chat column on wide screens (Assistant), centered.
  static const double chatMaxWidth = 720;

  /// A bubble takes at most this share of the chat column's width.
  static const double bubbleMaxWidthFactor = 0.8;

  /// A generated image in the chat is at most this wide (it is square), so
  /// it stays a picture in a bubble on tablets. Proposed for DESIGN_SYSTEM.md.
  static const double imageBubbleMaxWidth = 360;

  /// Gallery tiles are at most this wide: 2 columns on phones, 3 or more on
  /// wider windows. Proposed for DESIGN_SYSTEM.md.
  static const double galleryTileMaxExtent = 200;

  /// Gallery skeleton tiles while the first page loads.
  static const int gallerySkeletonTiles = 6;

  /// The full-screen viewer zooms up to this factor.
  static const double viewerMaxScale = 4;

  /// The viewer's prompt strip takes at most this share of the height and
  /// scrolls inside (large text).
  static const double viewerCaptionMaxHeightFactor = 0.25;

  /// Thinking indicator dot.
  static const double thinkingDot = 8;

  /// The caret after a reply that is still arriving (motion on only).
  static const double streamCaretWidth = 2;

  /// The composer's action slot (Send or the mic): as tall as the text
  /// field, so the mic is the screen's big voice affordance.
  static const double composerAction = 56;

  /// The listening ring around the mic at its widest (outer diameter).
  static const double micRing = 68;

  /// The live transcript shows this many lines, then scrolls.
  static const int transcriptMaxLines = 4;

  /// The voice panel above the composer never takes more than this share
  /// of the chat's height (large text, keyboard open); it scrolls inside.
  static const double voicePanelMaxHeightFactor = 0.3;

  /// Scroll distance from the newest message before "Jump to latest" shows.
  static const double jumpToLatestThreshold = 400;

  static const double dialogMinWidth = 280;
  static const double dialogMaxWidth = 420;

  static const double toastMaxWidth = 480;

  /// Every toast is at least this tall, so it keeps one height with or
  /// without an action button (the action is a 48dp target inside it).
  static const double toastMinHeight = 56;

  /// One toast at a time: a new one replaces the current one (owner's
  /// decision, 2026-12-06).
  static const int maxVisibleToasts = 1;

  /// Space under the last row so the FAB (56 + 16 margin) never covers it.
  static const double fabClearance = 88;

  /// Upward scroll needed before a shrunk FAB shows its label again, so the
  /// small jitter at the end of a fling does not bring it back.
  static const double fabRevealScroll = 32;

  /// Skeleton rows shown while a list's first page loads.
  static const int listSkeletonRows = 8;

  /// Skeleton rows shown in a list footer while the next page loads.
  static const int footerSkeletonRows = 2;

  static const double hairline = 1;

  /// Window width classes (Android window size classes).
  static const double compactMaxWidth = 600;
  static const double expandedMinWidth = 840;
}

/// The width class of the available space; layouts adapt with `LayoutBuilder`,
/// never by device type.
enum WidthClass {
  compact,
  medium,
  expanded;

  static WidthClass of(double width) {
    if (width < AppSizes.compactMaxWidth) return WidthClass.compact;
    if (width < AppSizes.expandedMinWidth) return WidthClass.medium;
    return WidthClass.expanded;
  }
}
