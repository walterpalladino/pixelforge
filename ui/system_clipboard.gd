class_name SystemClipboard
extends RefCounted
## Puts a picture on the operating system's clipboard, so copied pixels can be
## pasted into other programs.
##
## Godot can read pictures from the clipboard but not write them, so the picture
## is saved as a PNG and handed to the platform's own tool: osascript on macOS,
## PowerShell on Windows, wl-copy (Wayland) or xclip (X11) on Linux. The tool runs
## in the background; when it is missing, nothing happens.

const FILE: String = "user://clipboard.png"


## Whether the picture was handed to the system. Never in headless runs (tests).
static func put_image(picture: Image) -> bool:
	if picture == null or picture.is_empty() or DisplayServer.get_name() == "headless":
		return false
	var path: String = ProjectSettings.globalize_path(FILE)
	if picture.save_png(path) != OK:
		return false
	var command: PackedStringArray = command_for(OS.get_name(), path, not OS.get_environment("WAYLAND_DISPLAY").is_empty())
	if command.is_empty():
		return false
	return OS.create_process(command[0], command.slice(1)) > 0


## The program and its arguments that copy the PNG at `path` on `platform` (an
## OS.get_name() value), or nothing where there is no known way.
static func command_for(platform: String, path: String, wayland: bool) -> PackedStringArray:
	match platform:
		"macOS":
			return PackedStringArray(["osascript", "-e",
				"set the clipboard to (read (POSIX file \"%s\") as «class PNGf»)" % path])
		"Windows":
			return PackedStringArray(["powershell", "-NoProfile", "-STA", "-Command",
				"Add-Type -AssemblyName System.Windows.Forms; Add-Type -AssemblyName System.Drawing; "
				+ "[System.Windows.Forms.Clipboard]::SetImage([System.Drawing.Image]::FromFile('%s'))" % path])
		"Linux", "FreeBSD", "NetBSD", "OpenBSD", "BSD":
			if wayland:
				return PackedStringArray(["sh", "-c", "wl-copy --type image/png < \"$0\"", path])
			return PackedStringArray(["xclip", "-selection", "clipboard", "-t", "image/png", "-i", path])
	return PackedStringArray()
