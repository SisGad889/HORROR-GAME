# Источники и инструменты

## Ползун

Исходный силуэт, цвет и материалы основаны на трёх изображениях, предоставленных для проекта. Для [многовидовой реконструкции Tripo](https://www.tripo3d.ai/product-doc/studio/model-generation/multi-view-to-3d) использованы фас, левый профиль и спина. Кадры подвала задали расположение труб, масштаб, камеру и свет. Сцена и записанные тесты отрисованы в Godot.

- Модель HD 3.5 с PBR 4K. Задание `01a2992e-27bf-78f9-9ad8-d437913b0bc9`.
- Модель в Tripo Studio `01a29932-1dec-71f5-8c4b-28f17573f81b`.
- Экспорт `01a29933-3796-7d35-b1e8-6de341519e11`.
- В исходном проекте лежат результат реконструкции `tools/source/BasementCrawler.glb`, рабочий файл художника `tools/source/Crawler.blend` и игровой риг `assets/creature/Crawler.glb`. В исполняемую сборку попадают только игровые ресурсы.

## Поверхности

В основу материалов подвала и рукояти легли сканы Poly Haven. На сайте действует [лицензия CC0](https://polyhaven.com/license). Карты объединены и обработаны в `tools/weathering.py`. В трёхмерной сцене их используют отдельные шейдеры бетона, штукатурки и металла.

| Скан | Авторы |
|---|---|
| [Painted Concrete](https://polyhaven.com/a/painted_concrete) | Dimitrios Savva, Dario Barresi |
| [Peeling Painted Wall](https://polyhaven.com/a/peeling_painted_wall) | Dimitrios Savva |
| [Dirty Concrete](https://polyhaven.com/a/dirty_concrete) | Rob Tuytel |
| [Concrete Wall 005](https://polyhaven.com/a/concrete_wall_005) | Dimitrios Savva, Dario Barresi |
| [Damaged Concrete Floor 03](https://polyhaven.com/a/damaged_concrete_floor_03) | Amal Kumar |
| [Rusty Metal 04](https://polyhaven.com/a/rusty_metal_04) | Amal Kumar |
| [Rusty Metal 05](https://polyhaven.com/a/rusty_metal_05) | Amal Kumar |
| [Rough Wood](https://polyhaven.com/a/rough_wood) | Rob Tuytel |
| [Fabric Leather 01](https://polyhaven.com/a/fabric_leather_01) | Rob Tuytel |

Фонарь и кисть собраны процедурно в `tools/flashlight.py`.  В исполняемой версии нет обращения к внешним сервисам.

## Голос и предметы

Пять исходников из личной подборки лежат вне проекта. В сборке находятся обработанные слои для испытания. Происхождение и условия дальнейшего распространения этих пяти записей отдельно не проверялись. `tools/voice_lab.py` проверяет префиксы SHA-256, меняет высоту, огибающую и спектр, разделяет грудной и гортанный слои. В игре их воспроизводят разные источники с отражениями от текущего коридора.

| Запись | Первые 16 цифр SHA-256 |
|---|---|
| freesound_community-angry-baby-cry-36152.mp3 | 76c32b6dc8172d36 |
| freesound_community-funny_moaning-101177.mp3 | d7128358c681a4fc |
| dragon-studio-deep-sea-monster-roar-329857.mp3 | a2a83bac76bd1491 |
| dragon-studio-monster-growl-382706.mp3 | 08907498dfeb8cee |
| dragon-studio-monster-growl-390285.mp3 | 9c81427103b749bb |

Шаги, удары, смятие металла, звуки жидкости и движения ползуна синтезированы в том числе в `tools/foley.py`, `tools/impact_sounds.py`, `tools/yard_foley.py` и `tools/outpour.py`.

## Меню

Использованы [Rubik](https://github.com/googlefonts/rubik) и [JetBrains Mono](https://github.com/JetBrains/JetBrainsMono) с лицензией SIL Open Font License 1.1. Уведомления обеих гарнитур находятся в файлах *-OFL.txt. Для нативной библиотеки приложена лицензия godot-cpp.

## Движок

Игра работает на [Godot Engine](https://godotengine.org/). Рядом с исполняемым файлом находится `GODOT-LICENSES.txt` с текстом лицензии и уведомлениями о сторонних компонентах. Их извлекает из установленной версии `tools/notices.gd`. См. [рекомендации Godot](https://docs.godotengine.org/en/stable/about/complying_with_licenses.html).

## Руки и оружие

В боевой сцене используется одна модель пистолета. Обе перчатки, ткань, скелет, корпус, магазин, спуск и затвор взяты из комплекта Cransh, предоставленного Виктором. Для игры разделены подвижные детали, исправлены веса кистей, уточнены хват, движение подушечки указательного пальца и движение большого пальца. Авторские перезарядки синхронизированы со звуком и механикой. В игре отдачу корпуса рассчитывает физическая модель.

Из второго комплекта DJMaesen перенесены движения одной руки при удержании, нажатии, подъёме и опускании пистолета. Модель и текстуры второго комплекта в игру не включены. В архиве указана лицензия **CC BY-NC 4.0** для некоммерческого использования.

> This work is based on "FPS pistol animations" (https://sketchfab.com/3d-models/fps-pistol-animations-0d7a343dcb6f401197a73c91aee93f6d) by Cransh (https://sketchfab.com/ccransh) licensed under CC-BY-4.0 (http://creativecommons.org/licenses/by/4.0/)

> This work is based on "Pistol Animated" (https://sketchfab.com/3d-models/pistol-animated-f4d14fe2e7d94070afe730ab99458714) by DJMaesen (https://sketchfab.com/bumstrum) licensed under CC-BY-NC-4.0 (http://creativecommons.org/licenses/by-nc/4.0/)


Револьвер из архива Виктора — [HD Revolver, TerMaty](https://sketchfab.com/3d-models/hd-revolver-f98c4433d50344cc92c482e338a1fd11). Отделены барабан, кран, выбрасыватель, защёлка, курок, спуск и шесть патронов. Положение зарядника рассчитывается отдельно. В описании загрузки TerMaty ссылается на [Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3449235853), Valve и изначальных авторов. Он обозначает свою работу как некоммерческий фанатский проект. Перед публикацией или продажей нужно проверить права на оригинал.

В старых пробных роликах встречаются [Human Left Hand 3D Model Free, iGauravRajput](https://sketchfab.com/3d-models/human-left-hand-3d-model-free-429c60007456450c82df9b3481a79b93) под [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) и [H&K USP 9mm Pistol, Elisei](https://sketchfab.com/3d-models/hk-usp-9mm-pistol-dd4d144db20140a580848592697bc2b2). Для тестов кисть зеркально отражалась, получала скелет и меняла позу, а у пистолета отделялись подвижные части. Обе модели выведены из боевой сцены и сборки.

## Выстрелы, механика и попадания

Восемь исходных записей Freesound под [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) использованы в звуковых слоях. Файлы, контрольные суммы и страницы записей перечислены в [каталоге исходников звука](../tools/recordings/sources.json). Обработка включает выбор отдельных событий, изменение высоты, выравнивание спектра, смешивание и синтез. Отражения рассчитываются во время игры.

- [Nox_Sound — Weapon_Revolver_Shots_Stereo.wav](https://freesound.org/people/Nox_Sound/sounds/541818/)
- [johanwestling — gun_.22mm_7.5mm_9mm_close_single_shots_m10.wav](https://freesound.org/people/johanwestling/sounds/377786/)
- [IENBA — Gore Cabbage](https://freesound.org/people/IENBA/sounds/607909/)
- [lolamadeus — Watermelon_Squelch4.wav](https://freesound.org/people/lolamadeus/sounds/159669/)
- [dslrguide — Concrete Hit 2](https://freesound.org/people/dslrguide/sounds/321478/)
- [loganzsound — Concrete Breaks Several Denoised](https://freesound.org/people/loganzsound/sounds/843339/)
- [o_ciz — Revolver reloading_2(click, gun, pistol, weapon, metal).wav](https://freesound.org/people/o_ciz/sounds/475420/)
- [Jon285 — 357Mag.wav](https://freesound.org/people/Jon285/sounds/49512/)

## Графические материалы и ориентиры

[Первый концепт вида от игрока](concepts/01-hands.png) и лист масок брызг в `combat/effects/Spatter.png` сделаны встроенным генератором изображений. Сохранены [запрос на концепт](concepts/01-hands.md) и [запрос на маски](concepts/02-spatter.md). Концепт оформления подвала предоставлен Виктором. Кадры роликов [ILL](https://www.youtube.com/watch?v=XxnUQG1hWio) и [Unrecord](https://www.youtube.com/watch?v=5qvVNzsJyB0) изучались для сравнения поведения, масштаба и движения. В сборку эти видео и их аудиодорожки не включены.
