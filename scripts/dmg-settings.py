# dmgbuild settings for the installer disk image.
# Invoked by `make dmg`:  dmgbuild -s scripts/dmg-settings.py -D app=... -D background=... -D icon=...
# `defines` is injected by dmgbuild. Coordinates match scripts/make-dmg-background.swift.
import os

app = defines["app"]  # noqa: F821
app_name = os.path.basename(app)

format = "UDZO"  # zlib-compressed, read-only
files = [app]
symlinks = {"Applications": "/Applications"}

icon = defines["icon"]  # noqa: F821  (volume icon)
background = defines["background"]  # noqa: F821

window_rect = ((200, 160), (620, 420))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False

icon_size = 112
text_size = 13
arrange_by = None
icon_locations = {
    app_name: (165, 190),
    "Applications": (455, 190),
}
