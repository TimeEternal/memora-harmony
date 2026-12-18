import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { authentication } from '@kit.AccountKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo } from '@kit.CoreFileKit';
import { speechRecognizer } from '@kit.CoreSpeechKit';
import { textRecognition } from '@kit.CoreVisionKit';
import { image } from '@kit.ImageKit';
import { geoLocationManager } from '@kit.LocationKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { http } from '@kit.NetworkKit';
import { pushService } from '@kit.PushKit';
import { util } from '@kit.ArkTS';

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
 * - Core Speech Kit on-device Mandarin ASR
 * - Account Kit Huawei ID sign-in (returns authorizationCode for backend exchange)
 * - Location Kit current GPS coordinates
 * - Push Kit device push token
 * - AWS S3 presigned PUT direct binary upload
 */
export class NativeKitsService {
  private static asrEngine: speechRecognizer.SpeechRecognitionEngine | undefined = undefined;
  private static activeAsrSessionId: string = 'memora_asr_session';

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
   * 1. Pick screenshot via system PhotoViewPicker (zero broad gallery permission required),
   *    copy permanently into app sandbox, and run offline Core Vision Kit OCR.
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
   * 3. On-Device Voice Recognition via @kit.CoreSpeechKit (Mandarin short sentence).
   */
  static async startVoiceDictation(
    context: common.UIAbilityContext,
    onPartialText: (text: string) => void,
    onDone: () => void,
    onError: (msg: string) => void
  ): Promise<void> {
    const granted: boolean = await NativeKitsService.requestPermissions(context, [
      'ohos.permission.MICROPHONE',
    ]);
    if (!granted) {
      onError('未授予麦克风权限，可直接手动输入备注');
      return;
    }

    try {
      const extraParams: Record<string, Object> = {
        'locate': 'CN',
        'recognizerMode': 'short',
      };
      const initParams: speechRecognizer.CreateEngineParams = {
        language: 'zh-CN',
        online: 1,
        extraParams,
      };
      const engine: speechRecognizer.SpeechRecognitionEngine =
        await speechRecognizer.createEngine(initParams);
      NativeKitsService.asrEngine = engine;
      NativeKitsService.activeAsrSessionId = `memora_${Date.now()}`;

      const listener: speechRecognizer.RecognitionListener = {
        onStart(_sessionId: string, _eventMessage: string): void {},
        onEvent(_sessionId: string, _eventCode: number, _eventMessage: string): void {},
        onResult(_sessionId: string, result: speechRecognizer.SpeechRecognitionResult): void {
          if (result.result && result.result.trim().length > 0) {
            onPartialText(result.result.trim());
          }
          if (result.isLast) {
            onDone();
          }
        },
        onComplete(_sessionId: string, _eventMessage: string): void {
          onDone();
        },
        onError(_sessionId: string, errorCode: number, errorMessage: string): void {
          onError(`语音识别异常 (${errorCode}): ${errorMessage}`);
        },
      };
      engine.setListener(listener);

      const startParams: speechRecognizer.StartParams = {
        sessionId: NativeKitsService.activeAsrSessionId,
        audioInfo: {
          audioType: 'pcm',
          sampleRate: 16000,
          soundChannel: 1,
          sampleBit: 16,
        },
      };
      engine.startListening(startParams);
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      onError(`端侧语音初始化失败 (${err.code})`);
    }
  }

  static stopVoiceDictation(): void {
    try {
      if (NativeKitsService.asrEngine !== undefined) {
        NativeKitsService.asrEngine.finish(NativeKitsService.activeAsrSessionId);
      }
    } catch (_err) {
      // Ignore cleanup errors
    }
  }

  /**
   * 4. Real Huawei Account Kit login returning authorizationCode for backend unionId exchange.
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
   * 5. Real Location Kit current coordinates for geofence contextual recall.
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
   * 6. Real HarmonyOS Push Kit device token retrieval.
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
   * 7. Direct binary upload from HarmonyOS sandbox file to private AWS S3 via short-lived presigned PUT URL.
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

    const req = http.createHttp();
    try {
      const resp = await req.request(presignedPutUrl, {
        method: http.RequestMethod.PUT,
        header: {
          'Content-Type': mimeType,
          'x-amz-server-side-encryption': 'AES256',
        },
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
