# Desktop Notes for Omarchy

A desktop widget for notes and checklist items, built as an Omarchy shell plugin. It follows the active shell theme and supports English and Russian.

- Add and edit multiline notes and tasks.
- Check off tasks. Click an entry to copy it, double-click to edit, or right-click to remove it. The ⋯ menu offers the same actions. Brief status messages appear at the bottom of the widget.
- Changes are saved locally and automatically to `~/.local/state/omarchy/desktop-notes.json`.
- The widget appears in the upper-right corner of the first display, behind application windows.
- Toggle it with `omarchy-shell desktopNotes toggle`. Open a quick-entry window above applications with `omarchy-shell desktopNotes quick`. The default desktop hint shows Super + Alt + N and Super + Ctrl + Alt + N.
- In quick entry, choose a note or task. Ctrl + Enter saves a note; Escape closes the window and keeps the draft for the current shell session.

Add this line to `~/.config/hypr/bindings.lua` to set the shortcut, if it is free:

```lua
o.bind("SUPER + ALT + N", "Desktop notes", "omarchy-shell desktopNotes toggle")
o.bind("SUPER + CTRL + ALT + N", "Quick note", "omarchy-shell desktopNotes quick")
```

## Installation

Create the data file before enabling the plugin. These commands preserve an existing file:

```sh
mkdir -p ~/.local/state/omarchy
if [ ! -e ~/.local/state/omarchy/desktop-notes.json ]; then
  (umask 077; printf '[]\n' > ~/.local/state/omarchy/desktop-notes.json)
fi
omarchy plugin add https://github.com/PolyakovYan11/omarchy-desktop-notes.git --enable
```

If the plugin is already installed, use `omarchy plugin enable local.desktop-notes` to enable it. Disable it with `omarchy plugin disable local.desktop-notes`. Disabling or removing the plugin does not remove the data file.

The widget requires an Omarchy version with the Quickshell plugin system. It does not synchronize data between devices.

## License

MIT. See [LICENSE](LICENSE).
