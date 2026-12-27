use std::sync::{mpsc, Mutex, OnceLock};

use cxx_qt_lib::QString;

use crate::service::UiCommand;

static EVENTS: OnceLock<Mutex<mpsc::Receiver<String>>> = OnceLock::new();
static COMMANDS: OnceLock<mpsc::Sender<UiCommand>> = OnceLock::new();

pub fn connect(events: mpsc::Receiver<String>, commands: mpsc::Sender<UiCommand>) {
    EVENTS.set(Mutex::new(events)).ok();
    COMMANDS.set(commands).ok();
}

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    extern "RustQt" {
        #[qobject]
        #[qml_element]
        type NotificationBridge = super::NotificationBridgeRust;

        #[qinvokable]
        #[cxx_name = "takeEvents"]
        fn take_events(&self) -> QString;

        #[qinvokable]
        #[cxx_name = "invokeAction"]
        fn invoke_action(&self, id: u32, key: &QString);

        #[qinvokable]
        #[cxx_name = "sendReply"]
        fn send_reply(&self, id: u32, text: &QString);

        #[qinvokable]
        #[cxx_name = "dismissNotification"]
        fn dismiss_notification(&self, id: u32);

        #[qinvokable]
        #[cxx_name = "expireNotification"]
        fn expire_notification(&self, id: u32);
    }
}

#[derive(Default)]
pub struct NotificationBridgeRust;

impl qobject::NotificationBridge {
    pub fn take_events(&self) -> QString {
        let Some(events) = EVENTS.get() else { return QString::from("[]") };
        let Ok(receiver) = events.lock() else { return QString::from("[]") };
        let mut batch = Vec::new();
        while let Ok(event) = receiver.try_recv() {
            batch.push(event);
            if batch.len() >= 64 { break; }
        }
        QString::from(&format!("[{}]", batch.join(",")))
    }

    pub fn invoke_action(&self, id: u32, key: &QString) {
        if let Some(commands) = COMMANDS.get() {
            let _ = commands.send(UiCommand::Action(id, key.to_string()));
        }
    }

    pub fn send_reply(&self, id: u32, text: &QString) {
        if let Some(commands) = COMMANDS.get() {
            let _ = commands.send(UiCommand::Reply(id, text.to_string()));
        }
    }

    pub fn dismiss_notification(&self, id: u32) {
        if let Some(commands) = COMMANDS.get() {
            let _ = commands.send(UiCommand::Dismiss(id));
        }
    }

    pub fn expire_notification(&self, id: u32) {
        if let Some(commands) = COMMANDS.get() {
            let _ = commands.send(UiCommand::Expire(id));
        }
    }
}
