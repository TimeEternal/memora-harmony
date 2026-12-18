import { abilityAccessCtrl, bundleManager, common, Permissions, Want } from '@kit.AbilityKit';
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

export interface PhotoExifLocation {
  latitude: number;
  longitude: number;
  takenAt?: string;
  placeName: string;
  businessDistrict: string;
  fullAddress: string;
}

export interface ResolvedAddress {
  placeName: string;
  businessDistrict: string;
  fullAddress: string;
}

export interface ForwardGeocodedPlace {
  placeName: string;
  businessDistrict: string;
  fullAddress: string;
  latitude: number;
  longitude: number;
}

export interface ParsedExifTime {
  formatted: string;
  friendlyLabel: string;
}

export interface PickedPhotoResult {
  sandboxPath: string;
  fileUri: string;
  byteSize: number;
  ocrText: string;
  photoTakenAt?: string;
  photoTakenLabel?: string;
  exifLocation?: PhotoExifLocation;
}

export interface GpsSnapshot {
  latitude: number;
  longitude: number;
  resolvedAddress?: ResolvedAddress;
}

export type NavMapAppId = 'petal' | 'amap' | 'baidu' | 'tencent' | 'system_geo';

export interface NavAppOption {
  id: NavMapAppId;
  name: string;
  subtitle: string;
  badgeColor: string;
  installed: boolean;
}

/**
 * Unified HarmonyOS NEXT Native Kit Bridge:
 * - PhotoViewPicker (isOriginalSupported) + MEDIA_LOCATION EXIF GPS extraction + FileIO sandbox copy
 * - Location Kit Reverse Geocoding (GPS -> real Chinese placeName / businessDistrict) + Haversine distance
 * - Multi-App Map Navigation Picker (Petal Maps / AMap / Baidu / Tencent / System geo via canOpenLink)
 * - Core Vision Kit offline OCR
 * - Core Speech Kit real-time microphone ASR (recognitionMode: 0, Siri-style press-and-hold)
 * - Account Kit Huawei ID sign-in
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
   * Haversine distance in meters between two WGS84 coordinates.
   */
  static computeDistanceMeters(lat1: number, lng1: number, lat2: number, lng2: number): number {
    const rad: number = Math.PI / 180;
    const dLat: number = (lat2 - lat1) * rad;
    const dLng: number = (lng2 - lng1) * rad;
    const a: number =
      Math.sin(dLat / 2) * Math.sin(dLat / 2) +
      Math.cos(lat1 * rad) * Math.cos(lat2 * rad) * Math.sin(dLng / 2) * Math.sin(dLng / 2);
    const c: number = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
    return Math.round(6371000 * c);
  }

  /**
   * Parse EXIF GPS coordinate string into decimal degrees.
   * Supports HarmonyOS comma DMS ("30, 15, 32.45"), rational DMS ("30/1, 15/1, 3245/100"),
   * symbol DMS ("30°15'32.45\""), and plain decimal ("30.259014").
   */
  static parseExifCoordinate(raw: string, ref: string): number | null {
    const cleaned: string = raw.trim();
    if (cleaned.length === 0 || cleaned === 'default_exif_value' || cleaned === '0, 0, 0') {
      return null;
    }

    const tokens: string[] = cleaned
      .replace(/[°'"″′]/g, ',')
      .split(/[,;\s]+/)
      .map((s: string) => s.trim())
      .filter((s: string) => s.length > 0);

    if (tokens.length === 0) {
      return null;
    }

    const nums: number[] = [];
    for (let i: number = 0; i < tokens.length; i++) {
      const part: string = tokens[i];
      if (part.includes('/')) {
        const frac: string[] = part.split('/');
        const num: number = parseFloat(frac[0]);
        const den: number = parseFloat(frac[1]);
        if (isNaN(num) || isNaN(den) || den === 0) {
          return null;
        }
        nums.push(num / den);
      } else {
        const val: number = parseFloat(part);
        if (isNaN(val)) {
          return null;
        }
        nums.push(val);
      }
    }

    let decimal: number = 0;
    if (nums.length >= 3) {
      decimal = Math.abs(nums[0]) + nums[1] / 60.0 + nums[2] / 3600.0;
    } else if (nums.length === 2) {
      decimal = Math.abs(nums[0]) + nums[1] / 60.0;
    } else {
      decimal = Math.abs(nums[0]);
    }

    if (decimal === 0 || isNaN(decimal) || decimal > 180) {
      return null;
    }

    const refUpper: string = ref.trim().toUpperCase();
    if (
      refUpper === 'S' ||
      refUpper === 'SOUTH' ||
      refUpper === '83' ||
      refUpper === 'W' ||
      refUpper === 'WEST' ||
      refUpper === '87' ||
      nums[0] < 0
    ) {
      decimal = -decimal;
    }

    return Math.round(decimal * 1000000) / 1000000;
  }

  private static async readSingleExif(
    imageSource: image.ImageSource,
    key: image.PropertyKey
  ): Promise<string> {
    try {
      const val: string = await imageSource.getImageProperty(key);
      return val ? val.trim() : '';
    } catch (_err) {
      return '';
    }
  }

  private static sanitizeGeoField(raw?: string): string {
    if (raw === undefined) {
      return '';
    }
    const s: string = raw.trim();
    // Filter out HarmonyOS China geocoder numeric area codes (e.g. "0571") or postal codes
    if (s.length === 0 || s === 'null' || s === 'undefined' || /^\d+$/.test(s)) {
      return '';
    }
    return s;
  }

  /**
   * Reverse-geocode GPS coordinates into human-readable Chinese placeName & businessDistrict.
   */
  static async reverseGeocode(latitude: number, longitude: number): Promise<ResolvedAddress> {
    const fallbackCoord: string = `${Math.abs(latitude).toFixed(4)}°${latitude >= 0 ? 'N' : 'S'}, ${Math.abs(longitude).toFixed(4)}°${longitude >= 0 ? 'E' : 'W'}`;
    try {
      if (!geoLocationManager.isGeocoderAvailable()) {
        return {
          placeName: `拍摄地 (${fallbackCoord})`,
          businessDistrict: '照片定位',
          fullAddress: fallbackCoord,
        };
      }
      const req: geoLocationManager.ReverseGeoCodeRequest = {
        latitude,
        longitude,
        locale: 'zh',
        maxItems: 1,
      };
      const results: Array<geoLocationManager.GeoAddress> =
        await geoLocationManager.getAddressesFromLocation(req);
      if (results.length > 0) {
        const addr: geoLocationManager.GeoAddress = results[0];
        const city: string =
          NativeKitsService.sanitizeGeoField(addr.locality) ||
          NativeKitsService.sanitizeGeoField(addr.administrativeArea);
        const district: string =
          NativeKitsService.sanitizeGeoField(addr.subLocality) ||
          NativeKitsService.sanitizeGeoField(addr.subAdministrativeArea) ||
          city;
        const road: string = NativeKitsService.sanitizeGeoField(addr.roadName);
        const subRoad: string = NativeKitsService.sanitizeGeoField(addr.subRoadName);
        const poi: string = NativeKitsService.sanitizeGeoField(addr.premises);
        const rawDesc: string =
          addr.descriptions !== undefined && addr.descriptions.length > 0
            ? NativeKitsService.sanitizeGeoField(addr.descriptions[0])
            : NativeKitsService.sanitizeGeoField(addr.placeName);
        const desc: string = rawDesc.replace(/^中国/, '');

        let shortPlace: string = '';
        if (poi.length > 0) {
          shortPlace = district.length > 0 ? `${district}·${poi}` : poi;
        } else if (road.length > 0) {
          shortPlace = `${district}${road}${subRoad}`;
        } else if (desc.length > 0) {
          shortPlace = desc.length > 20 ? desc.slice(0, 20) : desc;
        } else if (district.length > 0) {
          shortPlace = city.length > 0 && city !== district ? `${city}${district}` : district;
        } else {
          shortPlace = `拍摄地 (${fallbackCoord})`;
        }

        const businessDistrict: string = district.length > 0 ? district : (city.length > 0 ? city : '照片定位');
        const fullAddress: string = desc.length > 0 ? desc : `${city}${district}${road}${subRoad}${poi}`;

        return {
          placeName: shortPlace,
          businessDistrict,
          fullAddress: fullAddress.length > 0 ? fullAddress : shortPlace,
        };
      }
    } catch (_err) {
      // Geocoder offline or timeout -> preserve exact coordinates cleanly
    }
    return {
      placeName: `拍摄地 (${fallbackCoord})`,
      businessDistrict: '照片定位',
      fullAddress: fallbackCoord,
    };
  }

  /**
   * Parse EXIF DateTimeOriginal ("2026:10:03 14:22:10") or ISO string into clean display time + holiday/relative tag.
   */
  static formatExifDateTime(raw: string): ParsedExifTime | null {
    const s: string = raw.trim();
    if (
      s.length < 10 ||
      s === 'default_exif_value' ||
      s.startsWith('0000') ||
      s.startsWith('1970:01:01')
    ) {
      return null;
    }
    const normalized: string = s.replace(/^(\d{4}):(\d{2}):(\d{2})/, '$1-$2-$3').replace('T', ' ');
    const match: RegExpMatchArray | null = normalized.match(/^(\d{4})-(\d{2})-(\d{2})(?:\s+(\d{2}):(\d{2}))?/);
    if (match === null) {
      return null;
    }
    const year: number = parseInt(match[1], 10);
    const month: number = parseInt(match[2], 10);
    const day: number = parseInt(match[3], 10);
    const hh: string = match[4] ?? '00';
    const mm: string = match[5] ?? '00';
    if (year < 2000 || year > 2100 || month < 1 || month > 12 || day < 1 || day > 31) {
      return null;
    }

    const formatted: string =
      match[4] !== undefined ? `${match[1]}-${match[2]}-${match[3]} ${hh}:${mm}` : `${match[1]}-${match[2]}-${match[3]}`;

    let holiday: string = '';
    if (month === 10 && day >= 1 && day <= 7) {
      holiday = '国庆假期';
    } else if (month === 5 && day >= 1 && day <= 5) {
      holiday = '五一假期';
    } else if (month === 1 && day === 1) {
      holiday = '元旦';
    } else if (month === 12 && (day === 24 || day === 25)) {
      holiday = '圣诞';
    }

    const now: Date = new Date();
    const isToday: boolean =
      now.getFullYear() === year && now.getMonth() + 1 === month && now.getDate() === day;
    const yesterday: Date = new Date(now.getTime() - 24 * 3600 * 1000);
    const isYesterday: boolean =
      yesterday.getFullYear() === year &&
      yesterday.getMonth() + 1 === month &&
      yesterday.getDate() === day;

    let friendly: string = `${month}月${day}日`;
    if (isToday) {
      friendly = `今天 ${hh}:${mm}`;
    } else if (isYesterday) {
      friendly = `昨天 ${hh}:${mm}`;
    } else if (holiday.length > 0) {
      friendly = `${year}年${month}月${day}日 · ${holiday}`;
    } else if (year !== now.getFullYear()) {
      friendly = `${year}年${month}月${day}日`;
    } else {
      friendly = `${month}月${day}日 ${hh}:${mm}`;
    }

    return { formatted, friendlyLabel: friendly };
  }

  static async extractExifTakenTimeFromFd(fd: number): Promise<ParsedExifTime | null> {
    let imageSource: image.ImageSource | undefined = undefined;
    try {
      imageSource = image.createImageSource(fd);
      const orig: string = await NativeKitsService.readSingleExif(
        imageSource,
        image.PropertyKey.DATE_TIME_ORIGINAL
      );
      const parsedOrig = NativeKitsService.formatExifDateTime(orig);
      if (parsedOrig !== null) {
        return parsedOrig;
      }
      const fallbackDt: string = await NativeKitsService.readSingleExif(
        imageSource,
        image.PropertyKey.DATE_TIME
      );
      return NativeKitsService.formatExifDateTime(fallbackDt);
    } catch (_err) {
      return null;
    } finally {
      if (imageSource !== undefined) {
        imageSource.release();
      }
    }
  }

  /**
   * Extract EXIF GPS latitude/longitude + shooting timestamp from an open file descriptor.
   */
  static async extractExifLocationFromFd(fd: number): Promise<PhotoExifLocation | undefined> {
    let imageSource: image.ImageSource | undefined = undefined;
    try {
      imageSource = image.createImageSource(fd);
      const latRaw: string = await NativeKitsService.readSingleExif(
        imageSource,
        image.PropertyKey.GPS_LATITUDE
      );
      const lngRaw: string = await NativeKitsService.readSingleExif(
        imageSource,
        image.PropertyKey.GPS_LONGITUDE
      );
      if (latRaw.length === 0 || lngRaw.length === 0) {
        return undefined;
      }

      const latRef: string = await NativeKitsService.readSingleExif(
        imageSource,
        image.PropertyKey.GPS_LATITUDE_REF
      );
      const lngRef: string = await NativeKitsService.readSingleExif(
        imageSource,
        image.PropertyKey.GPS_LONGITUDE_REF
      );
      const takenRaw: string = await NativeKitsService.readSingleExif(
        imageSource,
        image.PropertyKey.DATE_TIME_ORIGINAL
      );

      const lat: number | null = NativeKitsService.parseExifCoordinate(latRaw, latRef);
      const lng: number | null = NativeKitsService.parseExifCoordinate(lngRaw, lngRef);
      if (lat === null || lng === null) {
        return undefined;
      }

      const resolved: ResolvedAddress = await NativeKitsService.reverseGeocode(lat, lng);
      const formattedTakenAt: string | undefined =
        takenRaw.length >= 16
          ? `${takenRaw.slice(0, 10).replace(/:/g, '-')} ${takenRaw.slice(11, 16)}`
          : (takenRaw.length > 0 ? takenRaw : undefined);

      return {
        latitude: lat,
        longitude: lng,
        takenAt: formattedTakenAt,
        placeName: resolved.placeName,
        businessDistrict: resolved.businessDistrict,
        fullAddress: resolved.fullAddress,
      };
    } catch (_err) {
      return undefined;
    } finally {
      if (imageSource !== undefined) {
        imageSource.release();
      }
    }
  }

  /**
   * 1. Pick photo via system PhotoViewPicker (with original EXIF support),
   *    extract photo EXIF GPS + reverse geocode, copy to sandbox, and run offline OCR.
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

    // Try reading EXIF GPS + EXIF shooting time from copied sandbox image first, then fallback to srcUri fd
    let exifLocation: PhotoExifLocation | undefined = undefined;
    let exifTime: ParsedExifTime | null = null;
    const copiedCheck: fileIo.File = fileIo.openSync(destPath, fileIo.OpenMode.READ_ONLY);
    try {
      exifLocation = await NativeKitsService.extractExifLocationFromFd(copiedCheck.fd);
      exifTime = await NativeKitsService.extractExifTakenTimeFromFd(copiedCheck.fd);
    } finally {
      fileIo.closeSync(copiedCheck);
    }

    if (exifLocation === undefined || exifTime === null) {
      try {
        const srcCheck: fileIo.File = fileIo.openSync(srcUri, fileIo.OpenMode.READ_ONLY);
        try {
          if (exifLocation === undefined) {
            exifLocation = await NativeKitsService.extractExifLocationFromFd(srcCheck.fd);
          }
          if (exifTime === null) {
            exifTime = await NativeKitsService.extractExifTakenTimeFromFd(srcCheck.fd);
          }
        } finally {
          fileIo.closeSync(srcCheck);
        }
      } catch (_err) {
        // Ignore fallback error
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
      if (packer !== undefined) {
        packer.release();
      }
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

  private static safeCanOpenLink(link: string): boolean {
    try {
      return bundleManager.canOpenLink(link);
    } catch (_err) {
      return false;
    }
  }

  /**
   * 4A. Inspect installed navigation apps on the user's HarmonyOS phone via bundleManager.canOpenLink.
   * Installed apps are sorted to the top so users can freely pick their preferred navigator.
   */
  static getAvailableMapApps(): NavAppOption[] {
    const petalInstalled: boolean =
      NativeKitsService.safeCanOpenLink('maps://navigation') ||
      NativeKitsService.safeCanOpenLink('petalmaps://navigation');
    const amapInstalled: boolean = NativeKitsService.safeCanOpenLink('amapuri://route/plan');
    const baiduInstalled: boolean = NativeKitsService.safeCanOpenLink('baidumap://map/direction');
    const tencentInstalled: boolean = NativeKitsService.safeCanOpenLink('qqmap://map/routeplan');
    const geoInstalled: boolean = NativeKitsService.safeCanOpenLink('geo:0,0');

    const all: NavAppOption[] = [
      {
        id: 'petal',
        name: '花瓣地图',
        subtitle: '华为鸿蒙原生导航',
        badgeColor: '#007DFF',
        installed: petalInstalled,
      },
      {
        id: 'amap',
        name: '高德地图',
        subtitle: '驾车 / 步行 / 骑行路线',
        badgeColor: '#1677FF',
        installed: amapInstalled,
      },
      {
        id: 'baidu',
        name: '百度地图',
        subtitle: '智能路线与实景导航',
        badgeColor: '#2932E1',
        installed: baiduInstalled,
      },
      {
        id: 'tencent',
        name: '腾讯地图',
        subtitle: '精准定位与微信位置互通',
        badgeColor: '#07C160',
        installed: tencentInstalled,
      },
      {
        id: 'system_geo',
        name: '系统默认地图',
        subtitle: '使用系统通用地理坐标打开',
        badgeColor: '#5C606B',
        installed: geoInstalled,
      },
    ];

    const installedList: NavAppOption[] = all.filter((item: NavAppOption) => item.installed);
    const otherList: NavAppOption[] = all.filter((item: NavAppOption) => !item.installed);
    return installedList.concat(otherList);
  }

  /**
   * 4B. Launch the specific navigation app chosen by the user from the Map Picker Sheet.
   */
  static async openSpecificMapApp(
    context: common.UIAbilityContext,
    appId: NavMapAppId,
    destinationName: string,
    latitude?: number,
    longitude?: number
  ): Promise<boolean> {
    const encodedName: string = encodeURIComponent(destinationName);
    const hasCoords: boolean = latitude !== undefined && longitude !== undefined;
    const candidates: Want[] = [];

    if (appId === 'petal') {
      if (hasCoords) {
        candidates.push({
          action: 'ohos.want.action.viewData',
          uri: `maps://navigation?daddr=${latitude},${longitude}&dname=${encodedName}`,
        });
        candidates.push({
          action: 'ohos.want.action.viewData',
          uri: `petalmaps://navigation?daddr=${latitude},${longitude}&dname=${encodedName}`,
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
          uri: `petalmaps://textSearch?q=${encodedName}`,
        });
      }
    } else if (appId === 'amap') {
      if (hasCoords) {
        candidates.push({
          action: 'ohos.want.action.viewData',
          uri: `amapuri://route/plan/?dlat=${latitude}&dlon=${longitude}&dname=${encodedName}&dev=0&t=0`,
        });
        candidates.push({
          action: 'ohos.want.action.viewData',
          entities: ['entity.system.browsable'],
          uri: `https://uri.amap.com/navigation?to=${longitude},${latitude},${encodedName}&mode=car&callnative=1`,
        });
      } else {
        candidates.push({
          action: 'ohos.want.action.viewData',
          uri: `amapuri://poi?keywords=${encodedName}`,
        });
        candidates.push({
          action: 'ohos.want.action.viewData',
          entities: ['entity.system.browsable'],
          uri: `https://uri.amap.com/search?keyword=${encodedName}`,
        });
      }
    } else if (appId === 'baidu') {
      if (hasCoords) {
        candidates.push({
          action: 'ohos.want.action.viewData',
          uri: `baidumap://map/direction?destination=latlng:${latitude},${longitude}|name:${encodedName}&coord_type=wgs84&mode=driving`,
        });
        candidates.push({
          action: 'ohos.want.action.viewData',
          entities: ['entity.system.browsable'],
          uri: `https://api.map.baidu.com/direction?destination=latlng:${latitude},${longitude}|name:${encodedName}&mode=driving&output=html&coord_type=wgs84`,
        });
      } else {
        candidates.push({
          action: 'ohos.want.action.viewData',
          uri: `baidumap://map/geocoder?address=${encodedName}`,
        });
        candidates.push({
          action: 'ohos.want.action.viewData',
          entities: ['entity.system.browsable'],
          uri: `https://api.map.baidu.com/geocoder?address=${encodedName}&output=html`,
        });
      }
    } else if (appId === 'tencent') {
      if (hasCoords) {
        candidates.push({
          action: 'ohos.want.action.viewData',
          uri: `qqmap://map/routeplan?type=drive&to=${encodedName}&tocoord=${latitude},${longitude}&referer=memora`,
        });
        candidates.push({
          action: 'ohos.want.action.viewData',
          entities: ['entity.system.browsable'],
          uri: `https://apis.map.qq.com/uri/v1/routeplan?type=drive&to=${encodedName}&tocoord=${latitude},${longitude}&referer=memora`,
        });
      } else {
        candidates.push({
          action: 'ohos.want.action.viewData',
          uri: `qqmap://map/search?keyword=${encodedName}&referer=memora`,
        });
        candidates.push({
          action: 'ohos.want.action.viewData',
          entities: ['entity.system.browsable'],
          uri: `https://apis.map.qq.com/uri/v1/search?keyword=${encodedName}&referer=memora`,
        });
      }
    } else {
      if (hasCoords) {
        candidates.push({
          action: 'ohos.want.action.viewData',
          uri: `geo:${latitude},${longitude}?q=${encodedName}`,
        });
      } else {
        candidates.push({
          action: 'ohos.want.action.viewData',
          uri: `geo:0,0?q=${encodedName}`,
        });
      }
    }

    for (let i: number = 0; i < candidates.length; i++) {
      try {
        await context.startAbility(candidates[i]);
        return true;
      } catch (_err) {
        // Try fallback URI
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

    let lat: number | null = null;
    let lng: number | null = null;
    try {
      const req: geoLocationManager.SingleLocationRequest = {
        locatingPriority: geoLocationManager.LocatingPriority.PRIORITY_LOCATING_SPEED,
        locatingTimeoutMs: 8000,
      };
      const loc: geoLocationManager.Location = await geoLocationManager.getCurrentLocation(req);
      lat = loc.latitude;
      lng = loc.longitude;
    } catch (_err) {
      try {
        const last: geoLocationManager.Location = geoLocationManager.getLastLocation();
        lat = last.latitude;
        lng = last.longitude;
      } catch (_e2) {
        return null;
      }
    }

    if (lat === null || lng === null) {
      return null;
    }

    let resolvedAddress: ResolvedAddress | undefined = undefined;
    if (withReverseGeocode) {
      resolvedAddress = await NativeKitsService.reverseGeocode(lat, lng);
    }

    return {
      latitude: lat,
      longitude: lng,
      resolvedAddress,
    };
  }

  /**
   * 8B. Forward-geocode a named place (e.g. "杭州市 海底捞") into real coordinates & address
   *     so future plans never inherit the user's home/office GPS.
   */
  static async forwardGeocodePlace(
    placeName: string,
    cityHint: string = ''
  ): Promise<ForwardGeocodedPlace | null> {
    const cleanPlace: string = placeName.trim();
    if (cleanPlace.length < 2) {
      return null;
    }
    try {
      if (!geoLocationManager.isGeocoderAvailable()) {
        return null;
      }
      const queryText: string =
        cityHint.length > 0 && !cleanPlace.includes(cityHint)
          ? `${cityHint} ${cleanPlace}`
          : cleanPlace;
      const req: geoLocationManager.GeoCodeRequest = {
        description: queryText,
        locale: 'zh',
        maxItems: 1,
      };
      const results: Array<geoLocationManager.GeoAddress> =
        await geoLocationManager.getAddressesFromLocationName(req);
      if (results.length === 0) {
        return null;
      }
      const addr: geoLocationManager.GeoAddress = results[0];
      if (addr.latitude === undefined || addr.longitude === undefined) {
        return null;
      }
      const district: string =
        NativeKitsService.sanitizeGeoField(addr.subLocality) ||
        NativeKitsService.sanitizeGeoField(addr.locality) ||
        cityHint ||
        '已定位门店';
      const desc: string =
        addr.descriptions !== undefined && addr.descriptions.length > 0
          ? NativeKitsService.sanitizeGeoField(addr.descriptions[0]).replace(/^中国/, '')
          : cleanPlace;
      return {
        placeName: cleanPlace,
        businessDistrict: district,
        fullAddress: desc.length > 0 ? desc : cleanPlace,
        latitude: addr.latitude,
        longitude: addr.longitude,
      };
    } catch (_err) {
      return null;
    }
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
    const req = http.createHttp();
    try {
      const resp = await req.request(imageUrl, {
        method: http.RequestMethod.GET,
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        connectTimeout: 8000,
        readTimeout: 12000,
      });
      if (resp.responseCode < 200 || resp.responseCode >= 300) {
        return '';
      }
      const buf: ArrayBuffer = resp.result as ArrayBuffer;
      if (buf === undefined || buf.byteLength < 1024) {
        return '';
      }
      const dirPath: string = `${context.filesDir}/memories`;
      if (!fileIo.accessSync(dirPath)) {
        fileIo.mkdirSync(dirPath, true);
      }
      const destPath: string = `${dirPath}/web_${Date.now()}_${Math.floor(Math.random() * 999)}.jpg`;
      const destFile: fileIo.File = fileIo.openSync(
        destPath,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC
      );
      try {
        fileIo.writeSync(destFile.fd, buf);
      } finally {
        fileIo.closeSync(destFile);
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
