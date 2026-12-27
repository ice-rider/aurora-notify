#!/usr/bin/env bash
set -euo pipefail

systemctl --user disable --now aurora-notify.service

qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript '
  for (const panel of panels()) {
    for (const widget of panel.widgets()) {
      if (widget.type !== "org.kde.plasma.systemtray") continue;
      widget.currentConfigGroup = ["General"];
      const items = widget.readConfig("extraItems").split(",").filter(Boolean);
      if (!items.includes("org.kde.plasma.notifications")) {
        items.push("org.kde.plasma.notifications");
        widget.writeConfig("extraItems", items.join(","));
      }
    }
  }
  print("Plasma notifications re-enabled");
'

systemctl --user restart plasma-plasmashell.service
