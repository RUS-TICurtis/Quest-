---
trigger: always_on
---
# Enforce Modularization & Reusable Component Extraction

**CRITICAL INSTRUCTION FOR ALL AGENTS:**
Whenever implementing features, UI views, business logic, or refactoring existing code in this repository, you **MUST prioritize modularity and component separation**. Do not write monolithic files. If any UI element, dialog, card, bottom sheet, utility, formatter, or logic implementation can be reused or represents a self-contained component, create a dedicated file for it and import it.

## Core Rules:
1. **Single Responsibility & Dedicated Files**:
   - Never embed complex private widgets (e.g., `_buildHeader()`, `class _CustomCard extends StatelessWidget`) inside a screen or view file if they can stand alone.
   - Extract them into dedicated files under `presentation/widgets/` (for feature-scoped widgets) or `lib/core/widgets/` (for globally shared components).
2. **Screen File Slimming (Target < 250–300 Lines)**:
   - Screen files must serve primarily as coordinators/orchestrators.
   - Offload modal sheets, dialogs, item cards, complex form fields, and floating actions into their own files.
3. **Reusable Logic, Formatters & Utilities**:
   - Extract formatting, date parsing, input validation, conversion math, and data mappers into standalone utility or service files (e.g. `lib/core/utils/` or `<feature>/domain/`).
   - Never duplicate helper functions or inline raw calculations across multiple screen widgets.
4. **Modals, Dialogs & Sheets**:
   - Never write multi-line inline layouts inside `showModalBottomSheet` or `showDialog`.
   - Implement them as standalone widgets in `presentation/widgets/<sheet_name>.dart` or `presentation/dialogs/<dialog_name>.dart` and import them.
5. **Clean Imports**:
   - Always import newly created components using clean package imports and ensure zero unused imports.
6. **Proactive Refactoring**:
   - When updating an existing file that is bloated or contains inline components needed elsewhere, extract them into separate files before completing your task.
