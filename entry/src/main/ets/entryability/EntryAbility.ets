import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { AppearanceStore } from '../services/AppearanceStore';
import { WindowSafeArea } from '../services/WindowSafeArea';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  private readonly safeArea: WindowSafeArea = new WindowSafeArea();
  private initialPage: string = 'pages/Index';
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    const appearance: string = AppearanceStore.load(this.context);
    AppStorage.setOrCreate('chatAppearance', appearance);
    AppStorage.setOrCreate('chatIsDark', appearance === 'light' ? false : true);
    AppStorage.setOrCreate('chatHandPosture', 'auto');
    AppStorage.setOrCreate('chatReasoningAutoCollapse', true);
    if (want.parameters?.renderPreview === true) {
      this.initialPage = 'pages/ChatRenderPreview';
      const scenario = want.parameters?.renderScenario;
      AppStorage.setOrCreate('chatRenderScenario',
        scenario === 'normal' || scenario === 'low-frequency' || scenario === 'search' ? scenario : 'math');
    }
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onCreate');
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // Main window is created, set main page for this ability
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageCreate');

    this.configureWindow(windowStage);

    windowStage.loadContent(this.initialPage, (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'testTag', 'Succeeded in loading the content.');
      this.safeArea.refresh();
      this.applySavedAppearance();
    });
  }

  private applySavedAppearance(): void {
    const appearance: string = AppStorage.get('chatAppearance') as string ?? 'system';
    const mode: ConfigurationConstant.ColorMode = appearance === 'dark'
      ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK
      : appearance === 'light'
        ? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT
        : ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
    try {
      this.context.getApplicationContext().setColorMode(mode);
    } catch (_) {
      this.setThemeState(this.context.config.colorMode);
    }
  }

  private async configureWindow(windowStage: window.WindowStage): Promise<void> {
    try {
      const mainWindow: window.Window = windowStage.getMainWindowSync();
      mainWindow.setImmersiveModeEnabledState(true);
      this.safeArea.attach(mainWindow);
      await this.updateSystemBars(mainWindow, this.context.config.colorMode);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to configure window. Cause: %{public}s', JSON.stringify(err));
    }
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    this.setThemeState(newConfig.colorMode);
    try {
      const mainWindow: window.Window = this.context.windowStage.getMainWindowSync();
      this.updateSystemBars(mainWindow, newConfig.colorMode).catch(() => {
        // Configuration updates can race window teardown.
      });
    } catch (_) {
      // The window may not be available during early configuration updates.
    }
  }

  private async updateSystemBars(mainWindow: window.Window,
    colorMode: ConfigurationConstant.ColorMode | undefined): Promise<void> {
    this.setThemeState(colorMode);
    const isDark: boolean = AppStorage.get('chatIsDark') as boolean ?? true;
    try {
      await mainWindow.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        navigationBarColor: '#00000000',
        statusBarContentColor: isDark ? '#FFFFFF' : '#1B1D21',
        navigationBarContentColor: isDark ? '#FFFFFF' : '#1B1D21'
      });
    } catch (_) {
      // The window may be between lifecycle states.
    }
  }

  private setThemeState(colorMode: ConfigurationConstant.ColorMode | undefined): void {
    const appearance: string = AppStorage.get('chatAppearance') as string ?? 'system';
    const isDark: boolean = appearance === 'dark' ||
      (appearance !== 'light' && colorMode !== ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
    AppStorage.setOrCreate('chatIsDark', isDark);
  }

  onWindowStageDestroy(): void {
    this.safeArea.detach();
    // Main window is destroyed, release UI related resources
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    this.safeArea.refresh();
    // Ability has brought to foreground
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    // Ability has back to background
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
  }
}
