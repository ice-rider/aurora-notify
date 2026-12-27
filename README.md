# Aurora Notify

Компактные системные уведомления для KDE Plasma/Wayland. Сервис D-Bus написан на Rust, интерфейс — на QML/Qt 6. В комплекте четыре темы: `aurora`, `frost`, `neon`, `paper`.

## Сборка

Нужны Rust, Qt 6 Declarative, Kirigami и LayerShellQt. На текущей системе они уже установлены.

```bash
cargo build --release
target/release/aurora-notify --preview --theme=neon
target/release/aurora-notify --preview --theme=neon --preview-focus-test
```

Предпросмотр не занимает D-Bus имя системных уведомлений. Для обычного запуска используйте `aurora-notify --theme=neon` после отключения уведомлений Plasma в настройках системного лотка. Одновременно два обработчика уведомлений работать не могут.

Программа поддерживает стандартные действия, действие по клику на карточку, закрытие, замену уведомления по ID и быстрый текстовый ответ KDE (`inline-reply`/`NotificationReplied`). По умолчанию выводит не больше пяти карточек. Открытый ответ и его черновик сохраняются, когда приходит новое уведомление; если стопка заполнена, вытесняется другая карточка. Критические уведомления и быстрые ответы не закрываются автоматически, если отправитель не запросил явное время.

`aurora-notify.service` — шаблон пользовательского systemd-сервиса. Для смены темы измените аргумент `--theme=` в установленном unit-файле и выполните `systemctl --user daemon-reload && systemctl --user restart aurora-notify.service`.

Кнопки стандартных уведомлений работают через `ActionInvoked`; текстовый ответ — через расширение KDE `NotificationReplied`. Форматирование тела и изображения из D-Bus `image-data` пока не отображаются; текст показывается как обычный текст, а иконки приложений берутся из темы значков или `app_icon`.

Чтобы вернуться к штатным уведомлениям, запустите `bash restore-plasma.sh` из этого каталога. Скрипт выключит сервис Aurora Notify и вернёт виджет уведомлений в системный лоток Plasma. Исходная конфигурация Plasma сохранена также в `~/.config/plasma-org.kde.plasma.desktop-appletsrc.aurora-backup`.
