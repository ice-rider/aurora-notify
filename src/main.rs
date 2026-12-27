mod bridge;
mod service;

use cxx_qt_lib::{QGuiApplication, QQmlApplicationEngine, QUrl};
use std::{sync::mpsc, thread};

fn main() {
    let preview = std::env::args().any(|arg| arg == "--preview");
    let headless = std::env::args().any(|arg| arg == "--headless");
    let (event_tx, event_rx) = mpsc::channel();
    let (command_tx, command_rx) = mpsc::channel();
    bridge::connect(event_rx, command_tx);

    if headless {
        if let Err(error) = zbus::block_on(service::run(event_tx, command_rx)) {
            eprintln!("Aurora Notify: {error}");
            std::process::exit(1);
        }
        return;
    }
    if preview {
        service::send_preview(&event_tx);
    } else {
        thread::spawn(move || {
            if let Err(error) = zbus::block_on(service::run(event_tx, command_rx)) {
                eprintln!("Aurora Notify: {error}");
                std::process::exit(1);
            }
        });
    }

    // LayerShellQt selects the Wayland shell integration before the first window exists.
    if std::env::var("XDG_SESSION_TYPE").as_deref() == Ok("wayland") {
        std::env::set_var("QT_WAYLAND_SHELL_INTEGRATION", "layer-shell");
    }

    let mut app = QGuiApplication::new();
    let mut engine = QQmlApplicationEngine::new();
    if let Some(engine) = engine.as_mut() {
        engine.load(&QUrl::from("qrc:/qt/qml/io/github/auroranotify/qml/main.qml"));
    }
    if let Some(app) = app.as_mut() { app.exec(); }
}
