# Сборка «Подвала»

Для игры достаточно [готового архива из релиза](https://github.com/SisGad889/HORROR-GAME/releases/latest). Для работы с исходниками нужен Godot **4.8 stable**. Команды ниже выполняются в Linux x86-64, в корне репозитория.

## Быстрый старт

```bash
git clone https://github.com/SisGad889/HORROR-GAME.git
cd HORROR-GAME
godot --headless --import
godot --editor project.godot
```

Запуск из редактора — **F5**. Первый импорт распаковывает модели и обрабатывает текстуры. В репозитории есть запечённые уровни и обе библиотеки расширения `native/bin`. Для первого запуска пересобирать их не требуется.

| Где искать | Что там находится |
| --- | --- |
| `ui/Title.tscn`, `ui/options.gd` | Вход в игру и настройки |
| `level/house/House.tscn` | Подъезд № 3 |
| `level/Shift.tscn`, `combat/Gallery.tscn` | Водоотлив и тренировочная галерея |
| `creature/`, `combat/`, `scene/` | Поведение, оружие, эффекты и звук |
| `tools/native/`, `native/viscera.gdextension` | Расчёты на C++ и загрузка библиотек |
| `tools/runtime/` | Изменения рендера для Linux с DLSS |

## Нативное расширение

Понадобятся Git, компилятор C++17 и SCons. Для кросс-компиляции Windows добавьте в PATH LLVM-MinGW с целью `x86_64-w64-mingw32`. При первом вызове сценарий получает закреплённую ревизию godot-cpp. После изменений C++ соберите обе библиотеки по очереди.

```bash
bash tools/build_native.sh linux
bash tools/build_native.sh windows
```

По умолчанию используется шесть заданий SCons. Число можно изменить переменной `JOBS`. Путь к собственной копии godot-cpp задаёт `GODOT_CPP`.

## Экспорт

Установите шаблоны экспорта **4.8 stable** для Linux и Windows x86-64. Системные шаблоны остаются без изменений. Для стандартного рендера на обеих системах выполните

```bash
bash tools/export.sh --house --windows --stock
bash tools/package.sh
```

Для варианта релиза с DLSS в Linux установите [зависимости сборки Godot для Linux](https://docs.godotengine.org/en/4.8/engine_details/development/compiling/compiling_for_linuxbsd.html), Clang, LLD, SCons, Python с zstandard, curl и patch. Потребуется место для сборки движка. Сценарий проверяет SHA-256 исходников Godot и компонентов NVIDIA. Версия SDK в этой сборке — [310.9.16](https://github.com/NVIDIA/DLSS/releases/tag/v310.9.16).

```bash
bash tools/runtime/build.sh
bash tools/export.sh --house --windows --dlss
bash tools/package.sh
```

В обоих вариантах Windows использует штатный шаблон. Сценарий экспорта проверяет загрузку Linux-версии без окна. При упаковке требуются `zip`, `unzip` и `sha256sum`. Номер сборки берётся из `config/version` в `project.godot`.

- `build/house/` и `build/windows/` содержат готовые файлы.
- В `build/` появятся архивы ZIP с папкой игры, русской инструкцией, библиотеками и уведомлениями об авторстве. Рядом сохранятся контрольные суммы.
- Если ваш исполняемый файл движка называется иначе, задайте переменную `GODOT` перед вызовом `tools/export.sh`.

## Проверки

```bash
godot --headless --script tests/house/clearance.gd -- --test
godot --headless --fixed-fps 60 --script tests/level_ui_flow.gd -- --test --shift --combat --props --ui-test --audio-test --breach
godot --headless --fixed-fps 60 --script tests/ward/circuit.gd -- --test --shift --combat --props --breach
```

Первая проверка исследует габариты проходов. Вторая открывает главы через меню, проверяет паузу, настройки и перезапуск. Третья проходит «Водоотлив». Для запекания изменённой геометрии «Подъезда № 3» нужна графическая сессия с Vulkan.

```bash
godot --script tools/house/build.gd
godot --script tools/bake_radiance.gd -- --house
```

## Состав релиза

Полный ролик хранится [в релизе v254](https://github.com/SisGad889/HORROR-GAME/releases/download/v254/53-house-full.mp4). Для сверки положите его в `docs/media/` и выполните `(cd docs/media && sha256sum -c 53-house-full.mp4.sha256)`.

Сведения об источниках находятся в [materials.md](materials.md) и [model-credits.txt](model-credits.txt). Условия включённых компонентов NVIDIA приведены в `NVIDIA-RTX-SDK-LICENSE.txt` в Linux-архиве. Перед отдельной публикацией материалов проверьте условия соответствующих авторов.
