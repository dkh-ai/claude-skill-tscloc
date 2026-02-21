# claude-skill-tscloc — Технический контекст

## Обзор

Claude Code скилл для локальной транскрипции аудио/видео файлов через mlx-whisper (Apple Silicon) с опциональным разделением по спикерам через pyannote.audio. Создаёт структурированную папку с метаданными, форматированным транскриптом, сырым JSON и опциональным AI-анализом.

Это **не приложение**, а скилл для Claude Code — набор инструкций в формате SKILL.md, которые Claude выполняет при вызове `/tscloc`.

## Стек технологий

**Тип:** Claude Code Skill (markdown-инструкции + python-скрипт)

**Внешние зависимости:**

| Инструмент | Назначение | Критичность |
|------------|-----------|-------------|
| python3 | Среда для mlx-whisper и pyannote | обязателен |
| ffmpeg/ffprobe | Конвертация аудио, извлечение метаданных | обязателен |
| mlx-whisper | Speech-to-text на Apple Silicon (MLX) | обязателен |
| pyannote.audio | Разделение по спикерам | для диаризации |
| HuggingFace token | Доступ к моделям pyannote | для диаризации |

**Модели Whisper (локальные, в `~/models/`):**

| Модель | Путь | Назначение |
|--------|------|------------|
| whisper-large-v3-turbo-mlx | `~/models/whisper-large-v3-turbo-mlx` | Мультиязычная (по умолчанию) |
| distil-whisper-large-v3-mlx | `~/models/distil-whisper-large-v3-mlx` | Только EN (быстрее) |

**Установщик:** `setup.sh` — bash-скрипт, ~400 строк

## Архитектура

**Тип проекта:** «skill-as-a-package» — репозиторий поставляет SKILL.md + скрипт + setup.sh.

```
claude-skill-tscloc/
├── skills/tscloc/
│   └── SKILL.md              # Инструкции для Claude (единственный функциональный файл)
├── scripts/
│   └── transcribe.py         # Python-скрипт (mlx-whisper + pyannote)
├── setup.sh                  # Установщик зависимостей + symlinks
├── CLAUDE.md                 # Этот файл — техническая документация
├── README.md                 # English документация
├── LICENSE                   # MIT
└── .gitignore
```

**Механизм работы:**
1. `setup.sh` создаёт symlink: `~/.claude/skills/tscloc` → `<repo>/skills/tscloc`
2. `setup.sh` создаёт symlink: `~/models/transcribe.py` → `<repo>/scripts/transcribe.py`
3. Claude Code обнаруживает скилл по YAML frontmatter в SKILL.md
4. При вызове `/tscloc` Claude читает SKILL.md и выполняет инструкции
5. Claude запускает `transcribe.py` через Bash tool для тяжёлых вычислений
6. Результаты сохраняются в `~/tscloc/YYYYMMDD-filename/`

## Ключевые компоненты

### SKILL.md (`skills/tscloc/SKILL.md`)

Основной файл скилла. Содержит:

- **YAML frontmatter** — имя и описание для автообнаружения Claude Code
- **Graphviz диаграмму** — визуальный flow выполнения
- **4 фазы** — SETUP → TRANSCRIBE+DIARIZE → SAVE → ANALYZE
- **Таблицу обработки ошибок** — 10 сценариев с действиями
- **Шаблоны файлов** — about.md, transcript_source.md, transcript_output.md

Фазы выполнения:
1. **SETUP** — валидация файла, метаданные через ffprobe, выбор опций, создание папки
2. **TRANSCRIBE+DIARIZE** — запуск transcribe.py (mlx-whisper + pyannote)
3. **SAVE** — генерация about.md и transcript_source.md из JSON
4. **ANALYZE** (опционально) — AI-анализ через Task subagent

### transcribe.py (`scripts/transcribe.py`)

Python-скрипт для транскрипции. ~210 строк. Ключевые функции:

- `transcribe_with_speakers()` — mlx-whisper + pyannote диаризация (строки 62-131)
- `transcribe_only()` — mlx-whisper без диаризации, `--no-diarize` (строки 38-59)
- `convert_to_wav()` — ffmpeg конвертация в 16kHz mono WAV (строки 28-35)
- `save_transcript()` — JSON-вывод с автосозданием parent dirs (строки 154-161)
- `format_time()` / `print_transcript()` — форматирование вывода (строки 134-151)

CLI-флаги:
```
--model, -m       Путь к модели (default: ~/models/whisper-large-v3-turbo-mlx)
--language, -l    Язык (ru, en, или опустить для auto)
--num-speakers, -n  Ожидаемое число спикеров
--output, -o      Путь к JSON-файлу
--no-diarize      Пропустить pyannote, все сегменты → SPEAKER_00
```

Особенности:
- Ленивый import pyannote (только при диаризации) — ускоряет запуск без диаризации
- Валидация существования модели перед началом
- Автосоздание parent dirs для `--output`

### setup.sh

Интерактивный установщик. ~400 строк. Ключевые функции:

- `detect_os()` — определение macOS/Linux + проверка Apple Silicon
- `install_brew/python/ffmpeg/mlx_whisper/pyannote()` — установка зависимостей
- `check_hf_token()` — проверка HuggingFace токена (файл + env vars)
- `check_models()` — проверка директорий с моделями whisper
- `setup_skill_symlink()` — создание/обновление symlink в `~/.claude/skills/`
- `setup_script_symlink()` — создание/обновление symlink в `~/models/`
- `print_summary()` — итоговый отчёт с верификацией всех компонентов

Особенности:
- Проверяет Apple Silicon (arm64) — предупреждает если Intel
- Поддерживает apt, dnf, pacman на Linux
- Не устанавливает без подтверждения пользователя
- Корректно обрабатывает существующие symlink/файлы (backup + replace)
- HF token: проверяет `~/.cache/huggingface/token` и env vars

## Выходные файлы скилла

При выполнении `/tscloc` создаётся:

```
~/tscloc/YYYYMMDD-filename/
├── about.md               # Метаданные (таблица: source, duration, format, codec, etc.)
├── transcript_source.md   # Форматированный транскрипт с метками спикеров
├── transcript.json        # Сырой JSON (от transcribe.py)
└── transcript_output.md   # AI-анализ: TLDR, темы, решения, action items (опционально)
```

Формат имени папки: `YYYYMMDD-sanitized-filename` (max 50 символов в имени).

## Конфигурация

Скилл не имеет конфигурационных файлов. Все параметры зашиты в SKILL.md:

| Параметр | Значение | Где задано |
|----------|----------|------------|
| Выходная директория | `~/tscloc/` | SKILL.md, Phase 1 |
| Модель по умолчанию | whisper-large-v3-turbo-mlx | SKILL.md, Phase 2 |
| EN-only модель | distil-whisper-large-v3-mlx | SKILL.md, Phase 2 |
| Таймаут транскрипции | 600000ms (10 мин) | SKILL.md, Phase 2 |
| Модель диаризации | pyannote/speaker-diarization-3.1 | transcribe.py |
| Язык AI-анализа | Русский | SKILL.md, Phase 4 prompt |

## Расширение функционала

### Как изменить модель whisper

В `skills/tscloc/SKILL.md`, Phase 2, секция "Determine model path":
- Изменить пути к моделям
- Или добавить новый вариант в логику выбора

### Как изменить язык AI-анализа

В `skills/tscloc/SKILL.md`, Phase 4, секция "Launch Task tool":
- Изменить prompt для Task subagent (сейчас: "Напиши анализ на РУССКОМ ЯЗЫКЕ")

### Как добавить поддержку нового формата

В `skills/tscloc/SKILL.md`, Phase 1, шаг 4:
- Добавить расширение в список: `mp4, mp3, wav, m4a, mov, webm, ogg, flac`

### Как добавить новую фазу обработки

В `skills/tscloc/SKILL.md`:
1. Добавить узел в Graphviz диаграмму
2. Описать новую фазу между существующими
3. Обновить Final Output

## Типичные потоки

### Транскрипция с диаризацией (основной)

1. Пользователь: `/tscloc ~/recordings/meeting.m4a`
2. SKILL.md → Claude валидирует файл, ffprobe метаданные
3. AskUserQuestion: язык (auto), диаризация (yes), анализ (yes)
4. Создание папки `~/tscloc/20260220-meeting/`
5. `python3 transcribe.py meeting.m4a --model turbo --output transcript.json`
6. Write about.md + transcript_source.md
7. Task subagent → AI-анализ → transcript_output.md
8. Final Report

### Быстрая транскрипция без диаризации

1. `/tscloc audio.mp3` → язык: en, диаризация: no, анализ: no
2. Используется distil модель (EN-only, быстрее)
3. `--no-diarize` → все сегменты → SPEAKER_00
4. Только about.md + transcript_source.md + transcript.json

## Ключевые решения

### Почему mlx-whisper вместо openai-whisper?

MLX-версия оптимизирована для Apple Silicon Neural Engine, значительно быстрее стандартного Whisper на M-чипах. Trade-off: работает только на Apple Silicon.

### Почему отдельный Python-скрипт, а не inline python?

Скрипт `transcribe.py` выделен отдельно для:
- Переиспользования вне Claude Code (`python3 transcribe.py audio.mp4`)
- Тестирования без Claude Code
- Чистого разделения ML-логики от UX-инструкций

### Почему symlink вместо копирования?

Symlink позволяет обновлять скилл через `git pull` без повторной установки.

### Почему ленивый import pyannote?

`pyannote.audio` — тяжёлая библиотека с длинным import time. Ленивый import (`from pyannote.audio import Pipeline` внутри функции) ускоряет запуск при `--no-diarize`.

## Известные ограничения

- **Apple Silicon only** — mlx-whisper требует M1/M2/M3/M4
- **HuggingFace token** — обязателен для моделей pyannote (диаризация)
- **Предзагрузка моделей** — модели whisper должны быть в `~/models/` заранее
- **Язык анализа** — AI-анализ жёстко задан на русском в prompt
- **Нет Windows** — setup.sh поддерживает только macOS и Linux
- **Нет стриминга** — весь файл обрабатывается целиком, нет chunk-обработки
