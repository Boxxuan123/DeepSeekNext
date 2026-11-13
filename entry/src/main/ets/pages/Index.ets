import { webview } from '@kit.ArkWeb';
import { KeyboardAvoidMode } from '@kit.ArkUI';
import { AttachmentMenuDialog } from '../components/AttachmentMenuDialog';
import { ChatPageLayout } from '../components/ChatPageLayout';
import { ChatTextSelection } from '../components/ChatTextSelection';
import { MathRenderHost } from '../components/MathRenderHost';
import { RenameConversationDialog } from '../components/RenameConversationDialog';
import { SearchSourcesSheet } from '../components/SearchSourcesSheet';
import { ChatPageController, ChatPageDialogs } from '../controllers/ChatPageController';
import { ChatPageState } from '../models/ChatPageState';
import { AttachmentPickerKind } from '../services/AttachmentPickerService';
import { MathRenderBridge, MathRenderService } from '../services/MathRenderService';
import { WindowInsets } from '../services/WindowSafeArea';

@Entry
@Component
struct Index {
  @StorageLink('windowSafeInsetsPx') private safeInsetsPx: WindowInsets = {
    top: 0,
    bottom: 0,
    left: 0,
    right: 0
  };
  @State private state: ChatPageState = new ChatPageState();
  private searchTransitionResetTimer: number = -1;
  private drawerResetTimer: number = -1;
  private hasShownPage: boolean = false;
  private controller: ChatPageController | undefined;
  private selectionController: TextController = new TextController();
  private mathOwner: number = MathRenderService.createOwner();
  private mathController: webview.WebviewController = new webview.WebviewController();
  private mathBridge: MathRenderBridge = new MathRenderBridge(this.mathOwner);
  private attachmentMenuController: CustomDialogController = new CustomDialogController({
    builder: AttachmentMenuDialog({
      onChoose: (kind: AttachmentPickerKind) => { this.page().attachments.pickAttachments(kind); }
    }),
    alignment: DialogAlignment.Center,
    autoCancel: true,
    customStyle: true
  });
  private renameController: CustomDialogController = new CustomDialogController({
    builder: RenameConversationDialog({
      title: this.state.renameTitle,
      onConfirm: (title: string) => { this.page().sidebar.renameConversation(this.state.renameId, title); }
    }),
    alignment: DialogAlignment.Center,
    autoCancel: true
  });

  private page(): ChatPageController {
    if (!this.controller) {
      const dialogs: ChatPageDialogs = {
        openAttachments: (): void => { this.attachmentMenuController.open(); },
        openRename: (): void => { this.renameController.open(); },
        close: () => {
          this.attachmentMenuController.close();
          this.renameController.close();
        }
      };
      this.controller = new ChatPageController(this.state, this.getUIContext(), dialogs);
    }
    return this.controller;
  }

  aboutToAppear(): void {
    this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
    this.page().workspace.restoreWorkspace();
  }

  onPageShow(): void {
    this.page().onPageShow();
    if (this.hasShownPage) {
      this.resetDrawerAfterRouteReturn();
    } else {
      this.hasShownPage = true;
    }
    if (this.state.searchTransitionActive) {
      if (this.searchTransitionResetTimer !== -1) {
        clearTimeout(this.searchTransitionResetTimer);
      }
      // Keep the flag through the reverse shared-element animation. The route
      // transition is already complete by the time this delayed reset runs.
      this.searchTransitionResetTimer = setTimeout(() => {
        this.searchTransitionResetTimer = -1;
        this.state.searchTransitionActive = false;
      }, 420);
    }
  }

  pageTransition(): void {
    if (this.state.searchTransitionActive) {
      PageTransitionEnter({ type: RouteType.None, duration: 0 });
      PageTransitionExit({ type: RouteType.None, duration: 0 });
    }
  }

  onPageHide(): void {
    this.page().onPageHide();
  }

  aboutToDisappear(): void {
    if (this.drawerResetTimer !== -1) {
      clearTimeout(this.drawerResetTimer);
      this.drawerResetTimer = -1;
    }
    MathRenderService.detach(this.mathOwner);
    this.page().aboutToDisappear();
  }

  private resetDrawerAfterRouteReturn(): void {
    if (this.drawerResetTimer !== -1) {
      clearTimeout(this.drawerResetTimer);
    }
    this.state.sidebarVisible = false;
    this.state.drawerMounted = false;
    this.drawerResetTimer = setTimeout(() => {
      this.drawerResetTimer = -1;
      if (this.state.pageVisible) {
        this.state.drawerMounted = true;
      }
    }, 64);
  }

  onBackPress(): boolean {
    return this.page().onBackPress();
  }

  @Builder
  private selectionSheet() {
    ChatTextSelection({ state: this.state, controller: this.selectionController });
  }

  @Builder
  private sourceSheet() {
    SearchSourcesSheet({
      sources: this.state.activeSources,
      selectedId: this.state.selectedSourceId,
      onOpenLink: (value: string) => this.page().messageActions.openSourceLink(value)
    });
  }

  build() {
    Stack() {
      MathRenderHost(this.mathController, this.mathBridge, () => {
        const context = this.getUIContext().getHostContext();
        if (context) {
          MathRenderService.attach(this.mathController, context.cacheDir, this.mathOwner);
        }
      });
      ChatPageLayout({ state: this.state, controller: this.page(), safeInsetsPx: this.safeInsetsPx });
      Column() {}
        .width(0)
        .height(0)
        .bindSheet($$this.state.selectionVisible, this.selectionSheet, {
          height: SheetSize.LARGE,
          dragBar: true,
          showClose: true,
          backgroundColor: $r('app.color.chat_surface'),
          title: { title: '选择文本' },
          onAppear: (): void => {
            this.selectionController.setTextSelection(0, this.state.selectionText.length, { menuPolicy: MenuPolicy.SHOW });
          }
        })
    }
    .height('100%')
    .width('100%')
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP])
    // Each drawer surface fills the immersive window and insets its own controls.
    // Native displacement and its scrim therefore cover the system-bar areas too.
    .backgroundColor($r('app.color.chat_background'))
    .bindSheet($$this.state.sourcesVisible, this.sourceSheet, {
      height: this.state.selectedSourceId.length > 0 ? '55%' : SheetSize.LARGE,
      dragBar: true,
      showClose: true,
      backgroundColor: $r('app.color.chat_surface'),
      title: { title: '搜索结果' }
    });
  }
}
