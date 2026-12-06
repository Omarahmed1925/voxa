# Design references: Voxa Home (conversations list)

Job 003-voxa-conversations, pre-build research. All sources accessed **2026-12-06**.
Rendering note: m3.material.io and m2.material.io pages are JS-rendered and returned **title only** to WebFetch. Material 3 claims marked **[M3-idx]** come from the search engine's index of the named m3.material.io page, not a rendered page body. Re-check them in a browser before quoting them as rules. Apple HIG was read through its JSON endpoint (`developer.apple.com/tutorials/data/design/human-interface-guidelines/<page>.json`).

## 1. Official guidance

**Lists**
- [M3-idx] Leading visuals sit at the leading edge. Trailing text is "for supplemental details, like a price, count, or date". "Don't vary the position of elements within a list." Supporting text is 1–3 lines and may truncate. https://m3.material.io/components/lists/guidelines
- [M3-idx] Swipe: the primary swipe action sits in the end slot and a full swipe triggers it. "Swipeable items should provide an alternative, such as a more icon." Mirror swipe direction in RTL. https://m3.material.io/foundations/interaction/gestures and /components/lists/guidelines
- HIG: "Keep item text succinct so row content is comfortable to read." "Provide appropriate feedback when people select a list item." The grouped style "uses headers, footers, and additional space to separate groups". The page has no swipe or Dynamic Type guidance. https://developer.apple.com/design/human-interface-guidelines/lists-and-tables

**Dialogs and destructive confirmation**
- [M3-idx] At most two actions: one confirms and one dismisses, with the confirming action at the trailing edge. The confirm label says what happens next; "Avoid using vague terms like Done, OK, or Close." Labels are 1–3 words in sentence case (buttons page). Field errors go inline, not in a dialog. https://m3.material.io/components/dialogs/guidelines, https://m3.material.io/components/buttons/guidelines
- MDC-Android Dialog doc: "Dialogs are purposefully interruptive, so they should be used sparingly." https://github.com/material-components/material-components-android/blob/master/docs/components/Dialog.md
- material-web dialog: use `type="alert"` for "action confirmation prompts". Its example pairs the headline "Confirm deletion" with "Cancel" and "Delete" buttons. Dialogs are labelled by their headline, focus is trapped, and autofocus goes to the intended child. https://github.com/material-components/material-web/blob/main/docs/components/dialog.md
- HIG Alerts: "Aim for a one- or two-word title that describes the result of selecting the button." Avoid OK except in informational alerts. "A specific button title like 'Erase,' … or 'Delete' helps people understand." "If there's a destructive action, include a Cancel button." "Always use the title 'Cancel'." Don't make Cancel the default. When an "uncommon destructive action … they can't undo", show an alert; skip the alert for "common, undoable actions". The destructive style is for actions "people didn't deliberately choose". Titles must not be just "Error". https://developer.apple.com/design/human-interface-guidelines/alerts

**Text fields (rename dialog)**
- [M3-idx] On validation failure, error text replaces supporting text in the same slot so the layout doesn't shift. With one possible error, the text says how to avoid it. An error icon is "strongly recommended" as a non-color cue. Use the error color roles. https://m3.material.io/components/text-fields/guidelines
- HIG Writing: "Show errors right next to the field, and instruct people how to enter the information correctly". Avoid "Invalid name." "Avoid using 'we'"; prefer "Unable to load content". Skip "oops!". https://developer.apple.com/design/human-interface-guidelines/writing

**FAB vs. top app bar**
- [M3-idx] A FAB is for the primary, positive action, not minor or destructive ones. Use one extended FAB per screen; it suits long scrolling views that need persistent access to an action, and it can shrink to a FAB on scroll. Don't place it in the upper half of a mobile screen or on cards. https://m3.material.io/components/extended-fab/guidelines, /floating-action-button/guidelines
- [M3-idx] The top app bar allows up to two trailing icon buttons, with the most-used nearest the leading edge. Avoid overflow menus there when possible. Use at most one filled or tonal icon button. https://m3.material.io/components/app-bars/guidelines

**Empty states**
- HIG Writing: "An empty screen can be daunting if it isn't obvious what to do next, so guide people on actions they can take, and give them a button or link". "Provide clear next steps on any blank screens." Empty states are temporary, so don't put crucial information there. https://developer.apple.com/design/human-interface-guidelines/writing
- Material (m2, via index; the page did not render): a neutral image plus a tagline that conveys the screen's purpose and doesn't read like a button. No exclamation marks. https://m2.material.io/design/communication/empty-states.html

**Loading and progress**
- [M3-idx] Under 200 ms: show no indicator. 200 ms–5 s: loading indicator. Over 5 s: progress indicator. When more items load into existing content, place the indicator "in the empty space where the new content will appear. Avoid overlapping existing content." https://m3.material.io/components/loading-indicator/guidelines, /progress-indicators/guidelines
- HIG Loading: "Show something as soon as possible … consider showing placeholder text, graphics, or animations". "The best content-loading experience finishes before people become aware of it." https://developer.apple.com/design/human-interface-guidelines/loading

**Adaptive layout and Dynamic Type**
- Width classes: compact <600dp, medium 600–840, expanded 840–1200, large 1200–1600, XL ≥1600. Base layout on the window, not the device ("not intended for isTablet-type logic"). https://developer.android.com/develop/ui/compose/layouts/adaptive/use-window-size-classes
- HIG Typography: "Keep text truncation to a minimum as font size increases." When inline items like "timestamps … crowd text", "consider using a stacked layout where text appears above secondary items." "Maintain a consistent information hierarchy regardless of the current font size." "Minimize the number of typefaces." "In general, avoid light font weights." https://developer.apple.com/design/human-interface-guidelines/typography

**WCAG 2.2**
- 3.3.1 (A): "the item that is in error is identified and the error is described to the user in text". Color may be used "in addition to" text. https://www.w3.org/WAI/WCAG22/Understanding/error-identification.html
- 4.1.3 (AA): status messages (the "success or results of an action", "waiting state", "existence of errors") must reach assistive technology "without receiving focus". Use role=status for results and role=alert for errors. https://www.w3.org/WAI/WCAG22/Understanding/status-messages.html

## 2. Conversation management in assistant and messaging apps (patterns only)
- **Claude (help center):** on web, the "⋮" menu on hover offers Rename and Delete. On iOS, touch and hold a conversation, then choose Rename or Delete. Delete asks for a second "Delete" tap. On Android, touch and hold enters multi-select for bulk delete. Deleted chats are removed from history immediately. https://support.claude.com/en/articles/8230524-delete-or-rename-a-conversation
- **ChatGPT (help center):** on mobile, press and hold the chat title, then Delete, then confirm. On web, the ••• menu leads to Delete and the confirm button reads "Delete chat", a specific verb plus object. "Deleting is permanent." Archive is the separate, reversible option. https://help.openai.com/en/articles/8809935-deleting-and-archiving-chats-in-chatgpt
- **Gemini (help, Android):** touch and hold a chat under "Recent" to reach Pin, Rename, or Delete. Pinned chats sit at the top of "Recent". A search box sits above the list. The page doesn't say whether delete asks for confirmation. https://support.google.com/gemini/answer/13666746?hl=en&co=GENIE.Platform%3DAndroid
- **Recency grouping (Today / Yesterday / Previous 7 days / Previous 30 days):** this is reported for ChatGPT only by community threads and a third-party blog. **No official source confirms it**, and users report it changing between surfaces. Treat it as a common pattern, not a documented one. https://community.openai.com/t/please-bring-back-the-chronological-sidebar-grouping/1280889
- **Apple Messages:** swiping left on a row reveals Hide Alerts and a trash icon (screenshot caption). Touch and hold pins a conversation, up to nine pins. https://support.apple.com/en-us/104982
- **Perplexity:** the official FAQ URL returned 404 and its mirror failed DNS, so this is unverified. A search snippet of the FAQ says deleted threads "cannot be retrieved" and that confirmation prompts were added "to prevent accidental deletions".
- **Linear (design write-up):** the redesign aimed to "reduce visual noise, maintain visual alignment", and increased hierarchy and density in navigation. Theme generation went from 98 variables to three (base, accent, contrast). Use of the blue accent was limited. Inter Display is used for headings and Inter for text. https://linear.app/now/how-we-redesigned-the-linear-ui
- **Things:** no primary source was fetched, so no claims are made.
- **Common pattern across these apps:** rows are title-first text with no per-row card. Rename and delete live behind touch-and-hold or an overflow menu, never as always-visible row buttons. Permanent delete uses a confirmation whose button repeats the verb. New chat is a single persistent primary action.

## 3. Pagination UX
- Android Paging (official): the append load state drives a list **footer**: a loading item while fetching, and an error item with a message and a "Retry" button on failure. `endOfPaginationReached` marks the end. Use a full-screen state only when the refresh fails **and** the list is empty. Don't cover existing items during a background refresh. https://developer.android.com/topic/libraries/architecture/paging/load-state
- NN/g: infinite scroll creates an "illusion of completeness" when there's no sign that more is loading. Preserve the scroll position on return. Screen-reader and keyboard users struggle with infinite feeds. https://www.nngroup.com/articles/infinite-scrolling-tips/
- [M3-idx] The load-more indicator goes in the space where the new rows will appear (see §1, Loading).
- Practitioner (non-authoritative) sources agree: show an explicit end-of-list state, and when a fetch fails, pause auto-loading until the user taps retry. https://smashingmagazine.com/2022/03/designing-better-infinite-scroll

## 4. Why screens look generic, and how premium products avoid it
- Anthropic frontend-design skill: "Typography carries the personality of the page." "Spend your boldness in one place." "Let one element be the memorable thing, keep everything around it quiet". It names as tells "content chopped into identical rounded cards", "fade-and-slide-up entrances", "a tracked-out ALL-CAPS eyebrow label above every heading" and "meta strings joined with middle dots". https://github.com/anthropics/skills/blob/main/skills/frontend-design/SKILL.md
- NN/g: "Every piece of content should have a purpose, including negative space." "communicate; don't decorate." Minimalist does not mean sparse: keep "all necessary elements". https://www.nngroup.com/articles/aesthetic-minimalist-design/
- HIG Color: "reserve it for elements that truly benefit from emphasis, such as status indicators or primary actions." "Use background color when you have something to communicate, rather than as a solely visual flourish." Don't rely on color alone. https://developer.apple.com/design/human-interface-guidelines/color
- Linear: one accent used sparingly, neutral palette, and alignment work that is "felt more than seen" (see §2).
- These match ui-system.md §1: no cards inside cards, no decorative icons, no pill excess, one accent with purpose.

## Recommended patterns for this Home screen
1. **Typography-led rows, not cards.** The title is one line in a strong title style with ellipsis. The trailing secondary text is the relative `updated_at` in a muted color role. No per-row icon or avatar, because the API has no per-row visual. Separate rows with spacing or surface tone, not borders. Basis: M3 trailing date, HIG succinct rows, NN/g signal-to-noise, ui-system §1.
2. **Sort by `updated_at` descending, with quiet recency headers** (Today, Yesterday, Previous 7 days, Older) set as small sentence-case type, not ALL-CAPS eyebrows. Basis: HIG grouped headers; widely seen in assistant apps, though not officially documented.
3. **One primary action: "New chat".** Use an extended FAB that shrinks to an icon FAB on scroll, keeping the persistent bottom-end position the spec requires. Don't add a second new-chat button in the app bar. Basis: M3 FAB/extended FAB, ui-system §1.3.
4. **Rename and delete through touch-and-hold, with a visible alternative.** Touch and hold opens a menu or sheet with Rename and Delete. Swipe-to-delete (spec) is a shortcut only; M3 requires a non-gesture route, so add a trailing more icon or the long-press menu, plus semantic custom actions for screen readers. Basis: M3 gestures; Claude, ChatGPT and Gemini mobile.
5. **Rename dialog:** prefilled and selected title, autofocus, confirm button "Rename" and dismiss button "Cancel". Validation errors (empty, too long) replace the supporting text in the same slot, with an error icon and text that says how to fix the problem. Keep the dialog open on server failure and show the message inline. Basis: M3 text fields, HIG Writing, WCAG 3.3.1.
6. **Delete confirmation:** the title names the action and object ("Delete conversation?"). The body states permanence ("This permanently deletes the conversation and its messages."). Buttons are "Cancel" and "Delete", with Delete in the error role and Cancel not the default. When the delete started from a swipe, the row returns if the user cancels. Basis: HIG Alerts; M3 dialogs; ChatGPT's "Delete chat" verb.
7. **Initial loading:** skeleton rows that match the real row anatomy. Show nothing for roughly the first 200 ms to avoid a flash, and never a page-level spinner. Basis: M3 loading thresholds, HIG Loading, ui-system §5.
8. **Incremental pagination:** prefetch near the end of the list. The footer row shows a small indicator in the space where new rows will appear. On failure, the footer becomes one line of human text plus a "Retry" button, and auto-loading pauses until retry. At the end, show no spinner and at most a quiet end marker. Keep the scroll position across navigation. Basis: Android Paging, M3 placement, NN/g.
9. **Empty state:** an icon or illustration in the app's identity, one line of purpose ("Your conversations will appear here"), and a single next step that points to the same "New chat" action, so the screen has one emphasized primary action. No exclamation marks. Basis: HIG Writing, Material empty states, ui-system §1.
10. **First-load error:** full-area state only when the list is empty, with copy like "Unable to load conversations" (no "we", no codes) and a Retry button. When rows are already loaded, a failed refresh shows an AppToast and keeps the rows. Basis: HIG Writing, Android Paging.
11. **Announce results** of create, rename, delete and load-more failure through a live region (polite for success, assertive for errors) without moving focus. Basis: WCAG 4.1.3.
12. **Adaptive and large text:** compact width gets a single list. At expanded width (≥840dp) and above, consider list-detail with Home as the list pane, and cap row width for readable line lengths. At large text sizes, stack the timestamp under the title instead of truncating. Basis: Android window size classes, HIG Typography.

## Avoid
- A rounded card per row, cards inside sections, or shadows and borders on every row (generic tell; ui-system §1).
- A leading chat-bubble icon or avatar repeated on every row, or decorative icons in headers.
- "Are you sure?" titles, "OK" or "Yes/No" buttons, and a red destructive style on Cancel.
- Page-level spinners, a footer spinner that overlaps rows, and silent load-more failures that look like the end of the list.
- Color-only errors, or error text stacked under supporting text so the layout jumps.
- Staggered fade-and-slide-up entrances on every row, ALL-CAPS section eyebrows, and middle-dot meta strings ("Today · 12 msgs").
- More than one accent color, or gradients. The accent is reserved for the primary action and selection.
- Copying any assistant app's look, name, colors, or assets. Borrow interaction patterns only.

Spec note: docs/voxa-spec.md §Mobile screens item 3 asks for "pull to refresh, swipe to delete, new chat FAB". This job also requires permanent delete with a confirmation dialog, so swipe must open the confirmation rather than delete outright (HIG: confirm uncommon, non-undoable deletes).
