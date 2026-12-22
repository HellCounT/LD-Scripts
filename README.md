# LD Scripts

Набор ReaScript для REAPER с установкой и обновлениями через [ReaPack](https://reapack.com/).

## Установка

1. Установи расширение [ReaPack](https://reapack.com/user-guide#installation) и перезапусти REAPER.
2. Открой **Extensions → ReaPack → Manage repositories**.
3. Выбери **Import/export → Import repositories** и вставь адрес:

   ```text
   https://github.com/HellCounT/LD-Scripts/raw/main/index.xml
   ```

4. Открой **Browse packages**, найди нужные скрипты и выбери **Install**.

Добавление репозитория само по себе не устанавливает все пакеты. Для автоматической установки новых пакетов можно включить **Options → Install new packages when synchronizing**.

## Обновления

Запусти **Extensions → ReaPack → Synchronize packages**. ReaPack обновит уже установленные скрипты до последних стабильных версий.

## Содержимое

| Категория | Скрипт | Назначение |
| --- | --- | --- |
| Items | Bounce selected item to new track with FX | Рендерит выбранный item на новый трек вместе с FX. |
| Items | Commit ARA or Take FX | Применяет ARA/Take FX с сохранением mono/stereo. |
| MIDI | MIDI Rhythm Cutter | Нарезает MIDI items по ритму guide item. |
| MIDI Editor | Fix Note Ends After Quantization | Исправляет окончания нот по swing-сетке. |
| MIDI Editor | Insert Scale Triad | Вставляет трезвучие по позиции и высоте курсора. Требуется SWS. |
| MIDI Editor | Split Note By Division | Делит выбранные ноты на музыкальные доли. |
| Tracks | Add Guitar Doubletrack | Создаёт папку для записи гитарного даблтрека. |
| Tracks | Auto Rename Items With Track | Переименовывает active takes при переименовании трека. |
| Tracks | Pack Selected Tracks Into Folder | Упаковывает выбранные треки в именованную папку-шину. |

## Публикация изменений

Каждый пакет описан метаданными в начале `.lua`-файла:

```lua
-- @description Example script
-- @author LD
-- @version 1.1
-- @changelog
--   Fixed an issue.
```

Порядок релиза:

1. Изменить скрипт.
2. Повысить его `@version` и обновить `@changelog`. Без повышения версии ReaPack не предложит обновление.
3. Отправить изменения в ветку `main`.
4. GitHub Actions проверит пакеты и автоматически обновит `index.xml`.

`index.xml` — генерируемый файл, вручную его редактировать не нужно. Каталоги верхнего уровня становятся категориями ReaPack; скрипты в корне репозитория не индексируются.
