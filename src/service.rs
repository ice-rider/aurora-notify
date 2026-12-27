use serde::Serialize;
use std::{collections::HashMap, sync::{mpsc, Arc, Mutex}};
use zbus::{connection::Builder, object_server::SignalEmitter, OwnedVariant};

const PATH: &str = "/org/freedesktop/Notifications";
const IFACE: &str = "org.freedesktop.Notifications";

#[derive(Debug)]
pub enum UiCommand {
    Action(u32, String),
    Reply(u32, String),
    Dismiss(u32),
    Expire(u32),
}

#[derive(Default)]
struct State {
    next_id: u32,
    active: HashMap<u32, Vec<String>>,
}

struct NotificationService {
    state: Arc<Mutex<State>>,
    events: mpsc::Sender<String>,
}

#[derive(Serialize)]
struct VisualNotification {
    id: u32,
    app: String,
    icon: String,
    title: String,
    body: String,
    actions: Vec<VisualAction>,
    has_default: bool,
    reply_placeholder: String,
    reply_submit: String,
    urgency: u8,
    timeout: i32,
}

#[derive(Serialize)]
struct VisualAction { key: String, label: String }

fn event(kind: &str, data: impl Serialize) -> String {
    serde_json::json!({"kind":kind,"data":data}).to_string()
}

#[zbus::interface(name = "org.freedesktop.Notifications")]
impl NotificationService {
    fn get_capabilities(&self) -> Vec<&'static str> {
        vec!["body", "actions", "icon-static", "inline-reply"]
    }

    fn get_server_information(&self) -> (&'static str, &'static str, &'static str, &'static str) {
        ("Aurora Notify", "Aurora Notify", "0.1.0", "1.2")
    }

    fn notify(
        &self,
        app_name: String,
        replaces_id: u32,
        app_icon: String,
        summary: String,
        body: String,
        actions: Vec<String>,
        hints: HashMap<String, OwnedVariant>,
        expire_timeout: i32,
    ) -> u32 {
        let mut state = self.state.lock().expect("notification state poisoned");
        let id = if replaces_id != 0 && state.active.contains_key(&replaces_id) {
            replaces_id
        } else {
            state.next_id = state.next_id.wrapping_add(1).max(1);
            state.next_id
        };
        state.active.insert(id, actions.clone());
        drop(state);

        let urgency = hints.get("urgency")
            .and_then(|value| u8::try_from(value).ok()
                .or_else(|| i32::try_from(value).ok().and_then(|n| u8::try_from(n).ok())))
            .unwrap_or(1);
        let buttons = actions.chunks_exact(2)
            .filter(|pair| pair[0] != "default")
            .map(|pair| VisualAction { key: pair[0].clone(), label: pair[1].clone() })
            .collect();
        let has_reply = actions.chunks_exact(2).any(|pair| pair[0] == "inline-reply");
        let hint_string = |key: &str| hints.get(key)
            .and_then(|value| <&str>::try_from(value).ok())
            .unwrap_or("").to_owned();
        let icon = if app_icon.is_empty() { hint_string("image-path") } else { app_icon };
        let notification = VisualNotification {
            id, app: app_name, icon, title: summary, body, actions: buttons,
            has_default: actions.chunks_exact(2).any(|pair| pair[0] == "default"),
            reply_placeholder: hint_string("x-kde-reply-placeholder-text"),
            reply_submit: hint_string("x-kde-reply-submit-button-text"),
            urgency,
            timeout: if expire_timeout == -1 {
                if urgency == 2 || has_reply { 0 } else if actions.is_empty() { 6000 } else { 9000 }
            } else { expire_timeout },
        };
        let _ = self.events.send(event("show", notification));
        id
    }

    async fn close_notification(&self, id: u32, #[zbus(signal_emitter)] emitter: SignalEmitter<'_>) {
        if self.state.lock().expect("notification state poisoned").active.remove(&id).is_some() {
            let _ = self.events.send(event("remove", id));
            let _ = Self::notification_closed(&emitter, id, 3).await;
        }
    }

    #[zbus(signal)]
    async fn action_invoked(emitter: &SignalEmitter<'_>, id: u32, action_key: &str) -> zbus::Result<()>;

    #[zbus(signal)]
    async fn notification_closed(emitter: &SignalEmitter<'_>, id: u32, reason: u32) -> zbus::Result<()>;

    #[zbus(signal)]
    async fn notification_replied(emitter: &SignalEmitter<'_>, id: u32, text: &str) -> zbus::Result<()>;
}

pub async fn run(events: mpsc::Sender<String>, commands: mpsc::Receiver<UiCommand>) -> zbus::Result<()> {
    let state = Arc::new(Mutex::new(State::default()));
    let connection = Builder::session()
        .name(IFACE)
        .serve_at(PATH, NotificationService { state: state.clone(), events: events.clone() })
        .build().await?;
    eprintln!("Aurora Notify owns {IFACE}");

    let worker_connection = connection.clone();
    std::thread::spawn(move || {
        while let Ok(command) = commands.recv() {
            match command {
                UiCommand::Action(id, key) => {
                    let mut state = state.lock().expect("notification state poisoned");
                    let valid = state.active.get(&id).is_some_and(|actions| actions.chunks_exact(2).any(|a| a[0] == key));
                    if valid { state.active.remove(&id); }
                    drop(state);
                    if valid {
                        let _ = zbus::block_on(worker_connection.emit_signal(None::<&str>, PATH, IFACE, "ActionInvoked", &(id, key)));
                        let _ = zbus::block_on(worker_connection.emit_signal(None::<&str>, PATH, IFACE, "NotificationClosed", &(id, 2u32)));
                    }
                }
                UiCommand::Reply(id, text) => {
                    let mut state = state.lock().expect("notification state poisoned");
                    let valid = state.active.get(&id).is_some_and(|actions| actions.chunks_exact(2).any(|a| a[0] == "inline-reply"));
                    if valid { state.active.remove(&id); }
                    drop(state);
                    if valid {
                        let _ = zbus::block_on(worker_connection.emit_signal(None::<&str>, PATH, IFACE, "NotificationReplied", &(id, text)));
                        let _ = zbus::block_on(worker_connection.emit_signal(None::<&str>, PATH, IFACE, "NotificationClosed", &(id, 2u32)));
                    }
                }
                UiCommand::Dismiss(id) => {
                    if state.lock().expect("notification state poisoned").active.remove(&id).is_some() {
                        let _ = zbus::block_on(worker_connection.emit_signal(None::<&str>, PATH, IFACE, "NotificationClosed", &(id, 2u32)));
                    }
                }
                UiCommand::Expire(id) => {
                    if state.lock().expect("notification state poisoned").active.remove(&id).is_some() {
                        let _ = zbus::block_on(worker_connection.emit_signal(None::<&str>, PATH, IFACE, "NotificationClosed", &(id, 1u32)));
                    }
                }
            }
        }
    });
    std::future::pending::<()>().await;
    #[allow(unreachable_code)]
    Ok(())
}

pub fn send_preview(events: &mpsc::Sender<String>) {
    for (id, app, icon, title, body, urgency, actions) in [
        (1, "Dolphin", "system-file-manager", "Файлы перемещены", "3 файла отправлены в корзину. Можно отменить действие.", 0, vec![VisualAction { key: "undo".into(), label: "Отменить".into() }]),
        (2, "KDE Connect", "kdeconnect", "Новое сообщение", "Привет! Встретимся сегодня вечером?", 1, vec![VisualAction { key: "inline-reply".into(), label: "Ответить".into() }, VisualAction { key: "later".into(), label: "Позже".into() }]),
        (3, "Система", "dialog-warning", "Обновления готовы", "Найдено 12 обновлений. Установить сейчас?", 2, vec![VisualAction { key: "open".into(), label: "Открыть".into() }]),
        (4, "Браузер", "internet-web-browser", "Загрузка завершена", "Файл сохранён в папку загрузок.", 0, vec![VisualAction { key: "folder".into(), label: "Показать".into() }]),
        (5, "Музыка", "audio-headphones", "Сейчас играет", "Новая подборка готова к прослушиванию.", 1, vec![]),
    ] {
        let _ = events.send(event("show", VisualNotification {
            id, app: app.into(), icon: icon.into(), title: title.into(), body: body.into(),
            actions, urgency, timeout: 0,
            has_default: false, reply_placeholder: "Написать ответ…".into(), reply_submit: "Отправить".into(),
        }));
    }
}
