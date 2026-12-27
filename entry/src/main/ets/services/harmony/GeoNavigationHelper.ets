import { bundleManager, common, Want } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import { geoLocationManager } from '@kit.LocationKit';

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

export interface ExifPhotoMetadata {
  exifLocation?: PhotoExifLocation;
  exifTime: ParsedExifTime | null;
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

const EARTH_RADIUS_METERS: number = 6371000;
const MS_PER_DAY: number = 24 * 3600 * 1000;

/**
 * Cohesive geo, EXIF metadata, reverse/forward geocoding, and multi-app navigation helper.
 */
export class GeoNavigationHelper {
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
    return Math.round(EARTH_RADIUS_METERS * c);
  }

  /**
   * Parse EXIF GPS coordinate string into decimal degrees.
   * Supports comma DMS ("30, 15, 32.45"), rational DMS ("30/1, 15/1, 3245/100"),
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

  static sanitizeGeoField(raw?: string): string {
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
    const latHem: string = latitude >= 0 ? 'N' : 'S';
    const lngHem: string = longitude >= 0 ? 'E' : 'W';
    const fallbackCoord: string =
      `${Math.abs(latitude).toFixed(4)}°${latHem}, ${Math.abs(longitude).toFixed(4)}°${lngHem}`;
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
          GeoNavigationHelper.sanitizeGeoField(addr.locality) ||
          GeoNavigationHelper.sanitizeGeoField(addr.administrativeArea);
        const district: string =
          GeoNavigationHelper.sanitizeGeoField(addr.subLocality) ||
          GeoNavigationHelper.sanitizeGeoField(addr.subAdministrativeArea) ||
          city;
        const road: string = GeoNavigationHelper.sanitizeGeoField(addr.roadName);
        const subRoad: string = GeoNavigationHelper.sanitizeGeoField(addr.subRoadName);
        const poi: string = GeoNavigationHelper.sanitizeGeoField(addr.premises);
        const rawDesc: string =
          addr.descriptions !== undefined && addr.descriptions.length > 0
            ? GeoNavigationHelper.sanitizeGeoField(addr.descriptions[0])
            : GeoNavigationHelper.sanitizeGeoField(addr.placeName);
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

        const businessDistrict: string =
          district.length > 0 ? district : (city.length > 0 ? city : '照片定位');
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
    const match: RegExpMatchArray | null =
      normalized.match(/^(\d{4})-(\d{2})-(\d{2})(?:\s+(\d{2}):(\d{2}))?/);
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
      match[4] !== undefined
        ? `${match[1]}-${match[2]}-${match[3]} ${hh}:${mm}`
        : `${match[1]}-${match[2]}-${match[3]}`;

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
    const yesterday: Date = new Date(now.getTime() - MS_PER_DAY);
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

  /**
   * Single-pass EXIF metadata extraction (GPS location + shooting timestamp) from a single ImageSource.
   */
  static async extractExifMetadataFromFd(fd: number): Promise<ExifPhotoMetadata> {
    let imageSource: image.ImageSource | undefined = undefined;
    try {
      imageSource = image.createImageSource(fd);
      const origDt: string = await GeoNavigationHelper.readSingleExif(
        imageSource,
        image.PropertyKey.DATE_TIME_ORIGINAL
      );
      let exifTime: ParsedExifTime | null = GeoNavigationHelper.formatExifDateTime(origDt);
      if (exifTime === null) {
        const fallbackDt: string = await GeoNavigationHelper.readSingleExif(
          imageSource,
          image.PropertyKey.DATE_TIME
        );
        exifTime = GeoNavigationHelper.formatExifDateTime(fallbackDt);
      }

      const latRaw: string = await GeoNavigationHelper.readSingleExif(
        imageSource,
        image.PropertyKey.GPS_LATITUDE
      );
      const lngRaw: string = await GeoNavigationHelper.readSingleExif(
        imageSource,
        image.PropertyKey.GPS_LONGITUDE
      );
      if (latRaw.length === 0 || lngRaw.length === 0) {
        return { exifLocation: undefined, exifTime };
      }

      const latRef: string = await GeoNavigationHelper.readSingleExif(
        imageSource,
        image.PropertyKey.GPS_LATITUDE_REF
      );
      const lngRef: string = await GeoNavigationHelper.readSingleExif(
        imageSource,
        image.PropertyKey.GPS_LONGITUDE_REF
      );
      const lat: number | null = GeoNavigationHelper.parseExifCoordinate(latRaw, latRef);
      const lng: number | null = GeoNavigationHelper.parseExifCoordinate(lngRaw, lngRef);
      if (lat === null || lng === null) {
        return { exifLocation: undefined, exifTime };
      }

      const resolved: ResolvedAddress = await GeoNavigationHelper.reverseGeocode(lat, lng);
      const formattedTakenAt: string | undefined =
        exifTime !== null
          ? exifTime.formatted
          : (origDt.length >= 16
              ? `${origDt.slice(0, 10).replace(/:/g, '-')} ${origDt.slice(11, 16)}`
              : (origDt.length > 0 ? origDt : undefined));

      const exifLocation: PhotoExifLocation = {
        latitude: lat,
        longitude: lng,
        takenAt: formattedTakenAt,
        placeName: resolved.placeName,
        businessDistrict: resolved.businessDistrict,
        fullAddress: resolved.fullAddress,
      };
      return { exifLocation, exifTime };
    } catch (_err) {
      return { exifLocation: undefined, exifTime: null };
    } finally {
      if (imageSource !== undefined) {
        try {
          imageSource.release();
        } catch (_releaseErr) {
          // Ignore release failure
        }
      }
    }
  }

  /**
   * Forward-geocode a named place (e.g. "杭州市 海底捞") into real coordinates & address.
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
        GeoNavigationHelper.sanitizeGeoField(addr.subLocality) ||
        GeoNavigationHelper.sanitizeGeoField(addr.locality) ||
        cityHint ||
        '已定位门店';
      const desc: string =
        addr.descriptions !== undefined && addr.descriptions.length > 0
          ? GeoNavigationHelper.sanitizeGeoField(addr.descriptions[0]).replace(/^中国/, '')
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
   * Read current device GPS snapshot (caller ensures location permissions are granted).
   */
  static async readCurrentGpsSnapshot(withReverseGeocode: boolean): Promise<GpsSnapshot | null> {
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
      resolvedAddress = await GeoNavigationHelper.reverseGeocode(lat, lng);
    }

    return {
      latitude: lat,
      longitude: lng,
      resolvedAddress,
    };
  }

  private static safeCanOpenLink(link: string): boolean {
    try {
      return bundleManager.canOpenLink(link);
    } catch (_err) {
      return false;
    }
  }

  /**
   * Inspect installed navigation apps on the user's HarmonyOS phone via bundleManager.canOpenLink.
   * Installed apps are sorted to the top so users can freely pick their preferred navigator.
   */
  static getAvailableMapApps(): NavAppOption[] {
    const petalInstalled: boolean =
      GeoNavigationHelper.safeCanOpenLink('maps://navigation') ||
      GeoNavigationHelper.safeCanOpenLink('petalmaps://navigation');
    const amapInstalled: boolean = GeoNavigationHelper.safeCanOpenLink('amapuri://route/plan');
    const baiduInstalled: boolean = GeoNavigationHelper.safeCanOpenLink('baidumap://map/direction');
    const tencentInstalled: boolean = GeoNavigationHelper.safeCanOpenLink('qqmap://map/routeplan');
    const geoInstalled: boolean = GeoNavigationHelper.safeCanOpenLink('geo:0,0');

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

  private static buildViewWant(uri: string, browsable: boolean = false): Want {
    if (browsable) {
      return {
        action: 'ohos.want.action.viewData',
        entities: ['entity.system.browsable'],
        uri,
      };
    }
    return {
      action: 'ohos.want.action.viewData',
      uri,
    };
  }

  private static buildMapAppWants(
    appId: NavMapAppId,
    encodedName: string,
    latitude?: number,
    longitude?: number
  ): Want[] {
    const hasCoords: boolean = latitude !== undefined && longitude !== undefined;
    if (appId === 'petal') {
      if (hasCoords) {
        return [
          GeoNavigationHelper.buildViewWant(`maps://navigation?daddr=${latitude},${longitude}&dname=${encodedName}`),
          GeoNavigationHelper.buildViewWant(`petalmaps://navigation?daddr=${latitude},${longitude}&dname=${encodedName}`),
          GeoNavigationHelper.buildViewWant(`geo:${latitude},${longitude}?q=${encodedName}`),
        ];
      }
      return [
        GeoNavigationHelper.buildViewWant(`maps://textSearch?q=${encodedName}`),
        GeoNavigationHelper.buildViewWant(`petalmaps://textSearch?q=${encodedName}`),
      ];
    }

    if (appId === 'amap') {
      if (hasCoords) {
        return [
          GeoNavigationHelper.buildViewWant(`amapuri://route/plan/?dlat=${latitude}&dlon=${longitude}&dname=${encodedName}&dev=0&t=0`),
          GeoNavigationHelper.buildViewWant(`https://uri.amap.com/navigation?to=${longitude},${latitude},${encodedName}&mode=car&callnative=1`, true),
        ];
      }
      return [
        GeoNavigationHelper.buildViewWant(`amapuri://poi?keywords=${encodedName}`),
        GeoNavigationHelper.buildViewWant(`https://uri.amap.com/search?keyword=${encodedName}`, true),
      ];
    }

    if (appId === 'baidu') {
      if (hasCoords) {
        return [
          GeoNavigationHelper.buildViewWant(`baidumap://map/direction?destination=latlng:${latitude},${longitude}|name:${encodedName}&coord_type=wgs84&mode=driving`),
          GeoNavigationHelper.buildViewWant(`https://api.map.baidu.com/direction?destination=latlng:${latitude},${longitude}|name:${encodedName}&mode=driving&output=html&coord_type=wgs84`, true),
        ];
      }
      return [
        GeoNavigationHelper.buildViewWant(`baidumap://map/geocoder?address=${encodedName}`),
        GeoNavigationHelper.buildViewWant(`https://api.map.baidu.com/geocoder?address=${encodedName}&output=html`, true),
      ];
    }

    if (appId === 'tencent') {
      if (hasCoords) {
        return [
          GeoNavigationHelper.buildViewWant(`qqmap://map/routeplan?type=drive&to=${encodedName}&tocoord=${latitude},${longitude}&referer=memora`),
          GeoNavigationHelper.buildViewWant(`https://apis.map.qq.com/uri/v1/routeplan?type=drive&to=${encodedName}&tocoord=${latitude},${longitude}&referer=memora`, true),
        ];
      }
      return [
        GeoNavigationHelper.buildViewWant(`qqmap://map/search?keyword=${encodedName}&referer=memora`),
        GeoNavigationHelper.buildViewWant(`https://apis.map.qq.com/uri/v1/search?keyword=${encodedName}&referer=memora`, true),
      ];
    }

    return [
      GeoNavigationHelper.buildViewWant(
        hasCoords ? `geo:${latitude},${longitude}?q=${encodedName}` : `geo:0,0?q=${encodedName}`
      ),
    ];
  }

  /**
   * Launch the specific navigation app chosen by the user from the Map Picker Sheet.
   */
  static async openSpecificMapApp(
    context: common.UIAbilityContext,
    appId: NavMapAppId,
    destinationName: string,
    latitude?: number,
    longitude?: number
  ): Promise<boolean> {
    const encodedName: string = encodeURIComponent(destinationName);
    const candidates: Want[] = GeoNavigationHelper.buildMapAppWants(
      appId,
      encodedName,
      latitude,
      longitude
    );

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
}
