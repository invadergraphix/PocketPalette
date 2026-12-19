import os
base = os.path.abspath(defines["base"])
files = [os.path.join(base, "Pocket Palette.app")]
symlinks = {"Applications": "/Applications"}
icon_locations = {"Pocket Palette.app": (158, 167), "Applications": (482, 167)}
background = os.path.join(base, "background.png")
window_rect = ((170, 150), (640, 436))
icon_size = 106
text_size = 13
show_toolbar = False
show_status_bar = False
show_pathbar = False
show_sidebar = False
show_tab_view = False
default_view = "icon-view"
format = "UDZO"
