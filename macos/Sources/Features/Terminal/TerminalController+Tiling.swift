import AppKit

extension TerminalController {
    /// Where `tileWindows` moved a window from and to.
    private final class TileFrames {
        let original: NSRect
        let tiled: NSRect

        init(original: NSRect, tiled: NSRect) {
            self.original = original
            self.tiled = tiled
        }
    }

    /// The frames of the windows that `tileWindows` arranged, kept for every
    /// tab of a window because the selected tab can change after tiling.
    private static let savedTileFrames = NSMapTable<NSWindow, TileFrames>.weakToStrongObjects()

    /// Arranges the terminal windows on `screen` in a grid that fills its
    /// visible frame (the screen without the menu bar and Dock), with `gap`
    /// points between the windows and around the edges. See `WindowGrid` for
    /// how the grid is chosen. This is the `tile_windows` keybind action.
    ///
    /// If every window is still where the last tiling put it, this puts the
    /// windows back where they were before instead, so the action toggles.
    /// Moving or resizing a window, or opening a new one, makes the next
    /// call tile again, and windows that were still tiled keep where they
    /// were before the first tiling.
    ///
    /// Hidden, minimized, and fullscreen windows and windows on other Spaces
    /// are left alone. The tabs of a window share its frame, so a window with
    /// tabs is one window in the grid.
    static func tileWindows(on screen: NSScreen, gap: CGFloat) {
        let windows: [NSWindow] = all.compactMap { controller in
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
        guard !windows.isEmpty else { return }

        // The saved frames of each window that is still where it was tiled.
        let tiled: [TileFrames?] = windows.map { window in
            guard let frames = tileFrames(of: window), frames.tiled == window.frame else { return nil }
            return frames
        }

        let restore = tiled.compactMap { $0 }
        if restore.count == windows.count {
            for (window, frames) in zip(windows, restore) {
                window.setFrame(frames.original, display: true)
                for tab in window.tabbedWindows ?? [window] {
                    savedTileFrames.removeObject(forKey: tab)
                }
            }
            return
        }

        let area = screen.visibleFrame
        let grid = WindowGrid(count: windows.count, size: area.size, gap: gap)
        let originals = zip(windows, tiled).map { window, frames in
            (window: window, original: frames?.original ?? window.frame)
        }
        let ordered = grid.order(originals, by: { $0.window.frame })
        for ((window, original), frame) in zip(ordered, grid.frames(in: area, gap: gap)) {
            window.setFrame(frame, display: true)

            // Other apps' windows may cover some of the grid.
            window.orderFront(nil)

            // The window may not take the frame exactly, such as when it is
            // smaller than the window's minimum size.
            let frames = TileFrames(original: original, tiled: window.frame)
            for tab in window.tabbedWindows ?? [window] {
                savedTileFrames.setObject(frames, forKey: tab)
            }
        }
    }

    /// The saved frames of `window` or of any of its tabs. A tab opened after
    /// tiling has none of its own.
    private static func tileFrames(of window: NSWindow) -> TileFrames? {
        for tab in window.tabbedWindows ?? [window] {
            if let frames = savedTileFrames.object(forKey: tab) { return frames }
        }
        return nil
    }
}
