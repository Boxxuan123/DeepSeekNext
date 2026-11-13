import { bundleManager, common, ConfigurationConstant } from '@kit.AbilityKit';
import { uiMaterial } from '@kit.ArkUI';
import {
  HdsNavigation,
  HdsNavigationTitleBarOptions,
  HdsNavigationTitleMode,
  ScrollEffectType as HdsScrollEffectType,
  hdsMaterial
} from '@kit.UIDesignKit';
import { AppearanceStore, ChatAppearance } from '../services/AppearanceStore';
import { WindowInsets } from '../services/WindowSafeArea';

interface SettingRow {
  id: string;
  icon: Resource;
  title: string;
  detail?: string;
}

const APP_ROWS: SettingRow[] = [
  { id: 'appearance', icon: $r('sys.symbol.moon_z'), title: '外观' },
  { id: 'handPosture', icon: $r('sys.symbol.person'), title: '智感握姿' },
  { id: 'autoCollapse', icon: $r('sys.symbol.star'), title: '思考内容自动折叠' }
];
const ABOUT_ROWS: SettingRow[] = [
  { id: 'about', icon: $r('sys.symbol.info_circle'), title: '关于' }
];
@Entry
@Component
struct SettingsPage {
  @StorageLink('windowSafeInsetsPx') private safeInsetsPx: WindowInsets = {
    top: 0, bottom: 0, left: 0, right: 0
  };
  @StorageLink('chatAppearance') private appearance: string = 'system';
  @StorageLink('chatHandPosture') private handPosture: string = 'auto';
  @StorageLink('chatReasoningAutoCollapse') private reasoningAutoCollapse: boolean = true;
  @State private appVersion: string = '';
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.loadVersion();
  }

  private async loadVersion(): Promise<void> {
    try {
      const info: bundleManager.BundleInfo = await bundleManager.getBundleInfoForSelf(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
      this.appVersion = info.versionName;
    } catch (_) {
      this.appVersion = '';
    }
  }

  private titleOptions(): HdsNavigationTitleBarOptions {
    return {
      content: {
        title: { mainTitle: '设置' },
        backIcon: {
          icon: $r('sys.symbol.chevron_left'), label: '返回', componentId: 'SettingsBackButton',
          action: () => this.getUIContext().getRouter().back()
        }
      },
      avoidLayoutSafeArea: true,
      enableComponentSafeArea: true,
      style: {
        scrollEffectOpts: {
          enableScrollEffect: true,
          scrollEffectType: HdsScrollEffectType.IMMERSIVE_GRADIENT_BLUR
        },
        originalStyle: {
          contentStyle: {
            backIconStyle: { iconColor: $r('sys.color.icon_primary') }
          }
        },
        scrollEffectStyle: {
          contentStyle: {
            backIconStyle: { iconColor: $r('sys.color.icon_primary') }
          }
        },
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.IMMERSIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        }
      }
    };
  }

  private detail(row: SettingRow): string {
    if (row.id === 'about') {
      return this.appVersion;
    }
    if (row.id === 'appearance') {
      if (this.appearance === 'dark') {
        return '深色';
      }
      if (this.appearance === 'light') {
        return '浅色';
      }
      return '系统';
    }
    if (row.id === 'handPosture') {
      if (this.handPosture === 'left') {
        return '左手';
      }
      if (this.handPosture === 'right') {
        return '右手';
      }
      return '开';
    }
    return row.detail ?? '';
  }

  private toast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message, duration: 1800 });
    } catch (_) {
      // The page may have left before the toast appeared.
    }
  }

  private setAppearance(value: string): void {
    this.appearance = value;
    const appearance: ChatAppearance = value === 'dark' || value === 'light' ? value : 'system';
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      AppearanceStore.save(context, appearance);
      const systemIsDark: boolean = context.config.colorMode !== ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
      AppStorage.setOrCreate('chatIsDark',
        appearance === 'dark' ? true : appearance === 'light' ? false : systemIsDark);
      const mode: ConfigurationConstant.ColorMode = appearance === 'dark'
        ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK
        : appearance === 'light'
          ? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT
          : ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
      context.getApplicationContext().setColorMode(mode);
    } catch (_) {
      this.toast('外观将在下次打开页面时生效');
    }
  }

  private setHandPosture(value: string): void {
    this.handPosture = value;
  }

  private menuOptions(): MenuOptions {
    return {
      placement: Placement.BottomRight,
      enableArrow: false,
      borderRadius: 18,
      backgroundColor: Color.Transparent,
      backgroundBlurStyle: BlurStyle.COMPONENT_ULTRA_THICK,
      systemMaterial: new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.THIN,
        interactive: true,
        lightEffect: { color: $r('app.color.chat_on_accent') }
      })
    };
  }

  private appearanceMenu(): MenuElement[] {
    return [
      { value: '系统', action: (): void => this.setAppearance('system') },
      { value: '深色', action: (): void => this.setAppearance('dark') },
      { value: '浅色', action: (): void => this.setAppearance('light') }
    ];
  }

  private handPostureMenu(): MenuElement[] {
    return [
      { value: '开', action: (): void => this.setHandPosture('auto') },
      { value: '左手', action: (): void => this.setHandPosture('left') },
      { value: '右手', action: (): void => this.setHandPosture('right') }
    ];
  }

  private rowColor(row: SettingRow): ResourceColor {
    return $r('app.color.chat_text_primary');
  }

  @Builder
  private sectionHeader(title: string, first: boolean = false) {
    ListItem() {
      Column() {
        Text(title)
          .fontSize(13)
          .fontColor($r('app.color.chat_text_tertiary'))
          .height(16)
          .width('100%')
      }
      .justifyContent(FlexAlign.End)
      .height(first ? 21 : 49)
      .width('100%')
      .padding({ left: 27, bottom: 5 })
    }
  }

  @Builder
  private rowContent(row: SettingRow) {
    Row({ space: 12 }) {
      SymbolGlyph(row.icon).fontSize(18).fontColor([this.rowColor(row)]).width(20)
      Text(row.title).fontSize(16).fontColor(this.rowColor(row))
      Blank()
      if (row.id === 'autoCollapse') {
        Toggle({ type: ToggleType.Switch, isOn: this.reasoningAutoCollapse })
          .selectedColor($r('app.color.chat_accent'))
          .switchPointColor(Color.White)
          .onChange((value: boolean): void => {
            this.reasoningAutoCollapse = value;
          })
          .accessibilityText('思考内容自动折叠')
      } else {
        if (this.detail(row).length > 0) {
          Text(this.detail(row))
            .fontSize(15)
            .fontColor($r('app.color.chat_text_tertiary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: '55%' })
        }
        if (row.id !== 'about') {
          SymbolGlyph(row.id === 'appearance' || row.id === 'handPosture'
            ? $r('sys.symbol.chevron_down') : $r('sys.symbol.chevron_right')).fontSize(14)
            .fontColor([row.id === 'logout' ? $r('app.color.chat_danger') : $r('app.color.chat_text_tertiary')])
        }
      }
    }
    .width('100%')
    .padding({ left: 16, right: 14 })
  }

  @Builder
  private settingsButton(row: SettingRow) {
    if (row.id === 'autoCollapse' || row.id === 'about') {
      Row() {
        this.rowContent(row)
      }
      .id(`Setting-${row.id}`)
      .width('100%')
      .height(45)
      .accessibilityText(row.id === 'autoCollapse'
        ? `${row.title}，${this.reasoningAutoCollapse ? '开' : '关'}`
        : `${row.title}，${this.detail(row)}`)
    } else if (row.id === 'appearance') {
      Button({ type: ButtonType.Normal }) {
        this.rowContent(row)
      }
      .bindMenu(this.appearanceMenu(), this.menuOptions())
      .id(`Setting-${row.id}`)
      .width('100%')
      .height(45)
      .padding(0)
      .borderRadius(0)
      .backgroundColor(Color.Transparent)
      .accessibilityText(`${row.title}，${this.detail(row)}`)
    } else if (row.id === 'handPosture') {
      Button({ type: ButtonType.Normal }) {
        this.rowContent(row)
      }
      .bindMenu(this.handPostureMenu(), this.menuOptions())
      .id(`Setting-${row.id}`)
      .width('100%')
      .height(45)
      .padding(0)
      .borderRadius(0)
      .backgroundColor(Color.Transparent)
      .accessibilityText(`${row.title}，${this.detail(row)}`)
    } else {
      Button({ type: ButtonType.Normal }) {
        this.rowContent(row)
      }
      .id(`Setting-${row.id}`)
      .width('100%')
      .height(45)
      .padding(0)
      .borderRadius(0)
      .backgroundColor(Color.Transparent)
      .accessibilityText(this.detail(row) ? `${row.title}，${this.detail(row)}` : row.title)
    }
  }

  @Builder
  private settingsGroup(rows: SettingRow[]) {
    ListItemGroup({ style: ListItemGroupStyle.CARD }) {
      ForEach(rows, (row: SettingRow) => {
        ListItem() {
          this.settingsButton(row)
        }
      }, (row: SettingRow): string => row.id)
    }
    .width('100%')
    .padding(0)
    .borderRadius(15)
    .backgroundColor($r('app.color.chat_surface'))
    .clip(true)
  }

  build() {
    HdsNavigation() {
      List({ scroller: this.scroller, space: 0 }) {
        this.sectionHeader('应用', true)
        this.settingsGroup(APP_ROWS)
        this.sectionHeader('关于')
        this.settingsGroup(ABOUT_ROWS)
        ListItem() { Row().height(33.5) }
      }
      .id('SettingsList')
      .width('100%')
      .height('100%')
      .padding({ left: 3, right: 3 })
      .contentEndOffset(24 + this.getUIContext().px2vp(this.safeInsetsPx.bottom))
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .mode(NavigationMode.Stack)
    .titleMode(HdsNavigationTitleMode.MINI)
    .hideToolBar(true)
    .titleBar(this.titleOptions())
    .bindToScrollable([this.scroller])
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP])
    .backgroundColor($r('app.color.chat_settings_background'))
    .width('100%')
    .height('100%');
  }
}
