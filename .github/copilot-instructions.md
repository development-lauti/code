# Copilot Instructions for the Lauti Project

Welcome to the Lauti codebase! This document provides essential guidelines for AI coding agents to be productive in this project. It highlights the architecture, workflows, and conventions specific to this Flutter application.

## Project Overview
- **Purpose**: Lauti is a Flutter-based application designed for managing and interacting with media sets.
- **Key Components**:
  - `lib/`: Contains the main application logic, including widgets, data models, and utility functions.
  - `android/`, `ios/`, `linux/`, `macos/`, `windows/`, `web/`: Platform-specific configurations and code.
  - `test/`: Unit and widget tests for the application.

## Architecture
- **Data Models**: Found in `lib/datamodel/`, these define the core data structures like `LautiSet` and `LautiCard`.
- **Widgets**: The UI components are primarily in `lib/`, with files like `lauti_tile.dart` and `card_list_view.dart`.
- **Localization**: Managed via `l10n.yaml` and `lib/l10n/`.
- **Audio and Media**: Handled in files like `audio_player.dart` and `media_selection.dart`.

## Developer Workflows
- **Building and Running**:
  - Use `flutter run` to start the application.
  - Platform-specific builds can be managed via the `android/` and `ios/` directories.
- **Testing**:
  - Tests are located in `test/`.
  - Run tests with `flutter test`.
- **Debugging**:
  - Use `flutter run --debug` for debugging.
  - Logs and errors can be inspected in the terminal.

## Conventions and Patterns
- **State Management**: Widgets like `LautiSetWidget` and `LautiSetHeaderWidget` use `StatefulWidget` for managing state.
- **Callbacks**: The `onModified` pattern is used for notifying changes in `LautiSet`.
- **Dismissible Widgets**: Used for swipe-to-delete functionality, as seen in `LautiSetWidget`.
- **Localization**: Strings are fetched using `AppLocalizations.of(context)`.

## Integration Points
- **Audio Playback**: Interacts with the `lauti.audio` service.
- **Localization**: Relies on Flutter's localization framework.
- **Platform-Specific Code**: Android and iOS configurations are in their respective directories.

## Key Files
- `lib/main.dart`: Entry point of the application.
- `lib/datamodel/lauti_set.dart`: Core data model and widget for media sets.
- `lib/audio_player.dart`: Handles audio playback.
- `test/`: Contains test cases for the application.

## Notes for AI Agents
- Follow the existing patterns for state management and callbacks.
- Ensure new widgets are consistent with the design patterns in `lib/`.
- When adding new features, consider their impact on all supported platforms (Android, iOS, web, etc.).
- Maintain test coverage for new code.

For further details, explore the codebase and refer to the Flutter documentation linked in the [README.md](../README.md).