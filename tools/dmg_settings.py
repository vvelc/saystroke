# dmgbuild settings for the installer DMG. Used by tools/make_dmg.sh.
import os
app = defines.get("app", "build/Saystroke.app")  # noqa: F821 (dmgbuild injects `defines`)
appname = os.path.basename(app)

format = "ULFO"            # LZFSE, compact and fast to open
filesystem = "APFS"
size = None
files = [app]
symlinks = {"Applications": "/Applications"}
badge_icon = None
icon = "Resources/AppIcon.icns"   # volume icon

background = "Resources/dmg-background.tiff"
window_rect = ((200, 160), (640, 400))
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
default_view = "icon-view"
show_icon_preview = False
arrange_by = None
icon_size = 112
text_size = 13
label_pos = "bottom"
icon_locations = {appname: (170, 200), "Applications": (470, 200)}
hide_extensions = [appname]
