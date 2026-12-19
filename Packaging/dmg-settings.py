"""Finder layout for the local installer. Loaded only by dmgbuild."""
from pathlib import Path

app = Path(defines["app"])
format = "UDZO"
filesystem = "HFS+"
files = [str(app)]
symlinks = {"Applications": "/Applications"}
icon = str(app / "Contents" / "Resources" / "zOrbit.icns")
icon_locations = {app.name: (157, 177), "Applications": (471, 177)}
background = defines["art"]
window_rect = ((172, 142), (628, 390))
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
default_view = "icon-view"
icon_size = 112
text_size = 13
arrange_by = None
