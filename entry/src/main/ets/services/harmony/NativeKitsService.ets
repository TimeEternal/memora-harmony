import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { authentication } from '@kit.AccountKit';
import { util } from '@kit.ArkTS';
import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { fileIo } from '@kit.CoreFileKit';
import { speechRecognizer } from '@kit.CoreSpeechKit';
import { textRecognition } from '@kit.CoreVisionKit';
import { image } from '@kit.ImageKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { http } from '@kit.NetworkKit';
import { pushService } from '@kit.PushKit';
import { call } from '@kit.TelephonyKit';
import { AppLogger } from '../../utils/AppLogger';
import {
  ExifPhotoMetadata,
  ForwardGeocodedPlace,
  GeoNavigationHelper,
  GpsSnapshot,
  NavAppOption,
  NavMapAppId,
  ParsedExifTime,
  PhotoExifLocation,
  ResolvedAddress,
} from './GeoNavigationHelper';

export interface PickedPhotoResult {
  sandboxPath: string;
  fileUri: string;
  byteSize: number;
  ocrText: string;
  photoTakenAt?: string;
  photoTakenLabel?: string;
  exifLocation?: PhotoExifLocation;
}

const MEMORIES_SUBDIR: string = 'memories';
const S3_CONNECT_TIMEOUT_MS: number = 15000;
const S3_READ_TIMEOUT_MS: number = 60000;

/**
 * Unified HarmonyOS NEXT Native Kit Bridge:
 * - PhotoViewPicker (isOriginalSupported) + MEDIA_LOCATION EXIF extraction + safe FileIO sandbox copy
 * - Location Kit Reverse/Forward Geocoding + Multi-App Map Navigation (via GeoNavigationHelper)
 * - Core Vision Kit offline OCR + 640px JPEG compression
 * - Core Speech Kit real-time microphone ASR (recognitionMode: 0, Siri-style press-and-hold)
 * - Account Kit Huawei ID sign-in, TelephonyKit dialer, Pasteboard clipboard, Push Kit, S3 upload
 */
export class NativeKitsService {
  private static asrEngine: speechRecognizer.SpeechRecognitionEngine | undefined = undefined;
  private static activeAsrSessionId: string = '';
  private static isAsrActive: boolean = false;

  private static safeCloseFile(file?: fileIo.File): void {
    if (file === undefined) {
      return;
    }
    try {
      fileIo.closeSync(file);
    } catch (_err) {
      // Ignore close error during cleanup
    }
  }

  private static safeReleaseImageSource(src?: image.ImageSource): void {
    if (src === undefined) {
      return;
    }
    try {
      src.release();
    } catch (_err) {
      // Ignore release error during cleanup
    }
  }

  private static safeReleasePixelMap(pixelMap?: image.PixelMap): void {
    if (pixelMap === undefined) {
      return;
    }
    try {
      pixelMap.release();
    } catch (_err) {
      // Ignore release error during cleanup
    }
  }

  private static safeReleasePacker(packer?: image.ImagePacker): void {
    if (packer === undefined) {
      return;
    }
    try {
      packer.release();
    } catch (_err) {
      // Ignore release error during cleanup
    }
  }

  private static ensureMemoriesDir(context: common.UIAbilityContext): string {
    const dirPath: string = `${context.filesDir}/${MEMORIES_SUBDIR}`;
    if (!fileIo.accessSync(dirPath)) {
      fileIo.mkdirSync(dirPath, true);
    }
    return dirPath;
  }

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

  static computeDistanceMeters(lat1: number, lng1: number, lat2: number, lng2: number): number {
    return GeoNavigationHelper.computeDistanceMeters(lat1, lng1, lat2, lng2);
  }

  static parseExifCoordinate(raw: string, ref: string): number | null {
    return GeoNavigationHelper.parseExifCoordinate(raw, ref);
  }

  static async reverseGeocode(latitude: number, longitude: number): Promise<ResolvedAddress> {
    return GeoNavigationHelper.reverseGeocode(latitude, longitude);
  }

  static formatExifDateTime(raw: string): ParsedExifTime | null {
    return GeoNavigationHelper.formatExifDateTime(raw);
  }

  static async extractExifTakenTimeFromFd(fd: number): Promise<ParsedExifTime | null> {
    const meta: ExifPhotoMetadata = await GeoNavigationHelper.extractExifMetadataFromFd(fd);
    return meta.exifTime;
  }

  static async extractExifLocationFromFd(fd: number): Promise<PhotoExifLocation | undefined> {
    const meta: ExifPhotoMetadata = await GeoNavigationHelper.extractExifMetadataFromFd(fd);
    return meta.exifLocation;
  }

  /**
   * 1. Pick photo via system PhotoViewPicker (with original EXIF support),
   *    extract photo EXIF GPS + shooting time in a single pass, copy to sandbox, and run offline OCR.
   */
  static async pickScreenshotAndRunOcr(
    context: common.UIAbilityContext
  ): Promise<PickedPhotoResult | null> {
    // Request MEDIA_LOCATION gracefully so HarmonyOS preserves original EXIF GPS coordinates
    await NativeKitsService.requestPermissions(context, ['ohos.permission.MEDIA_LOCATION']);

    const options: photoAccessHelper.PhotoSelectOptions = new photoAccessHelper.PhotoSelectOptions();
    options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
    options.maxSelectNumber = 1;
    options.isOriginalSupported = true;

    const picker: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker();
    const result: photoAccessHelper.PhotoSelectResult = await picker.select(options);
    if (!result.photoUris || result.photoUris.length === 0) {
      return null;
    }

    const srcUri: string = result.photoUris[0];
    const dirPath: string = NativeKitsService.ensureMemoriesDir(context);
    const destPath: string = `${dirPath}/mem_${Date.now()}.jpg`;

    let srcFile: fileIo.File | undefined = undefined;
    let destFile: fileIo.File | undefined = undefined;
    try {
      srcFile = fileIo.openSync(srcUri, fileIo.OpenMode.READ_ONLY);
      destFile = fileIo.openSync(
        destPath,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC
      );
      fileIo.copyFileSync(srcFile.fd, destFile.fd);
    } finally {
      NativeKitsService.safeCloseFile(srcFile);
      NativeKitsService.safeCloseFile(destFile);
    }

    // Read EXIF GPS + shooting time in a single pass from sandbox copy first, then fallback to srcUri
    let exifLocation: PhotoExifLocation | undefined = undefined;
    let exifTime: ParsedExifTime | null = null;
    let copiedCheck: fileIo.File | undefined = undefined;
    try {
      copiedCheck = fileIo.openSync(destPath, fileIo.OpenMode.READ_ONLY);
      const copiedMeta: ExifPhotoMetadata =
        await GeoNavigationHelper.extractExifMetadataFromFd(copiedCheck.fd);
      exifLocation = copiedMeta.exifLocation;
      exifTime = copiedMeta.exifTime;
    } finally {
      NativeKitsService.safeCloseFile(copiedCheck);
    }

    if (exifLocation === undefined || exifTime === null) {
      let srcCheck: fileIo.File | undefined = undefined;
      try {
        srcCheck = fileIo.openSync(srcUri, fileIo.OpenMode.READ_ONLY);
        const srcMeta: ExifPhotoMetadata =
          await GeoNavigationHelper.extractExifMetadataFromFd(srcCheck.fd);
        if (exifLocation === undefined) {
          exifLocation = srcMeta.exifLocation;
        }
        if (exifTime === null) {
          exifTime = srcMeta.exifTime;
        }
      } catch (_err) {
        // Ignore fallback EXIF read error
      } finally {
        NativeKitsService.safeCloseFile(srcCheck);
      }
    }

    const stat: fileIo.Stat = fileIo.statSync(destPath);
    const ocrText: string = await NativeKitsService.runOnDeviceOcr(destPath);

    return {
      sandboxPath: destPath,
      fileUri: `file://${destPath}`,
      byteSize: stat.size,
      ocrText,
      photoTakenAt: exifTime?.formatted ?? exifLocation?.takenAt,
      photoTakenLabel: exifTime?.friendlyLabel,
      exifLocation,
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
      NativeKitsService.safeReleasePixelMap(pixelMap);
      NativeKitsService.safeReleaseImageSource(imageSource);
      NativeKitsService.safeCloseFile(file);
    }
  }

  /**
   * 2B. Compress a local non-sensitive photo to <= 640px JPEG Base64 (~30-65KB) for fast multimodal VL analysis.
   */
  static async encodeCompressedPhotoBase64(localFilePath: string): Promise<string> {
    let file: fileIo.File | undefined = undefined;
    let imageSource: image.ImageSource | undefined = undefined;
    let pixelMap: image.PixelMap | undefined = undefined;
    let packer: image.ImagePacker | undefined = undefined;
    try {
      file = fileIo.openSync(localFilePath, fileIo.OpenMode.READ_ONLY);
      imageSource = image.createImageSource(file.fd);
      const info: image.ImageInfo = await imageSource.getImageInfo();
      const origW: number = info.size.width > 0 ? info.size.width : 640;
      const origH: number = info.size.height > 0 ? info.size.height : 640;
      const maxDim: number = Math.max(origW, origH);
      const scale: number = maxDim > 640 ? 640 / maxDim : 1;
      const targetW: number = Math.max(64, Math.round(origW * scale));
      const targetH: number = Math.max(64, Math.round(origH * scale));

      pixelMap = await imageSource.createPixelMap({
        desiredSize: { width: targetW, height: targetH },
      });
      packer = image.createImagePacker();
      const packOpts: image.PackingOption = {
        format: 'image/jpeg',
        quality: 68,
      };
      const jpegBuf: ArrayBuffer = await packer.packToData(pixelMap, packOpts);
      if (jpegBuf.byteLength < 512 || jpegBuf.byteLength > 1500000) {
        return '';
      }
      const helper: util.Base64Helper = new util.Base64Helper();
      return helper.encodeToStringSync(new Uint8Array(jpegBuf));
    } catch (_err) {
      return '';
    } finally {
      NativeKitsService.safeReleasePacker(packer);
      NativeKitsService.safeReleasePixelMap(pixelMap);
      NativeKitsService.safeReleaseImageSource(imageSource);
      NativeKitsService.safeCloseFile(file);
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
      let hasEmittedFinal: boolean = false;

      const emitFinalOnce = (txt: string): void => {
        if (hasEmittedFinal) {
          return;
        }
        hasEmittedFinal = true;
        NativeKitsService.isAsrActive = false;
        onFinalText(txt);
      };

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
            emitFinalOnce(latestResult);
          }
        },
        onComplete(_sessionId: string, _eventMessage: string): void {
          emitFinalOnce(latestResult);
        },
        onError(_sessionId: string, errorCode: number, errorMessage: string): void {
          NativeKitsService.isAsrActive = false;
          if (latestResult.length > 0) {
            emitFinalOnce(latestResult);
          } else if (!hasEmittedFinal) {
            hasEmittedFinal = true;
            onError(`语音识别失败 (${errorCode}): ${errorMessage}`);
          }
        },
      };
      engine.setListener(listener);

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
      NativeKitsService.shutdownVoiceEngine();
      const err: BusinessError = error as BusinessError;
      AppLogger.warn('NativeKitsService', `Voice engine startup failed code=${err.code}`);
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
      NativeKitsService.activeAsrSessionId = '';
      NativeKitsService.isAsrActive = false;
    }
  }

  static getAvailableMapApps(): NavAppOption[] {
    return GeoNavigationHelper.getAvailableMapApps();
  }

  static async openSpecificMapApp(
    context: common.UIAbilityContext,
    appId: NavMapAppId,
    destinationName: string,
    latitude?: number,
    longitude?: number
  ): Promise<boolean> {
    return GeoNavigationHelper.openSpecificMapApp(context, appId, destinationName, latitude, longitude);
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
   * 8. Real Location Kit current coordinates + optional reverse geocoding.
   */
  static async getCurrentGps(
    context: common.UIAbilityContext,
    withReverseGeocode: boolean = false
  ): Promise<GpsSnapshot | null> {
    const granted: boolean = await NativeKitsService.requestPermissions(context, [
      'ohos.permission.APPROXIMATELY_LOCATION',
      'ohos.permission.LOCATION',
    ]);
    if (!granted) {
      return null;
    }
    return GeoNavigationHelper.readCurrentGpsSnapshot(withReverseGeocode);
  }

  /**
   * 8B. Forward-geocode a named place into real coordinates & address.
   */
  static async forwardGeocodePlace(
    placeName: string,
    cityHint: string = ''
  ): Promise<ForwardGeocodedPlace | null> {
    return GeoNavigationHelper.forwardGeocodePlace(placeName, cityHint);
  }

  /**
   * 8C. Download a remote AI cover image directly into app sandbox via NetworkKit
   *     so HarmonyOS Image() renders 100% reliably offline & online without remote loader quirks.
   */
  static async downloadImageToSandbox(
    context: common.UIAbilityContext,
    imageUrl: string
  ): Promise<string> {
    if (!imageUrl.startsWith('https://')) {
      return '';
    }
    const req: http.HttpRequest = http.createHttp();
    try {
      const resp: http.HttpResponse = await req.request(imageUrl, {
        method: http.RequestMethod.GET,
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        connectTimeout: 8000,
        readTimeout: 12000,
      });
      if (resp.responseCode < 200 || resp.responseCode >= 300) {
        return '';
      }
      const buf: ArrayBuffer | null | undefined = resp.result as ArrayBuffer | null | undefined;
      if (buf === undefined || buf === null || buf.byteLength < 1024) {
        return '';
      }
      const dirPath: string = NativeKitsService.ensureMemoriesDir(context);
      const destPath: string = `${dirPath}/web_${Date.now()}_${Math.floor(Math.random() * 999)}.jpg`;
      let destFile: fileIo.File | undefined = undefined;
      try {
        destFile = fileIo.openSync(
          destPath,
          fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC
        );
        fileIo.writeSync(destFile.fd, buf);
      } finally {
        NativeKitsService.safeCloseFile(destFile);
      }
      return `file://${destPath}`;
    } catch (_err) {
      return '';
    } finally {
      req.destroy();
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
    let file: fileIo.File | undefined = undefined;
    let buffer: ArrayBuffer = new ArrayBuffer(0);
    try {
      file = fileIo.openSync(localFilePath, fileIo.OpenMode.READ_ONLY);
      const stat: fileIo.Stat = fileIo.statSync(localFilePath);
      buffer = new ArrayBuffer(stat.size);
      fileIo.readSync(file.fd, buffer);
    } finally {
      NativeKitsService.safeCloseFile(file);
    }

    const headers: Record<string, string> = {
      'Content-Type': mimeType,
      'x-amz-server-side-encryption': 'AES256',
    };
    const req: http.HttpRequest = http.createHttp();
    try {
      const resp: http.HttpResponse = await req.request(presignedPutUrl, {
        method: http.RequestMethod.PUT,
        header: headers,
        extraData: buffer,
        connectTimeout: S3_CONNECT_TIMEOUT_MS,
        readTimeout: S3_READ_TIMEOUT_MS,
      });
      if (resp.responseCode < 200 || resp.responseCode >= 300) {
        throw new Error(`S3_PUT_FAILED_${resp.responseCode}`);
      }
    } finally {
      req.destroy();
    }
  }
}
