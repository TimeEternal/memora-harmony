import { abilityAccessCtrl, common, Permissions, Want } from '@kit.AbilityKit';
import { authentication } from '@kit.AccountKit';
import { util } from '@kit.ArkTS';
import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { fileIo } from '@kit.CoreFileKit';
import { speechRecognizer } from '@kit.CoreSpeechKit';
import { textRecognition } from '@kit.CoreVisionKit';
import { image } from '@kit.ImageKit';
import { geoLocationManager } from '@kit.LocationKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { http } from '@kit.NetworkKit';
import { pushService } from '@kit.PushKit';
import { call } from '@kit.TelephonyKit';

export interface PickedPhotoResult {
  sandboxPath: string;
  fileUri: string;
  byteSize: number;
  ocrText: string;
}

export interface GpsSnapshot {
  latitude: number;
  longitude: number;
}

/**
 * Unified HarmonyOS NEXT Native Kit Bridge:
 * - PhotoViewPicker + FileIO persistent sandbox copy
 * - Core Vision Kit offline OCR
 * - Core Speech Kit real-time microphone ASR (recognitionMode: 0, Siri-style press-and-hold)
 * - Account Kit Huawei ID sign-in
 * - Location Kit GPS + Petal Maps / AMap native navigation
 * - TelephonyKit dialer + Pasteboard clipboard
 * - Push Kit device token + AWS S3 presigned PUT upload
 */
export class NativeKitsService {
  private static asrEngine: speechRecognizer.SpeechRecognitionEngine | undefined = undefined;
  private static activeAsrSessionId: string = '';
  private static isAsrActive: boolean = false;

  static async requestPermissions(
    context: common.UIAbilityContext,
    permissions: Permissions[]
  ): Promise<boolean> {
    try {
      const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      const res = await atManager.requestPermissionsFromUser(context, permissions);
      for (let i: number = 0; i < res.authResults.length; i++) {
        if (res.authResults[i] !== 0) {
          return false;
        }
      }
      return true;
    } catch (_err) {
      return false;
    }
  }

  /**
   * 1. Pick screenshot via system PhotoViewPicker, copy to app sandbox, run offline OCR.
   */
  static async pickScreenshotAndRunOcr(
    context: common.UIAbilityContext
  ): Promise<PickedPhotoResult | null> {
    const options: photoAccessHelper.PhotoSelectOptions = new photoAccessHelper.PhotoSelectOptions();
    options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
    options.maxSelectNumber = 1;

    const picker: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker();
    const result: photoAccessHelper.PhotoSelectResult = await picker.select(options);
    if (!result.photoUris || result.photoUris.length === 0) {
      return null;
    }

    const srcUri: string = result.photoUris[0];
    const dirPath: string = `${context.filesDir}/memories`;
    if (!fileIo.accessSync(dirPath)) {
      fileIo.mkdirSync(dirPath, true);
    }

    const destPath: string = `${dirPath}/mem_${Date.now()}.jpg`;
    const srcFile: fileIo.File = fileIo.openSync(srcUri, fileIo.OpenMode.READ_ONLY);
    const destFile: fileIo.File = fileIo.openSync(
      destPath,
      fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC
    );
    try {
      fileIo.copyFileSync(srcFile.fd, destFile.fd);
    } finally {
      fileIo.closeSync(srcFile);
      fileIo.closeSync(destFile);
    }

    const stat: fileIo.Stat = fileIo.statSync(destPath);
    const ocrText: string = await NativeKitsService.runOnDeviceOcr(destPath);

    return {
      sandboxPath: destPath,
      fileUri: `file://${destPath}`,
      byteSize: stat.size,
      ocrText,
    };
  }

  /**
   * 2. Offline OCR via @kit.CoreVisionKit.
   */
  static async runOnDeviceOcr(localFilePath: string): Promise<string> {
    let pixelMap: image.PixelMap | undefined = undefined;
    let imageSource: image.ImageSource | undefined = undefined;
    let file: fileIo.File | undefined = undefined;
    try {
      file = fileIo.openSync(localFilePath, fileIo.OpenMode.READ_ONLY);
      imageSource = image.createImageSource(file.fd);
      pixelMap = imageSource.createPixelMapSync({
        desiredPixelFormat: image.PixelMapFormat.RGBA_8888,
      });
      const visionInfo: textRecognition.VisionInfo = { pixelMap };
      const ocrRes: textRecognition.TextRecognitionResult =
        await textRecognition.recognizeText(visionInfo);
      return ocrRes.value ? ocrRes.value.trim() : '';
    } catch (_err) {
      return '';
    } finally {
      if (pixelMap !== undefined) {
        pixelMap.release();
      }
      if (imageSource !== undefined) {
        imageSource.release();
      }
      if (file !== undefined) {
        fileIo.closeSync(file);
      }
    }
  }

  /**
   * 3. Siri-style Press-and-Hold Real Microphone ASR via @kit.CoreSpeechKit (recognitionMode: 0).
   */
  static async startPressHoldVoice(
    context: common.UIAbilityContext,
    onPartialText: (text: string) => void,
    onFinalText: (text: string) => void,
    onError: (msg: string) => void
  ): Promise<boolean> {
    const granted: boolean = await NativeKitsService.requestPermissions(context, [
      'ohos.permission.MICROPHONE',
    ]);
    if (!granted) {
      onError('请在弹窗中允许麦克风权限后再按住说话');
      return false;
    }

    // Release any previous busy engine cleanly
    NativeKitsService.shutdownVoiceEngine();

    try {
      const initExtra: Record<string, Object> = {
        'locate': 'CN',
        'recognizerMode': 'short',
      };
      const initParams: speechRecognizer.CreateEngineParams = {
        language: 'zh-CN',
        online: 1,
        extraParams: initExtra,
      };
      const engine: speechRecognizer.SpeechRecognitionEngine =
        await speechRecognizer.createEngine(initParams);
      NativeKitsService.asrEngine = engine;
      NativeKitsService.activeAsrSessionId = `memora_${Date.now()}`;
      NativeKitsService.isAsrActive = true;

      let latestResult: string = '';

      const listener: speechRecognizer.RecognitionListener = {
        onStart(_sessionId: string, _eventMessage: string): void {},
        onEvent(_sessionId: string, _eventCode: number, _eventMessage: string): void {},
        onResult(_sessionId: string, result: speechRecognizer.SpeechRecognitionResult): void {
          const txt: string = result.result ? result.result.trim() : '';
          if (txt.length > 0) {
            latestResult = txt;
            onPartialText(txt);
          }
          if (result.isLast) {
            NativeKitsService.isAsrActive = false;
            onFinalText(latestResult);
          }
        },
        onComplete(_sessionId: string, _eventMessage: string): void {
          NativeKitsService.isAsrActive = false;
          onFinalText(latestResult);
        },
        onError(_sessionId: string, errorCode: number, errorMessage: string): void {
          NativeKitsService.isAsrActive = false;
          if (latestResult.length > 0) {
            onFinalText(latestResult);
          } else {
            onError(`语音识别失败 (${errorCode}): ${errorMessage}`);
          }
        },
      };
      engine.setListener(listener);

      // CRITICAL: recognitionMode: 0 instructs CoreSpeechKit to capture microphone audio directly
      const startExtra: Record<string, Object> = {
        'recognitionMode': 0,
        'vadBegin': 5000,
        'vadEnd': 2500,
        'maxAudioDuration': 30000,
      };
      const startParams: speechRecognizer.StartParams = {
        sessionId: NativeKitsService.activeAsrSessionId,
        audioInfo: {
          audioType: 'pcm',
          sampleRate: 16000,
          soundChannel: 1,
          sampleBit: 16,
        },
        extraParams: startExtra,
      };
      engine.startListening(startParams);
      return true;
    } catch (error) {
      NativeKitsService.isAsrActive = false;
      const err: BusinessError = error as BusinessError;
      onError(`端侧语音引擎不可用 (${err.code})`);
      return false;
    }
  }

  static finishPressHoldVoice(): void {
    try {
      if (NativeKitsService.asrEngine !== undefined && NativeKitsService.activeAsrSessionId.length > 0) {
        NativeKitsService.asrEngine.finish(NativeKitsService.activeAsrSessionId);
      }
    } catch (_err) {
      // Ignore finish errors
    } finally {
      NativeKitsService.isAsrActive = false;
    }
  }

  static shutdownVoiceEngine(): void {
    try {
      if (NativeKitsService.asrEngine !== undefined) {
        if (NativeKitsService.isAsrActive && NativeKitsService.activeAsrSessionId.length > 0) {
          NativeKitsService.asrEngine.cancel(NativeKitsService.activeAsrSessionId);
        }
        NativeKitsService.asrEngine.shutdown();
      }
    } catch (_err) {
      // Ignore shutdown errors
    } finally {
      NativeKitsService.asrEngine = undefined;
      NativeKitsService.isAsrActive = false;
    }
  }

  /**
   * 4. Real Map Navigation (Huawei Petal Maps -> geo URI -> AMap / Browser fallback).
   */
  static async openMapNavigation(
    context: common.UIAbilityContext,
    destinationName: string,
    latitude?: number,
    longitude?: number
  ): Promise<boolean> {
    const encodedName: string = encodeURIComponent(destinationName);
    const candidates: Want[] = [];

    // 1) Huawei Petal Maps navigation deep link
    if (latitude !== undefined && longitude !== undefined) {
      candidates.push({
        action: 'ohos.want.action.viewData',
        uri: `maps://navigation?daddr=${latitude},${longitude}&dname=${encodedName}`,
      });
      candidates.push({
        action: 'ohos.want.action.viewData',
        uri: `geo:${latitude},${longitude}?q=${encodedName}`,
      });
    } else {
      candidates.push({
        action: 'ohos.want.action.viewData',
        uri: `maps://textSearch?q=${encodedName}`,
      });
      candidates.push({
        action: 'ohos.want.action.viewData',
        uri: `geo:0,0?q=${encodedName}`,
      });
    }

    // 2) Universal AMap web fallback (always opens smoothly if no native map app matches)
    candidates.push({
      action: 'ohos.want.action.viewData',
      entities: ['entity.system.browsable'],
      uri: `https://uri.amap.com/search?keyword=${encodedName}`,
    });

    for (let i: number = 0; i < candidates.length; i++) {
      try {
        await context.startAbility(candidates[i]);
        return true;
      } catch (_err) {
        // Try next map scheme
      }
    }
    return false;
  }

  /**
   * 5. Real System Phone Dialer via @kit.TelephonyKit.
   */
  static async makePhoneCall(phoneNumber: string): Promise<boolean> {
    const cleaned: string = phoneNumber.replace(/[^\d+\-]/g, '');
    if (cleaned.length === 0) {
      return false;
    }
    try {
      await call.makeCall(cleaned);
      return true;
    } catch (_err) {
      return false;
    }
  }

  /**
   * 6. Real System Clipboard Copy via @kit.BasicServicesKit pasteboard.
   */
  static async copyToClipboard(text: string): Promise<boolean> {
    try {
      const pasteData: pasteboard.PasteData = pasteboard.createData(
        pasteboard.MIMETYPE_TEXT_PLAIN,
        text
      );
      const sysBoard: pasteboard.SystemPasteboard = pasteboard.getSystemPasteboard();
      await sysBoard.setData(pasteData);
      return true;
    } catch (_err) {
      return false;
    }
  }

  /**
   * 7. Real Huawei Account Kit login returning authorizationCode for backend unionId exchange.
   */
  static async requestHuaweiAuthCode(context: common.UIAbilityContext): Promise<string> {
    const provider: authentication.HuaweiIDProvider = new authentication.HuaweiIDProvider();
    const loginRequest: authentication.LoginWithHuaweiIDRequest =
      provider.createLoginWithHuaweiIDRequest();
    loginRequest.forceLogin = true;
    loginRequest.state = util.generateRandomUUID(true);

    const controller: authentication.AuthenticationController =
      new authentication.AuthenticationController(context);
    const resp: authentication.LoginWithHuaweiIDResponse =
      (await controller.executeRequest(loginRequest)) as authentication.LoginWithHuaweiIDResponse;
    const authCode: string = resp.data?.authorizationCode ?? '';
    if (authCode.length === 0) {
      throw new Error('HUAWEI_AUTH_CODE_EMPTY');
    }
    return authCode;
  }

  /**
   * 8. Real Location Kit current coordinates.
   */
  static async getCurrentGps(context: common.UIAbilityContext): Promise<GpsSnapshot | null> {
    const granted: boolean = await NativeKitsService.requestPermissions(context, [
      'ohos.permission.APPROXIMATELY_LOCATION',
      'ohos.permission.LOCATION',
    ]);
    if (!granted) {
      return null;
    }

    try {
      const req: geoLocationManager.SingleLocationRequest = {
        locatingPriority: geoLocationManager.LocatingPriority.PRIORITY_LOCATING_SPEED,
        locatingTimeoutMs: 8000,
      };
      const loc: geoLocationManager.Location = await geoLocationManager.getCurrentLocation(req);
      return {
        latitude: loc.latitude,
        longitude: loc.longitude,
      };
    } catch (_err) {
      try {
        const last: geoLocationManager.Location = geoLocationManager.getLastLocation();
        return {
          latitude: last.latitude,
          longitude: last.longitude,
        };
      } catch (_e2) {
        return null;
      }
    }
  }

  /**
   * 9. Real HarmonyOS Push Kit device token retrieval.
   */
  static async getHarmonyPushToken(): Promise<string> {
    try {
      const token: string = await pushService.getToken();
      return token ?? '';
    } catch (_err) {
      return '';
    }
  }

  /**
   * 10. Direct binary upload from HarmonyOS sandbox file to private AWS S3 via presigned PUT URL.
   */
  static async uploadFileToPresignedS3(
    localFilePath: string,
    presignedPutUrl: string,
    mimeType: string
  ): Promise<void> {
    const file: fileIo.File = fileIo.openSync(localFilePath, fileIo.OpenMode.READ_ONLY);
    const stat: fileIo.Stat = fileIo.statSync(localFilePath);
    const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
    try {
      fileIo.readSync(file.fd, buffer);
    } finally {
      fileIo.closeSync(file);
    }

    const headers: Record<string, string> = {
      'Content-Type': mimeType,
      'x-amz-server-side-encryption': 'AES256',
    };
    const req = http.createHttp();
    try {
      const resp = await req.request(presignedPutUrl, {
        method: http.RequestMethod.PUT,
        header: headers,
        extraData: buffer,
      });
      if (resp.responseCode < 200 || resp.responseCode >= 300) {
        throw new Error(`S3_PUT_FAILED_${resp.responseCode}`);
      }
    } finally {
      req.destroy();
    }
  }
}
