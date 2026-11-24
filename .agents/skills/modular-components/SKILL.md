---
name: modular-components
description: "Guidelines and conventions for extracting reusable components, widgets, dialogs, formatters, and utilities into dedicated files to ensure clean modular architecture and compact file sizes."
---

# Modular Components & File Separation

## Overview
This skill guides agents and contributors in structuring code with maximum modularity. It prevents monolithic files and promotes high reusability across the Quest codebase by establishing strict conventions for component extraction, directory placement, and code organization.

## Core Principle
**"If a feature or implementation can be reused anywhere in the future, or represents a self-contained component, create a dedicated file for it and import it."**

Avoid bloated screens and files containing multiple helper widgets or inlined logic. Keep files small, readable, focused on a single responsibility, and imported cleanly.

## When to Use
- Whenever creating or editing any screen, widget, dialog, bottom sheet, or view.
- When adding utility functions, formatters, parsers, validators, or calculation logic.
- When an existing file exceeds ~250–300 lines or contains multiple widget class definitions.
- When modifying an implementation where a component could be reused by another feature now or in the future.

## Component Directory Standards

### 1. Feature-Scoped Reusable Components
If a component belongs to a specific platform domain or feature (e.g., Messaging, Profile, Stage, Communities):
- **Path**: `lib/features/<domain>/<feature>/presentation/widgets/<component_name>.dart`
- **Examples**:
  - `lib/features/interaction/messaging/presentation/widgets/chat_bubble.dart`
  - `lib/features/interaction/messaging/presentation/widgets/attachment_sheet.dart`
  - `lib/features/identity/profile/presentation/widgets/profile_stat_pill.dart`

### 2. Global / Cross-Feature Components
If a component, card, control, or pattern is generic or shared across multiple platform domains:
- **Path**: `lib/core/widgets/<component_name>.dart` or `lib/core/components/<component_name>.dart`
- **Examples**:
  - `lib/core/widgets/quest_avatar.dart`
  - `lib/core/widgets/quest_search_bar.dart`
  - `lib/core/widgets/quest_action_card.dart`
  - `lib/core/widgets/haptic_button.dart`

### 3. Modals, Sheets & Dialogs
- Never define complex bottom sheets or dialogs inline within `showModalBottomSheet(builder: (context) => ...)`.
- Create a dedicated widget file:
  - e.g., `lib/features/<domain>/<feature>/presentation/widgets/<action>_bottom_sheet.dart` or `presentation/dialogs/<action>_dialog.dart`.
  - Expose a static helper or standalone widget class (e.g., `MyActionSheet.show(BuildContext context)` or instantiate the class directly).

### 4. Utilities, Formatters & Calculations
- Pure logic (e.g., timestamp formatting, XP leveling formula, phone number masking, string sanitization) MUST NOT reside inside widget files.
- Place in `lib/core/utils/` or the feature's `domain/` or `utils/` folder:
  - e.g., `lib/core/utils/time_formatter.dart`, `lib/core/utils/phone_validator.dart`.

## Extraction Rules & Anti-Patterns

### Anti-Pattern 1: The Monolithic Screen
❌ **Bad**: A 600-line screen with `Widget _buildHeader()`, `Widget _buildFeedList()`, `Widget _buildFilterRow()`, `Widget _buildBottomCard()`.
✅ **Good**: The screen is an 80-line scaffold orchestrating:
- `FeedHeader` (imported from `widgets/feed_header.dart`)
- `FeedFilterBar` (imported from `widgets/feed_filter_bar.dart`)
- `FeedListView` (imported from `widgets/feed_list_view.dart`)

### Anti-Pattern 2: Private Class Inlining
❌ **Bad**: Defining `class _CommentCard extends StatelessWidget` at the bottom of `comments_screen.dart`.
✅ **Good**: Create `widgets/comment_card.dart` and export `class CommentCard extends StatelessWidget`.

### Anti-Pattern 3: Inlined Modal Sheets
❌ **Bad**: 150 lines of layout nested directly inside `showModalBottomSheet(builder: (context) => Column(...))`.
✅ **Good**: Dedicated `widgets/comment_options_sheet.dart` imported and instantiated cleanly.

## Checklist Before Finishing Any Code Turn
1. [ ] Is any screen file over 250–300 lines? If so, decompose its widget tree into standalone widget files.
2. [ ] Are there reusable cards, list items, headers, or buttons that another view might use?
3. [ ] Are modals, sheets, and dialogs housed in their own dedicated files?
4. [ ] Are all new component files cleanly imported?
5. [ ] Did you document all newly created modular files in `docs/architecture/` and `docs/AGENT_CHANGES.md`?
