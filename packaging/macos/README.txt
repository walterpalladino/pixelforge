PixelForge for macOS (Apple silicon and Intel)
==============================================

Move PixelForge.app to your Applications folder (or anywhere you like).

The app is not signed with an Apple Developer ID or notarized yet, so macOS
refuses to open it the first time ("PixelForge.app cannot be opened" or "Apple
could not verify..."). To allow it once:

  1. Double-click PixelForge.app and close the warning (do not move it to the Bin).
  2. Open System Settings > Privacy & Security.
  3. Near the bottom, next to "PixelForge.app was blocked", click "Open Anyway",
     and confirm with your password.

macOS remembers the choice; afterwards it opens like any other app.

Or, in Terminal, remove the download's quarantine mark (adjust the path):

    xattr -dr com.apple.quarantine /Applications/PixelForge.app

PixelForge keeps its settings, recent files and autosaves in
~/Library/Application Support/Godot/app_userdata/PixelForge.
