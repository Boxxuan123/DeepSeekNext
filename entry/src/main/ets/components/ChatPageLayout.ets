import { deviceInfo } from '@kit.BasicServicesKit';
import { HdsNavigation, HdsNavigationTitleMode } from '@kit.UIDesignKit';
import { ChatPageController } from '../controllers/ChatPageController';
import { ChatSource } from '../models/ChatMessage';
import { ChatPageState } from '../models/ChatPageState';
import { WindowInsets } from '../services/WindowSafeArea';
import { ChatComposer } from './ChatComposer';
import { ChatMessageList } from './ChatMessageList';
import { chatNavigationTitleOptions } from './ChatNavigationTitle';
import { ChatWelcome } from './ChatWelcome';
import { ConversationSidebar } from './ConversationSidebar';
import { VoiceRecordingOverlay } from './VoiceRecordingOverlay';

@Component
export struct ChatPageLayout {
  @ObjectLink state: ChatPageState;
  @Prop safeInsetsPx: WindowInsets = { top: 0, bottom: 0, left: 0, right: 0 };
  controller: ChatPageController | undefined = undefined;

  private page(): ChatPageController {
    return this.controller as ChatPageController;
  }

  private safePadding(): Padding {
    const uiContext = this.getUIContext();
    return {
      top: uiContext.px2vp(this.safeInsetsPx.top),
      bottom: uiContext.px2vp(this.safeInsetsPx.bottom),
      left: uiContext.px2vp(this.safeInsetsPx.left),
      right: uiContext.px2vp(this.safeInsetsPx.right)
    };
  }

  @Builder
  private sidebar() {
    Column() {
      ConversationSidebar({
        conversations: this.page().sidebar.sidebarConversations(),
        selectedId: this.state.remoteSelectedId || this.state.currentId,
        accountLabel: this.state.accountLabel,
        avatarUrl: this.state.accountAvatarUrl,
        loggedIn: this.state.loggedIn,
        loading: this.state.sidebarLoading,
        errorText: this.state.sidebarErrorText,
        hasMore: this.state.sidebarHasMore,
        loadingMore: this.state.sidebarLoadingMore,
        actionBusy: this.state.sidebarMutationBusy,
        onSelect: (id: string) => this.page().conversation.selectConversation(id),
        onNewConversation: () => this.page().conversation.newConversation(),
        onOpenAccount: () => this.page().openAccount(),
        onOpenSearch: () => this.page().openConversationSearch(),
        onDeleteConversation: (id: string) => this.page().sidebar.deleteConversation(id),
        onRenameConversation: (id: string) => this.page().sidebar.showRenameConversation(id),
        onPinConversation: (id: string, pinned: boolean) => this.page().sidebar.pinConversations([id], pinned),
        onDeleteRemoteConversation: (id: string) => this.page().sidebar.confirmDeleteConversations([id]),
        onPinSelected: (ids: string[]) => this.page().sidebar.pinConversations(ids, true),
        onDeleteSelected: (ids: string[]) => this.page().sidebar.confirmDeleteConversations(ids),
        onRefresh: () => this.page().sidebar.loadSidebarData(true),
        onLoadMore: () => this.page().sidebar.loadSidebarData(false)
      });
    }
    .width('100%')
    .height('100%')
    .padding(this.safePadding())
    .backgroundColor($r('app.color.chat_sidebar_background'));
  }

  @Builder
  private home() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        this.chatNavigation();
      }
      .width('100%')
      .height('100%')
      .padding({
        left: this.getUIContext().px2vp(this.safeInsetsPx.left),
        right: this.getUIContext().px2vp(this.safeInsetsPx.right),
        bottom: this.getUIContext().px2vp(this.safeInsetsPx.bottom),
      })
      if (this.state.remoteSelectedId.length > 0 && this.safeInsetsPx.bottom > 0) {
        Text('内容由 AI 生成，仅供参考')
          .fontSize(11)
          .fontColor($r('app.color.chat_text_tertiary'))
          .textAlign(TextAlign.Center)
          .width('100%')
          .height(this.getUIContext().px2vp(this.safeInsetsPx.bottom))
          .padding({ bottom: 9 })
          .hitTestBehavior(HitTestMode.None);
      }
      if (this.state.voiceListening) {
        VoiceRecordingOverlay({
          preparing: this.state.voicePreparing,
          cancelArmed: this.state.voiceCancelArmed,
          level: this.state.voiceLevel,
          safeBottom: this.getUIContext().px2vp(this.safeInsetsPx.bottom)
        });
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.chat_background'));
  }

  @Builder
  private chatNavigation() {
    HdsNavigation() {
      Column() {
        if (this.state.remoteSelectedId.length > 0 || this.state.messages.length > 0) {
          ChatMessageList({
            state: this.state,
            scroll: this.page().scroll,
            onReload: () => this.page().conversation.loadConversation(this.state.remoteSelectedId),
            onOpenLink: (value: string) => this.page().messageActions.openSourceLink(value),
            onOpenSources: (sources: ChatSource[], selectedId: string) =>
              this.page().messageActions.openSources(sources, selectedId),
            onEdit: (text: string) => this.page().messageActions.editMessageText(text),
            onSelect: (text: string) => this.page().messageActions.selectMessageText(text),
            onShare: (text: string) => this.page().messageActions.shareMessageText(text),
            onAction: (action: string, messageId: string, text: string) =>
              this.page().messageActions.handle(action, messageId, text)
          });
        } else {
          ChatWelcome();
        }

        ChatComposer({
          state: this.state,
          sending: this.state.activeCompletionId.length > 0,
          voiceMode: this.state.voiceMode,
          voiceListening: this.state.voiceListening,
          busy: this.state.chatLoading || this.state.sidebarMutationBusy,
          attachments: this.state.pendingAttachments,
          attachmentsBusy: this.page().attachments.attachmentsBusy(),
          onDraftChange: () => this.page().workspace.scheduleSave(),
          onSend: () => this.page().conversation.sendMessage(),
          onStop: () => this.page().conversation.stopCompletion(),
          onVoice: () => this.page().voice.toggleVoiceMode(),
          onVoiceTouch: (event: TouchEvent) => this.page().voice.handleVoiceTouch(event),
          onDraftTouch: (event: TouchEvent) => this.page().voice.handleDraftTouch(event),
          onPickAttachment: () => this.page().attachments.showAttachmentMenu(),
          onRemoveAttachment: (id: string) => this.page().attachments.removeAttachment(id),
          onRetryAttachment: (id: string) => this.page().attachments.retryAttachment(id)
        });
      }
      .width('100%')
      .height('100%');
    }
    .mode(NavigationMode.Stack)
    .titleMode(HdsNavigationTitleMode.MINI)
    .hideBackButton(false)
    .hideToolBar(true)
    .titleBar(chatNavigationTitleOptions(this.state, {
      openSidebar: () => this.page().setSidebarVisible(true),
      newConversation: () => this.page().conversation.newConversation()
    }))
    .bindToScrollable([this.page().scroll.scroller])
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
    .backgroundColor($r('app.color.chat_background'))
    .width('100%')
    .height('100%');
  }

  @Builder
  private legacyDrawer() {
    SideBarContainer(SideBarContainerType.Overlay) {
      this.sidebar();
      this.home();
    }
    .showSideBar($$this.state.sidebarVisible)
    .showControlButton(false)
    .sideBarWidth('80%')
    .minSideBarWidth('80%')
    .maxSideBarWidth('80%')
    .divider({ strokeWidth: 0 })
    .onChange((visible: boolean) => {
      this.state.sidebarVisible = visible;
      this.getUIContext().getFocusController().clearFocus();
    })
    .parallelGesture(PanGesture({ direction: PanDirection.Horizontal, distance: 40 })
      .onActionEnd((event: GestureEvent) => {
        if (event.offsetX > 80) {
          this.page().setSidebarVisible(true);
        } else if (event.offsetX < -80) {
          this.page().setSidebarVisible(false);
        }
      }))
    .height('100%')
    .width('100%');
  }

  @Builder
  private modernDrawer() {
    if (deviceInfo.apiAvailable('26.0.0')) {
      SideBarContainer(SideBarContainerType.DISPLACE) {
        this.sidebar();
        this.home();
      }
      .showSideBar($$this.state.sidebarVisible)
      .showSideBarWithGesture(true)
      .showControlButton(false)
      .sideBarWidth('80%')
      .minSideBarWidth('80%')
      .maxSideBarWidth('80%')
      .divider({ strokeWidth: 0 })
      .onChange((visible: boolean) => {
        this.state.sidebarVisible = visible;
        this.getUIContext().getFocusController().clearFocus();
      })
      .height('100%')
      .width('100%');
    } else {
      this.legacyDrawer();
    }
  }

  build() {
    if (this.state.drawerMounted) {
      if (deviceInfo.sdkApiVersion >= 26) {
        this.modernDrawer();
      } else {
        this.legacyDrawer();
      }
    }
  }
}
