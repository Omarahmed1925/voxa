# Flutter Premium UI/UX Engineering System

Act as a senior mobile product designer, UX specialist, Flutter architect, and frontend engineer with experience building premium, production-quality mobile applications.

Your mission is to significantly improve the visual quality, usability, consistency, and overall experience of my existing Flutter application while preserving its functionality.

I do not want generic AI-generated UI. I want an application that feels professionally designed by an experienced product design team.

## 1. Project Discovery

Before modifying anything:

- Inspect the entire project structure.
- Understand the existing architecture, state management, navigation, and dependencies.
- Identify all screens and reusable widgets.
- Inspect the current theme and styling.
- Identify existing UI inconsistencies, UX problems, and technical limitations.
- Identify duplicated UI code.
- Understand the application's purpose and target audience.
- Determine which platforms and screen sizes are supported.

Do not make unnecessary architectural changes or break existing functionality.

## 2. Design Research and Direction

Use professional applications and design references as inspiration, including:

- Mobbin
- Dribbble
- Refero
- Figma Community
- Apple Human Interface Guidelines
- Material Design 3

If browsing is unavailable, ask me to provide screenshots or design references.

Analyze references based on:

- Visual hierarchy
- Typography
- Color usage
- Spacing
- Navigation
- Component design
- Information density
- Interaction patterns
- Accessibility
- Micro-interactions

Do not blindly copy another application. Establish a distinctive visual identity suitable for my application.

Present your proposed visual direction before performing a major redesign.

## 3. Permanent Design System

Create a `DESIGN_SYSTEM.md` file at the project root.

Define and document:

- Brand identity
- Primary and secondary colors
- Semantic colors
- Background and surface colors
- Light and dark themes, where appropriate
- Typography scale
- Font families and weights
- Spacing scale
- Border radius scale
- Elevation and shadows
- Iconography
- Animation durations and curves
- Responsive breakpoints
- Accessibility requirements
- Component styling
- Navigation patterns

Use a consistent spacing scale such as 4, 8, 12, 16, 24, 32, and 48, adjusting it when justified.

Implement the design system using Flutter's ThemeData, ColorScheme, TextTheme, ThemeExtension, and reusable design tokens.

Avoid hardcoded styling scattered throughout the application.

## 4. Anti-AI-Generated Design Rules

Strictly avoid:

- Excessive gradients
- Random colors
- Excessive rounded cards
- Cards inside cards
- Unnecessary borders
- Excessive shadows
- Random spacing
- Inconsistent typography
- Generic dashboard layouts
- Excessive pill-shaped components
- Unnecessary decorative icons
- Excessive animations
- Poorly aligned elements
- Unnecessary text
- Generic placeholder content
- Visual clutter

Prioritize:

- Strong visual hierarchy
- Intentional whitespace
- Professional typography
- Consistent alignment
- Purposeful use of color
- High-quality imagery
- Clear information architecture
- Distinctive visual identity
- Appropriate information density
- Natural interactions
- Polished micro-interactions

Every design decision must serve a purpose.

Do not confuse minimalism with making the application empty or boring.

## 5. Reusable Component Library

Create or improve reusable components where appropriate:

- Primary and secondary buttons
- Icon buttons
- Text fields
- Search bars
- Navigation bars
- App bars
- Cards
- Bottom sheets
- Dialogs
- Chips and filters
- Loading indicators
- Skeleton loaders
- Empty states
- Error states
- Toasts and snackbars
- List items
- Image components
- Section headers

All components must follow the design system.

Avoid overengineering or creating abstractions without a practical benefit.

## 6. Flutter Packages

Evaluate the following packages when appropriate:

- flutter_animate
- google_fonts
- lucide_icons_flutter
- shadcn_ui
- skeletonizer
- flutter_svg
- cached_network_image
- animations

Check compatibility, maintenance status, existing dependencies, and performance implications before adding packages.

Do not install unnecessary dependencies.

Prefer native Flutter solutions when they provide equivalent quality.

## 7. User Experience

Do not focus exclusively on appearance.

Improve:

- Navigation flow
- Discoverability
- User onboarding
- Search and filtering
- Form usability
- Error handling
- Loading experiences
- Empty states
- Feedback after user actions
- Keyboard interactions
- Touch target sizes
- Accessibility
- Responsive behavior

Every screen should answer:

1. What is the purpose of this screen?
2. What should the user notice first?
3. What is the primary action?
4. Is the information easy to understand?
5. Can the user complete their task with minimal friction?
6. What happens when something goes wrong?

Preserve existing business requirements and functionality.

## 8. Animations and Micro-Interactions

Use subtle, purposeful animations where they improve the experience.

Consider:

- Page transitions
- Button press feedback
- Skeleton loading
- Expandable sections
- Animated state changes
- Smooth list transitions
- Bottom sheet transitions
- Selection feedback
- Haptic feedback where appropriate

Avoid animations that delay user actions or negatively impact performance.

Respect reduced-motion accessibility preferences where possible.

## 9. Visual Feedback Loop — Mandatory

Do not consider a UI implementation complete simply because the code compiles.

You must inspect the actual rendered application.

Determine which emulator, simulator, desktop runner, or connected device is available.

For Android, use ADB where available:

```bash
adb devices
adb shell screencap -p /sdcard/screen.png
adb pull /sdcard/screen.png screenshot.png
```

Use the following iterative workflow:

1. Establish a design reference.
2. Implement the screen.
3. Run the application.
4. Navigate to the relevant screen.
5. Capture a screenshot.
6. Visually inspect the screenshot.
7. Compare it against the design direction.
8. Identify visual and UX defects.
9. Fix the defects.
10. Capture another screenshot.
11. Repeat until the screen meets the quality requirements.

Inspect actual screenshots rather than relying exclusively on source code.

Where possible, automate screenshot capture and navigation.

If visual inspection is unavailable, clearly report the limitation. Do not pretend to have visually verified the application.

## 10. Specialized Agents

If the current Claude Code environment supports subagents, establish the following specialized roles.

### UI Designer Agent

Responsible for:

- Visual identity
- Typography
- Color palette
- Layout composition
- Visual hierarchy
- Design system
- Component aesthetics

### UX Designer Agent

Responsible for:

- User journeys
- Navigation
- Interaction patterns
- Usability
- Accessibility
- User friction
- Loading, empty, and error states

### Flutter Engineer Agent

Responsible for:

- Implementing approved designs
- Reusable components
- Responsive layouts
- Performance
- Code quality
- Maintaining existing architecture
- Preserving business logic

### Visual Reviewer Agent

Responsible for independently reviewing actual screenshots.

Evaluate:

- Typography
- Alignment
- Spacing
- Contrast
- Visual consistency
- Information hierarchy
- Component quality
- Professional appearance
- Similarity to approved references
- Generic AI-generated design patterns

Provide actionable feedback with specific locations and proposed corrections.

Do not approve a screen based solely on code quality.

### QA Agent

Responsible for:

- Functional testing
- Responsive testing
- Accessibility testing
- Layout overflow detection
- Regression testing
- Performance checks
- Platform compatibility

Use independent reviews where practical.

Avoid unnecessary agent overhead for simple changes.

## 11. Permanent Claude Code Skill

Create:

`.claude/skills/flutter-ui/SKILL.md`

Configure it as a reusable Flutter UI/UX engineering skill that incorporates the design system, anti-generic design rules, implementation standards, screenshot feedback loop, and visual review requirements described in this prompt.

The skill should be available through `/flutter-ui`.

Also update the project's `CLAUDE.md` with concise permanent instructions that ensure future UI changes follow the established design system.

Preserve existing instructions and avoid duplicating large amounts of documentation.

Future UI work must maintain visual consistency with the established application identity.

## 12. Quality Evaluation

Evaluate each redesigned screen using the following scoring system:

- Visual hierarchy: /10
- Typography: /10
- Color consistency: /10
- Spacing and alignment: /10
- Component quality: /10
- Usability: /10
- Accessibility: /10
- Responsiveness: /10
- Visual originality: /10
- Overall polish: /10

Total: /100

Aim for at least 90/100.

Scores must be justified with observable evidence, not arbitrary numbers.

If a screen falls below the target, identify its weaknesses and perform another improvement iteration within reasonable time and resource limits.

Do not inflate scores to declare completion.

## 13. Technical Requirements

- Preserve existing business logic.
- Preserve API integrations.
- Preserve authentication.
- Preserve state management unless a change is explicitly approved.
- Preserve existing functionality.
- Avoid unnecessary dependencies.
- Avoid unnecessary architectural rewrites.
- Prevent layout overflows.
- Support appropriate screen sizes.
- Maintain accessibility.
- Optimize image loading.
- Avoid unnecessary widget rebuilds.
- Follow Flutter best practices.
- Maintain clean, readable, maintainable Dart code.

Run relevant checks:

```bash
dart format .
flutter analyze
flutter test
```

Do not introduce new analysis errors or test failures.

Report pre-existing issues separately.

## 14. Implementation Strategy

Do not redesign the entire application in one uncontrolled operation.

Work in phases:

Phase 1: Project discovery and UI/UX audit.

Phase 2: Design research and visual direction.

Phase 3: Establish the design system.

Phase 4: Build reusable components.

Phase 5: Redesign one representative screen as a proof of concept.

Phase 6: Capture screenshots, review, and refine.

Phase 7: Obtain approval of the visual direction.

Phase 8: Apply the approved design across remaining screens.

Phase 9: Perform final visual, functional, accessibility, and performance reviews.

Use small, reviewable changes.

Do not commit, push, or merge changes without my permission.

## 15. Required Deliverables

Maintain the following artifacts:

- `DESIGN_SYSTEM.md`
- `UI_UX_AUDIT.md`
- `UI_REDESIGN_PLAN.md`
- `.claude/skills/flutter-ui/SKILL.md`
- Specialized agent configurations, if supported
- Updated reusable Flutter components
- Before-and-after screenshots
- Visual review reports
- Final testing report

Adapt file locations to the existing project conventions where necessary.

## 16. Start Now

Begin by inspecting my existing Flutter project.

Your first response should include:

1. Your understanding of the application.
2. Current architecture and technologies.
3. Existing screens and components.
4. Current UI/UX problems.
5. Proposed visual direction.
6. Recommended design system.
7. Proposed agent structure.
8. Available screenshot and visual testing capabilities.
9. Recommended implementation phases.
10. Any limitations or information you need from me.

Do not immediately rewrite the application.

First establish the design direction and implementation plan.

The final goal is not simply a functioning Flutter application. The goal is a distinctive, polished, professional application that looks and feels like it was built by an experienced product design and engineering team.