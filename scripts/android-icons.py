#!/usr/bin/env python3
"""Icone Material per Android al posto dei simboli SF che Skip non mappa.

Scarica da Material Symbols (Google, Apache-2.0) gli SVG indicati qui sotto, li mette come risorse del modulo Android
(`android/Sources/ChalkProbe/Resources/Module.xcassets/sf_<nome>.imageset`) e genera `AndroidIcons.swift` con l'elenco dei
nomi SF coperti: `Image.symbol(_:)` (DesignSystem) li usa su Android, tutti gli altri passano da `Image(systemName:)`.
Uso: python3 scripts/android-icons.py    (serve la rete; i file scaricati restano nel repository)"""
import json
import os
import sys
import subprocess

# nome SF → nome Material Symbols
ICONS = {
    "sunrise": "wb_twilight", "sun.max": "light_mode", "classroom": "school",
    "chart.line.uptrend.xyaxis": "show_chart", "figure.walk.departure": "directions_walk",
    "megaphone": "campaign", "person.slash": "person_off", "door.left.hand.open": "door_open",
    "clock.badge.exclamationmark": "schedule", "clock": "schedule", "clock.fill": "schedule",
    "arrow.clockwise": "refresh", "arrow.down.circle.fill": "arrow_circle_down", "arrow.up.right.square": "open_in_new",
    "arrow.uturn.backward": "undo", "book.closed.fill": "book", "text.book.closed.fill": "menu_book",
    "calendar.badge.checkmark": "event_available", "calendar.badge.exclamationmark": "event_busy",
    "calendar.badge.plus": "calendar_add_on", "checkmark.bubble": "mark_chat_read",
    "checkmark.seal": "verified", "checkmark.seal.fill": "verified", "doc.on.doc": "content_copy",
    "doc.richtext": "description", "doc.richtext.fill": "description", "doc.text": "article",
    "ellipsis.circle": "more_horiz", "exclamationmark.circle.fill": "error", "eye": "visibility",
    "graduationcap": "school", "graduationcap.fill": "school", "hand.raised": "back_hand", "ladybug": "bug_report",
    "link.badge.plus": "add_link", "party.popper": "celebration", "pencil.and.list.clipboard": "assignment",
    "person.2": "group", "questionmark.circle": "help", "safari.fill": "explore", "signature": "draw",
    "tray": "inbox", "circle": "radio_button_unchecked", "checkmark.bubble.fill": "mark_chat_read",
    "exclamationmark.bubble.fill": "feedback", "pin.fill": "push_pin", "tray.and.arrow.up.fill": "upload", "line.3.horizontal.decrease.circle": "filter_list",
    "line.3.horizontal.decrease.circle.fill": "filter_alt", "text.alignleft": "notes",
}

root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "android", "Sources", "ChalkProbe")
catalog = os.path.join(root, "Resources", "Module.xcassets")
base = "https://raw.githubusercontent.com/google/material-design-icons/master/symbols/web/{0}/materialsymbolsoutlined/{0}_24px.svg"
cache = {}
done = []
for sf, material in sorted(ICONS.items()):
    folder = os.path.join(catalog, "sf_" + sf.replace(".", "_") + ".imageset")
    target = os.path.join(folder, "icon.svg")
    if not os.path.exists(target):
        if material not in cache:
            try:
                cache[material] = subprocess.run(["curl", "-fsS", "--max-time", "30", base.format(material)], check=True, capture_output=True).stdout
            except Exception as error:
                print("manca %s (%s): %s" % (sf, material, error), file=sys.stderr)
                continue
        os.makedirs(folder, exist_ok=True)
        svg = cache[material].decode()
        # Il viewBox originale (0 -960 960 960) farebbe un'icona da 960 punti: lo porto a 24x24 scalando il tracciato.
        body = svg[svg.index("<path"):svg.rindex("</svg>")]
        svg = ('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">'
               '<g transform="translate(0 24) scale(0.025)">' + body + '</g></svg>')
        open(target, "w").write(svg)
        json.dump({"images": [{"filename": "icon.svg", "idiom": "universal"}],
                   "info": {"author": "xcode", "version": 1},
                   "properties": {"preserves-vector-representation": True, "template-rendering-intent": "template"}},
                  open(os.path.join(folder, "Contents.json"), "w"), indent=2)
    done.append(sf)

names = ",\n        ".join('"%s"' % n for n in sorted(done))
open(os.path.join(root, "AndroidIcons.swift"), "w").write(
    "// Generato da scripts/android-icons.py: i simboli SF che su Android hanno un'icona Material tra le risorse.\n"
    "enum AndroidIcons {\n    static let names: Set<String> = [\n        %s\n    ]\n}\n" % names)
print("icone: %d" % len(done))
