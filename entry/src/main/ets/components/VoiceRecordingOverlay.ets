@Component
export struct VoiceRecordingOverlay {
  @Prop preparing: boolean = false;
  @Prop cancelArmed: boolean = false;
  @Prop level: number = 0;
  @Prop safeBottom: number = 0;
  @State private phase: number = 0;
  @State private overlayWidth: number = 390;
  @State private overlayHeight: number = 844;
  private animationTimer: number = -1;
  private readonly bars: number[] = Array.from({ length: 45 }, (_value: number, index: number): number => index);

  aboutToAppear(): void {
    if (this.animationTimer !== -1) {
      return;
    }
    this.animationTimer = setInterval(() => {
      this.phase = (this.phase + 1) % 120;
    }, 100);
  }

  aboutToDisappear(): void {
    if (this.animationTimer !== -1) {
      clearInterval(this.animationTimer);
      this.animationTimer = -1;
    }
  }

  private barHeight(index: number): number {
    const envelope: number = Math.pow(1 - Math.abs(index - 22) / 23, 0.7);
    const motion: number = 0.35 + 0.65 * Math.abs(Math.sin(index * 0.59 - this.phase * 0.48));
    return 3 + Math.min(1, Math.max(0, this.level)) * envelope * motion * 22;
  }

  private barOpacity(index: number): number {
    const envelope: number = 1 - Math.pow(Math.abs(index - 22) / 23, 1.4);
    return (0.12 + 0.78 * envelope) * (0.86 + 0.14 * Math.sin(index * 0.22 - this.phase * 0.18));
  }

  private glowRadius(): number {
    // Keep the transparent edge inside the glow layer on narrow and wide screens.
    return Math.min(this.overlayWidth, this.overlayHeight * 0.46) * 0.9;
  }

  @Builder
  private blueGlow() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('44%')
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [
            ['#00101010', 0],
            ['#00101010', 0.12],
            ['#18225286', 0.35],
            ['#70285FA9', 0.65],
            ['#F02B63AA', 1]
          ]
        })
      Column()
        .width('100%')
        .height('46%')
        .radialGradient({
          center: ['32%', '104%'],
          radius: this.glowRadius(),
          colors: [
            ['#E52B70D8', 0],
            ['#C5206FE6', 0.38],
            ['#6B1D60D1', 0.64],
            ['#001B4A99', 1]
          ]
        })
    }
    .width('100%')
    .height('100%')
    .opacity(this.cancelArmed ? 0 : 1)
    .animation({ duration: 180, curve: Curve.EaseInOut })
  }

  @Builder
  private cancelGlow() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('44%')
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [
            ['#00101010', 0],
            ['#00101010', 0.12],
            ['#18692E42', 0.35],
            ['#706F3043', 0.65],
            ['#F077354B', 1]
          ]
        })
      Column()
        .width('100%')
        .height('46%')
        .radialGradient({
          center: ['32%', '104%'],
          radius: this.glowRadius(),
          colors: [
            ['#E5CE5975', 0],
            ['#C5B74664', 0.38],
            ['#6B933C58', 0.64],
            ['#00692E42', 1]
          ]
        })
    }
    .width('100%')
    .height('100%')
    .opacity(this.cancelArmed ? 1 : 0)
    .animation({ duration: 180, curve: Curve.EaseInOut })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      this.blueGlow()
      this.cancelGlow()
      Column() {
        Blank().layoutWeight(1)
        Text(this.cancelArmed ? '松手取消' : (this.preparing ? '正在准备麦克风…' : '松手发送，上滑取消'))
          .id('VoiceRecordingHint')
          .fontSize(14)
          .fontWeight(FontWeight.Regular)
          .fontColor(this.cancelArmed ? '#FFE1E8' : '#DEE8F8')
          .maxFontScale(1.3)
          .height(24)
          .animation({ duration: 180, curve: Curve.EaseInOut })
        Blank().height(43)
        Row() {
          ForEach(this.bars, (index: number) => {
            Column()
              .width(2)
              .height(this.barHeight(index))
              .borderRadius(2)
              .backgroundColor(this.cancelArmed ? '#FFE5EC' : '#DFEDFF')
              .opacity(this.barOpacity(index))
              .animation({ duration: 130, curve: Curve.EaseInOut })
          }, (index: number): string => `${index}`)
        }
        .width('66%')
        .height(26)
        .justifyContent(FlexAlign.SpaceBetween)
        .alignItems(VerticalAlign.Center)
        Blank().height(82 + this.safeBottom)
      }
      .width('100%')
      .height('100%')
    }
    .id('VoiceRecordingOverlay')
    .width('100%')
    .height('100%')
    .clip(true)
    .onAreaChange((_oldArea: Area, area: Area) => {
      this.overlayWidth = Number(area.width);
      this.overlayHeight = Number(area.height);
    })
    .hitTestBehavior(HitTestMode.Transparent)
    .transition(TransitionEffect.OPACITY.animation({ duration: 160, curve: Curve.EaseOut }))
  }
}
