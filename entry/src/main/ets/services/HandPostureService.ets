import { motion } from '@kit.MultimodalAwarenessKit';

export type HandPosture = 'left' | 'right';

type HandPostureListener = (hand: HandPosture) => void;

/**
 * Bridges HarmonyOS hand-awareness events to the small set of positions used
 * by the chat UI. Devices without this capability simply keep the right-side
 * fallback, so the chat remains usable on older hardware.
 */
export class HandPostureService {
  private listener: ((status: motion.HoldingHandStatus) => void) | undefined;
  private callback: HandPostureListener | undefined;

  start(onChanged: HandPostureListener): HandPosture {
    this.stop();
    this.callback = onChanged;
    const initial: HandPosture = this.readInitialHand();
    this.listener = (status: motion.HoldingHandStatus): void => {
      const hand: HandPosture | undefined = HandPostureService.handForStatus(status);
      if (hand !== undefined) {
        this.callback?.(hand);
      }
    };
    try {
      motion.on('holdingHandChanged', this.listener);
    } catch (_) {
      // API 801 (unsupported device) and permission failures use the fallback.
      this.listener = undefined;
    }
    return initial;
  }

  stop(): void {
    if (this.listener !== undefined) {
      try {
        motion.off('holdingHandChanged', this.listener);
      } catch (_) {
        // The motion service may already have been reclaimed with the page.
      }
      this.listener = undefined;
    }
    this.callback = undefined;
  }

  private readInitialHand(): HandPosture {
    try {
      const status: motion.OperatingHandStatus = motion.getRecentOperatingHandStatus();
      if (status === motion.OperatingHandStatus.LEFT_HAND_OPERATED) {
        return 'left';
      }
    } catch (_) {
      // Keep the deterministic right-side fallback.
    }
    return 'right';
  }

  private static handForStatus(status: motion.HoldingHandStatus): HandPosture | undefined {
    if (status === motion.HoldingHandStatus.LEFT_HAND_HELD) {
      return 'left';
    }
    if (status === motion.HoldingHandStatus.RIGHT_HAND_HELD) {
      return 'right';
    }
    return undefined;
  }
}
