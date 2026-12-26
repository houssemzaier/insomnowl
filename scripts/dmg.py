# The installer's window, for dmgbuild: the owl, an arrow, the Applications folder. The words are in the background,
# drawn by `swift run Insomnowl --render`, and the places of the icons match it.
import os.path

app = "dist/Insomnowl.app"
format = "ULFO"
files = [app]
symlinks = {"Applications": "/Applications"}
icon = os.path.join(app, "Contents/Resources/AppIcon.icns")
# dmg-background@2x.png beside it is for Retina screens.
background = "Resources/dmg-background.png"
# Finder on macOS 27 ignores this size and opens every disk image at this very one.
window_rect = ((200, 120), (920, 436))
default_view = "icon-view"
show_status_bar = show_tab_view = show_toolbar = show_pathbar = show_sidebar = False
icon_size = 110
text_size = 13
icon_locations = {
    "Insomnowl.app": (290, 172),
    "Applications": (630, 172),
    # Out of sight on the Macs that show hidden files.
    ".background.tiff": (1100, 172),
    ".VolumeIcon.icns": (1100, 330),
}
