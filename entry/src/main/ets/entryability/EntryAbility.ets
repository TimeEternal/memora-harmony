import { UIAbility, Want, AbilityConstant } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { IBestInit, IBestSetUIBaseStyle } from '@ibestservices/ibest-ui';

const DOMAIN = 0x0000;
const TAG = 'MemoraEntryAbility';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onCreate');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onWindowStageCreate');
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, 'Failed to load content: %{public}s', JSON.stringify(err));
        return;
      }
      IBestInit(windowStage, this.context);
      IBestSetUIBaseStyle({
        primary: '#141418',
        success: '#0D9488',
        warning: '#D97706',
        danger: '#F43F5E',
        primaryOpacity: '#1A141418',
        successOpacity: '#1A0D9488',
        warningOpacity: '#1AD97706',
        dangerOpacity: '#1AF43F5E',
      });
    });
  }
}
