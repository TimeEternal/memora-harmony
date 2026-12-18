import { vibrator } from '@kit.SensorServiceKit';

/**
 * Facade over HarmonyOS @kit.SensorServiceKit vibrator for subtle flagship haptic feedback.
 * Gracefully no-ops on simulators or devices without linear motor support.
 */
export class HapticFeedback {
  static lightTap(): void {
    HapticFeedback.triggerPreset('haptic.effect.soft', 12);
  }

  static tabSwitch(): void {
    HapticFeedback.triggerPreset('haptic.clock.timer', 15);
  }

  static orbEngage(): void {
    HapticFeedback.triggerPreset('haptic.effect.sharp', 25);
  }

  private static triggerPreset(effectId: string, fallbackDurationMs: number): void {
    try {
      const effect: vibrator.VibratePreset = {
        type: 'preset',
        effectId,
        count: 1,
      };
      const attr: vibrator.VibrateAttribute = {
        usage: 'touch',
      };
      vibrator.startVibration(effect, attr).catch(() => {
        HapticFeedback.fallbackTimePulse(fallbackDurationMs);
      });
    } catch (_err) {
      HapticFeedback.fallbackTimePulse(fallbackDurationMs);
    }
  }

  private static fallbackTimePulse(durationMs: number): void {
    try {
      const effect: vibrator.VibrateTime = {
        type: 'time',
        duration: durationMs,
      };
      const attr: vibrator.VibrateAttribute = {
        usage: 'touch',
      };
      vibrator.startVibration(effect, attr).catch(() => {});
    } catch (_err) {
      // Silently ignore on devices without vibration support
    }
  }
}
