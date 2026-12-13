import AppKit

extension TerminalController {
    /// Where `tileWindows` moved a window from and to.
    private final class TileFrames {
        let original: NSRect
        let tiled: NSRect

        /// The grid cell the window was moved to. Its frame is `tiled`,
        /// unless the window could not take the cell's frame exactly.
        let cell: NSRect

        init(original: NSRect, tiled: NSRect, cell: NSRect) {
            self.original = original
            self.tiled = tiled
            self.cell = cell
        }
    }

    /// The frames of the windows that `tileWindows` arranged, kept for every
    /// tab of a window because the selected tab can change after tiling.
    private static let savedTileFrames = NSMapTable<NSWindow, TileFrames>.weakToStrongObjects()

    /// Arranges the terminal windows on `screen` in a grid that fills its
    /// visible frame (the screen without the menu bar and Dock), with `gap`
    /// points between the windows and around the edges. This is the
    /// `tile_windows` keybind action.
    ///
    /// Each window goes to a cell near where it is (see `WindowGrid`), so
    /// windows that are already tiled stay where they are, and a window
    /// opened after one was closed takes the closed window's cell.
    ///
    /// `untileWindows(on:)` puts the windows back where they were before.
    /// Tiling again keeps that frame for windows that are still where the
    /// last tiling put them.
    static func tileWindows(on screen: NSScreen, gap: CGFloat) {
        let windows = tileableWindows(on: screen)
        guard !windows.isEmpty else { return }

        // A window still where it was tiled is in its cell, even one that
        // could not take the cell's frame exactly, so that it stays there.
        let saved = windows.map { tiledFrames(of: $0) }
        let current = zip(windows, saved).map { window, frames in frames?.cell ?? window.frame }

        let area = screen.visibleFrame
        let grid = WindowGrid(count: windows.count, size: area.size, gap: gap)
        let cells = grid.place(current, in: area, gap: gap)
        for (window, (frames, cell)) in zip(windows, zip(saved, cells)) {
            let original = frames?.original ?? window.frame
            window.setFrame(cell, display: true)

            // Other apps' windows may cover some of the grid.
            window.orderFront(nil)

            // The window may not take the frame exactly, such as when it is
            // smaller than the window's minimum size.
            let tiled = TileFrames(original: original, tiled: window.frame, cell: cell)
            for tab in window.tabbedWindows ?? [window] {
                savedTileFrames.setObject(tiled, forKey: tab)
            }
        }
    }

    /// Puts the terminal windows on `screen` that `tileWindows` arranged
    /// back where they were before. A window that was moved or resized
    /// since it was tiled stays where it is. This is the `untile_windows`
    /// keybind action.
    static func untileWindows(on screen: NSScreen) {
        for window in tileableWindows(on: screen) {
            if let frames = tiledFrames(of: window) {
                window.setFrame(frames.original, display: true)
            }
            for tab in window.tabbedWindows ?? [window] {
                savedTileFrames.removeObject(forKey: tab)
            }
        }
    }

    /// The terminal windows on `screen` that tiling arranges. Hidden,
    /// minimized, and fullscreen windows and windows on other Spaces are
    /// left alone. The tabs of a window share its frame, so a window with
    /// tabs is one window, its selected tab.
    private static func tileableWindows(on screen: NSScreen) -> [NSWindow] {
        all.compactMap { controller in
            guard let window = controller.window,
                  window.isVisible,
                  !window.isMiniaturized,
                  window.isOnActiveSpace,
                  window.screen?.displayID == screen.displayID,
                  !window.styleMask.contains(.fullScreen),
                  !(controller.fullscreenStyle?.isFullscreen ?? false) else { return nil }
            if let selected = window.tabGroup?.selectedWindow, selected !== window { return nil }
            return window
        }
    }

    /// The saved frames of `window` or of any of its tabs if it is still
    /// where the last tiling put it. A tab opened after tiling has none of
    /// its own.
    private static func tiledFrames(of window: NSWindow) -> TileFrames? {
        for tab in window.tabbedWindows ?? [window] {
            if let frames = savedTileFrames.object(forKey: tab) {
                return frames.tiled == window.frame ? frames : nil
            }
        }
        return nil
    }
}
