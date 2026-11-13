import {
  HdsNavigationMenuItemOptions,
  HdsNavigationTitleBarOptions,
  ScrollEffectType as HdsScrollEffectType,
  hdsMaterial
} from '@kit.UIDesignKit';
import { ChatPageState } from '../models/ChatPageState';

export interface ChatNavigationTitleActions {
  openSidebar: () => void;
  newConversation: () => void;
}

function navigationMenus(actions: ChatNavigationTitleActions): HdsNavigationMenuItemOptions[] {
  return [
    {
      content: {
        label: '新建对话',
        icon: $r('sys.symbol.message_badge_plus'),
        action: () => actions.newConversation()
      }
    }
  ];
}

export function chatNavigationTitleOptions(state: ChatPageState,
  actions: ChatNavigationTitleActions): HdsNavigationTitleBarOptions {
  return {
    content: {
      title: { mainTitle: state.chatTitle },
      backIcon: {
        icon: $r('sys.symbol.line_3_horizontal'),
        label: '打开侧边栏',
        componentId: 'OpenSidebarButton',
        action: () => actions.openSidebar()
      },
      menu: { value: navigationMenus(actions), maxCount: 1 }
    },
    style: {
      scrollEffectOpts: {
        enableScrollEffect: true,
        scrollEffectType: HdsScrollEffectType.IMMERSIVE_GRADIENT_BLUR
      },
      originalStyle: {
        contentStyle: {
          titleStyle: { mainTitleColor: $r('sys.color.font_primary') },
          backIconStyle: { iconColor: $r('sys.color.icon_primary') },
          menuStyle: { iconColor: $r('sys.color.icon_primary') }
        }
      },
      scrollEffectStyle: {
        contentStyle: {
          titleStyle: { mainTitleColor: $r('sys.color.font_primary') },
          backIconStyle: { iconColor: $r('sys.color.icon_primary') },
          menuStyle: { iconColor: $r('sys.color.icon_primary') }
        }
      },
      systemMaterialEffect: {
        materialType: hdsMaterial.MaterialType.IMMERSIVE,
        materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
      }
    },
    // The backdrop reaches the status bar while controls and content avoid it.
    avoidLayoutSafeArea: true,
    enableComponentSafeArea: true
  };
}
