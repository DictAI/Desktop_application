---
id: TASK-FE-004.01
title: "Focus на рабочих экранах, запись, выбор языка и пространства, профиль"
status: in_progress
owner: /root
plan: PLAN-FE-004
depends_on: []
planned_paths: []
scope:
  - lib/features/auth/data/dto/account_profile.dart
  - lib/features/auth/data/auth_api.dart
  - lib/features/auth/presentation/profile_notifier.dart
  - lib/features/workspace/presentation/workspace_notifier.dart
  - test/features/record/ios_record_flow_test.dart
  - lib/core/theme/app_colors.dart
  - lib/core/theme/app_theme.dart
  - lib/core/theme/glass_widgets.dart
  - lib/core/theme/sobrano.dart
  - lib/core/theme/sobrano_controls.dart
  - lib/core/shell/main_shell.dart
  - lib/features/record/presentation/record_button.dart
  - lib/features/record/presentation/record_screen.dart
  - lib/features/record/presentation/speech_controls.dart
  - lib/features/record/presentation/record_notifier.dart
  - lib/features/auth/presentation/login_screen.dart
  - lib/features/auth/presentation/profile_screen.dart
  - lib/features/results/presentation/audio_player.dart
  - lib/features/results/presentation/result_detail_screen.dart
  - lib/features/results/presentation/results_screen.dart
  - lib/features/results/presentation/transcript_view.dart
  - lib/features/workspace/data/dto/workspace_dto.dart
  - lib/features/workspace/presentation/workspaces_screen.dart
  - lib/features/workspace/presentation/workspace_detail_screen.dart
  - lib/features/auth/presentation/email_activation_screen.dart
  - test/design/components_test.dart
  - test/design/preview.dart
---
## Goal
Focus на рабочих экранах, запись, выбор языка и пространства, профиль
## Context
MASTER_BRIEF, утверждено направление Focus. Без выкладки и коммитов.
## Acceptance criteria
- [ ] Сохранены права владельца, старые клиенты и базовые сценарии.
- [ ] Проверено тестами и независимым ревью.
## Tasks
TASK-FE-004.01
## Verification
Проверка diff и целевых тестов.
## Result
В работе.
