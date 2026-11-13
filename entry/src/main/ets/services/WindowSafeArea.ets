import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';

export interface WindowInsets {
  top: number;
  bottom: number;
  left: number;
  right: number;
}

/** Window APIs return px. Pages convert these insets using their own UIContext. */
export class WindowSafeArea {
  private mainWindow: window.Window | undefined;
  private readonly onAvoidAreaChange = (_event: window.AvoidAreaOptions): void => {
    this.refresh();
  };

  attach(mainWindow: window.Window): void {
    this.detach();
    this.mainWindow = mainWindow;
    mainWindow.on('avoidAreaChange', this.onAvoidAreaChange);
    this.refresh();
  }

  refresh(): void {
    const mainWindow = this.mainWindow;
    if (!mainWindow) {
      return;
    }
    try {
      const system = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const navigation = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const cutout = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
      const keyboard = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_KEYBOARD);
      // RESIZE already removes the fixed keyboard area, including the navigation
      // strip underneath it. Add no second bottom inset while that keyboard is up.
      const keyboardVisible = keyboard.bottomRect.height > 0;
      const insets: WindowInsets = {
        top: Math.max(system.topRect.height, navigation.topRect.height, cutout.topRect.height),
        bottom: keyboardVisible ? 0 :
          Math.max(system.bottomRect.height, navigation.bottomRect.height, cutout.bottomRect.height),
        left: Math.max(system.leftRect.width, navigation.leftRect.width, cutout.leftRect.width),
        right: Math.max(system.rightRect.width, navigation.rightRect.width, cutout.rightRect.width)
      };
      AppStorage.setOrCreate('windowSafeInsetsPx', insets);
    } catch (_) {
      hilog.warn(0x0000, 'DeepSeekLayout', 'Unable to refresh window avoid areas');
    }
  }

  detach(): void {
    if (this.mainWindow) {
      try {
        this.mainWindow.off('avoidAreaChange', this.onAvoidAreaChange);
      } catch (_) {
        // The window may already have been destroyed by the system.
      }
      this.mainWindow = undefined;
    }
  }
}
