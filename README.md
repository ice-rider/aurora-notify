# Aurora Notify

Системные уведомления для KDE Plasma на Wayland. Карточки появляются снизу справа. Их рисует QML, а Rust принимает уведомления приложений через D-Bus и возвращает им нажатия кнопок.

![Тема Neon: пять уведомлений](previews/neon.png)

## Что работает

- До пяти карточек на экране. Новое уведомление не сбрасывает текст, который уже набран в поле ответа.
- Кнопки приложений: «Отменить», «Пометить прочитанным» и другие. Нажатие передаётся отправителю уведомления.
- Быстрый ответ в поле ввода для приложений, которые поддерживают расширение KDE `inline-reply`.
- Закрытие, время показа и обновление существующего уведомления по его ID.
- Четыре темы: `neon`, `aurora`, `frost`, `paper`.

## Установка на Arch Linux и Garuda

Нужны Rust, Qt 6, Kirigami и LayerShellQt:

```bash
sudo pacman -S --needed rust qt6-base qt6-declarative qt6-wayland kirigami layer-shell-qt
git clone https://github.com/ice-rider/aurora-notify.git
cd aurora-notify
cargo build --release
install -Dm755 target/release/aurora-notify ~/.local/bin/aurora-notify
install -Dm644 aurora-notify.service ~/.config/systemd/user/aurora-notify.service
```

В настройках системного лотка Plasma отключите элемент **«Уведомления»**. Затем запустите:

```bash
systemctl --user restart plasma-plasmashell.service
systemctl --user daemon-reload
systemctl --user enable --now aurora-notify.service
notify-send 'Aurora Notify' 'Готово: уведомления теперь показывает Neon.'
```

Если сервис не запустился, проверьте `systemctl --user status aurora-notify.service`. Он должен владеть D-Bus именем `org.freedesktop.Notifications`; одновременно со штатным обработчиком Plasma запустить его нельзя.

## Темы и предпросмотр

По умолчанию в systemd-сервисе выбрана тема Neon. Чтобы посмотреть остальные без замены системных уведомлений:

```bash
target/release/aurora-notify --preview --theme=aurora
target/release/aurora-notify --preview --theme=frost
target/release/aurora-notify --preview --theme=paper
```

![Aurora](previews/aurora.png)
![Frost](previews/frost.png)
![Paper](previews/paper.png)

Для постоянной смены темы замените `--theme=neon` в `~/.config/systemd/user/aurora-notify.service`, затем выполните:

```bash
systemctl --user daemon-reload
systemctl --user restart aurora-notify.service
```

## Быстрый ответ

Если приложение прислало кнопку ответа, она открывает поле ввода. Enter или кнопка «Отправить» передают текст приложению. Новые уведомления не закрывают поле и не стирают черновик.

![Поле быстрого ответа](previews/neon-reply.png)

## Ограничения

Aurora Notify показывает обычный текст и значки приложений. HTML-разметка внутри сообщения и встроенные изображения `image-data` пока не отображаются. История уведомлений и режим «Не беспокоить» Plasma после отключения её виджета недоступны в Aurora Notify. Ход копирования файлов KDE обслуживается отдельным сервисом Plasma.

Чтобы вернуться к штатным уведомлениям, выполните `bash restore-plasma.sh` из каталога проекта. Скрипт выключит Aurora Notify и вернёт элемент «Уведомления» в системный лоток.

Код распространяется под [MIT](LICENSE).
