---
id: TASK-FE-003.01
plan: PLAN-FE-003
title: "Аудит проекта и материалов"
status: review
owner: /root
depends_on: []
scope: &audit [../redesign/documentation/IMPLEMENTATION_PLAN.md, ../redesign/documentation/BACKEND_CHANGES.md, ../redesign/documentation/DATABASE_MIGRATIONS.md, ../redesign/documentation/APPLE_SIGN_IN_SETUP.md, ../redesign/documentation/REFERENCE_ANALYSIS.md]
planned_paths: *audit
---

## Goal
План внедрения с подтверждёнными исходными границами и рисками.
## Context
Этап 0 выбран пользователем. Базы и владелец указаны в active-plan. Без изменения приложения.
## Acceptance criteria
- [x] Сопоставлены экраны, сервисы, миграции, риски, зависимости и 18 материалов.
- [x] Независимый review.
## Implementation notes
Пути вне Git заданы в MASTER_BRIEF. Планы изменений отделены от существующих функций.
## Verification
Из корня sobrano, macOS. PASS — file, сверка исходников через rg, ImageIO и FFmpeg,
20 кадров на каждый движущийся материал. REFERENCES.md пуст. NOT RUN — сборка для
документации неприменима. Baseline simctl list devices available FAIL (CoreSimulator connection invalid).
Базовый flutter test --no-pub test/features/auth/ios_login_layout_test.dart из frontend
не стартовал из-за запрета bind 127.0.0.1. Прямой запуск того же файла через frontend_server и flutter_tester --disable-vm-service PASS 15/15.
## Result
Пять файлов scope, без правок backend. Приёмки нет.
