package com.timeeternal.memora.services.platform

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Geocoder
import android.net.Uri
import android.os.Build
import androidx.exifinterface.media.ExifInterface
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.Locale
import kotlin.math.PI
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

data class PhotoExifLocation(
    val latitude: Double,
    val longitude: Double,
    val takenAt: String? = null,
    val placeName: String,
    val businessDistrict: String,
    val fullAddress: String
)

data class ResolvedAddress(
    val placeName: String,
    val businessDistrict: String,
    val fullAddress: String
)

data class ForwardGeocodedPlace(
    val placeName: String,
    val businessDistrict: String,
    val fullAddress: String,
    val latitude: Double,
    val longitude: Double
)

data class ParsedExifTime(val formatted: String, val friendlyLabel: String)

data class ExifPhotoMetadata(
    val exifLocation: PhotoExifLocation? = null,
    val exifTime: ParsedExifTime? = null
)

data class GpsSnapshot(
    val latitude: Double,
    val longitude: Double,
    val resolvedAddress: ResolvedAddress? = null
)

data class NavAppOption(
    val id: String,
    val name: String,
    val subtitle: String,
    val installed: Boolean
)

private const val EARTH_RADIUS_METERS = 6371000.0

object GeoNavigationHelper {
    fun computeDistanceMeters(lat1: Double, lng1: Double, lat2: Double, lng2: Double): Int {
        val rad = PI / 180.0
        val dLat = (lat2 - lat1) * rad
        val dLng = (lng2 - lng1) * rad
        val a = sin(dLat / 2) * sin(dLat / 2) +
            cos(lat1 * rad) * cos(lat2 * rad) * sin(dLng / 2) * sin(dLng / 2)
        val c = 2 * atan2(sqrt(a), sqrt(1 - a))
        return (EARTH_RADIUS_METERS * c).roundToInt()
    }

    fun formatExifDateTime(raw: String?): ParsedExifTime? {
        val s = raw?.trim().orEmpty()
        if (s.length < 10) return null
        val m = Regex("(\\d{4})[:\\-/](\\d{2})[:\\-/](\\d{2})(?:[T\\s]+(\\d{2}):(\\d{2}))?").find(s) ?: return null
        val y = m.groupValues[1].toIntOrNull() ?: return null
        val mo = m.groupValues[2].toIntOrNull() ?: return null
        val d = m.groupValues[3].toIntOrNull() ?: return null
        val hh = m.groupValues[4].toIntOrNull() ?: 0
        val mm = m.groupValues[5].toIntOrNull() ?: 0
        val date = runCatching { LocalDate.of(y, mo, d) }.getOrNull() ?: return null
        val formatted = if (m.groupValues[4].isNotEmpty()) {
            LocalDateTime.of(y, mo, d, hh, mm).format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm"))
        } else {
            date.format(DateTimeFormatter.ofPattern("yyyy-MM-dd"))
        }
        val holiday = when {
            mo == 1 && d == 1 -> "元旦"
            mo == 5 && d in 1..5 -> "五一假期"
            mo == 10 && d in 1..7 -> "国庆假期"
            else -> {
                val days = ChronoUnit.DAYS.between(date, LocalDate.now())
                when {
                    days == 0L -> "今天拍摄"
                    days == 1L -> "昨天拍摄"
                    days in 2..7 -> "${days}天前"
                    else -> ""
                }
            }
        }
        val friendly = if (holiday.isNotEmpty()) "$formatted · $holiday" else formatted
        return ParsedExifTime(formatted, friendly)
    }

    @Suppress("DEPRECATION")
    suspend fun reverseGeocode(context: Context, latitude: Double, longitude: Double): ResolvedAddress =
        withContext(Dispatchers.IO) {
            val latHem = if (latitude >= 0) "N" else "S"
            val lngHem = if (longitude >= 0) "E" else "W"
            val fallbackCoord = String.format(Locale.US, "%.4f°%s, %.4f°%s", kotlin.math.abs(latitude), latHem, kotlin.math.abs(longitude), lngHem)
            if (!Geocoder.isPresent()) {
                return@withContext ResolvedAddress("拍摄地 ($fallbackCoord)", "照片定位", fallbackCoord)
            }
            runCatching {
                val geocoder = Geocoder(context, Locale.CHINA)
                val list = geocoder.getFromLocation(latitude, longitude, 1)
                val addr = list?.firstOrNull()
                if (addr != null) {
                    val city = addr.locality.orEmpty().ifEmpty { addr.adminArea.orEmpty() }
                    val district = addr.subLocality.orEmpty().ifEmpty { city }
                    val road = addr.thoroughfare.orEmpty()
                    val feature = addr.featureName.orEmpty().takeIf { !it.matches(Regex("^\\d+$")) }.orEmpty()
                    val full = addr.getAddressLine(0).orEmpty().removePrefix("中国")
                    val shortPlace = when {
                        feature.isNotEmpty() && district.isNotEmpty() && !feature.contains(district) -> "$district·$feature"
                        road.isNotEmpty() -> "$district$road"
                        full.isNotEmpty() -> full.take(20)
                        district.isNotEmpty() -> district
                        else -> "拍摄地 ($fallbackCoord)"
                    }
                    val bd = district.ifEmpty { city.ifEmpty { "照片定位" } }
                    ResolvedAddress(shortPlace, bd, full.ifEmpty { shortPlace })
                } else {
                    ResolvedAddress("拍摄地 ($fallbackCoord)", "照片定位", fallbackCoord)
                }
            }.getOrDefault(ResolvedAddress("拍摄地 ($fallbackCoord)", "照片定位", fallbackCoord))
        }

    @Suppress("DEPRECATION")
    suspend fun forwardGeocode(context: Context, placeQuery: String): ForwardGeocodedPlace? =
        withContext(Dispatchers.IO) {
            if (placeQuery.isBlank() || !Geocoder.isPresent()) return@withContext null
            runCatching {
                val geocoder = Geocoder(context, Locale.CHINA)
                val addr = geocoder.getFromLocationName(placeQuery, 1)?.firstOrNull() ?: return@runCatching null
                val district = addr.subLocality.orEmpty().ifEmpty { addr.locality.orEmpty() }.ifEmpty { placeQuery }
                val full = addr.getAddressLine(0).orEmpty().removePrefix("中国").ifEmpty { placeQuery }
                ForwardGeocodedPlace(placeQuery, district, full, addr.latitude, addr.longitude)
            }.getOrNull()
        }

    suspend fun extractExifMetadata(context: Context, file: File): ExifPhotoMetadata =
        withContext(Dispatchers.IO) {
            runCatching {
                val exif = ExifInterface(file.absolutePath)
                val rawTime = exif.getAttribute(ExifInterface.TAG_DATETIME_ORIGINAL)
                    ?: exif.getAttribute(ExifInterface.TAG_DATETIME)
                val parsedTime = formatExifDateTime(rawTime)
                val latLong = exif.latLong
                val exifLoc = if (latLong != null && latLong.size == 2 && (latLong[0] != 0.0 || latLong[1] != 0.0)) {
                    val resolved = reverseGeocode(context, latLong[0], latLong[1])
                    PhotoExifLocation(
                        latitude = latLong[0],
                        longitude = latLong[1],
                        takenAt = parsedTime?.formatted,
                        placeName = resolved.placeName,
                        businessDistrict = resolved.businessDistrict,
                        fullAddress = resolved.fullAddress
                    )
                } else null
                ExifPhotoMetadata(exifLoc, parsedTime)
            }.getOrDefault(ExifPhotoMetadata())
        }

    private fun isPackageInstalled(context: Context, pkg: String): Boolean = runCatching {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            context.packageManager.getPackageInfo(pkg, PackageManager.PackageInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            context.packageManager.getPackageInfo(pkg, 0)
        }
        true
    }.getOrDefault(false)

    fun getAvailableMapApps(context: Context): List<NavAppOption> = listOf(
        NavAppOption("amap", "高德地图", "实时路况与步行/驾车导航", isPackageInstalled(context, "com.autonavi.minimap")),
        NavAppOption("baidu", "百度地图", "公交/驾车路线规划", isPackageInstalled(context, "com.baidu.BaiduMap")),
        NavAppOption("tencent", "腾讯地图", "微信生态无缝路线", isPackageInstalled(context, "com.tencent.map")),
        NavAppOption("system_geo", "系统默认地图", "使用手机默认地图应用打开", true)
    )

    fun openMapApp(context: Context, appId: String, label: String, lat: Double?, lng: Double?): Boolean {
        val encLabel = Uri.encode(label)
        val uriStr = when (appId) {
            "amap" -> if (lat != null && lng != null) {
                "androidamap://navi?sourceApplication=Memora&poiname=$encLabel&lat=$lat&lon=$lng&dev=0"
            } else {
                "androidamap://poi?sourceApplication=Memora&keywords=$encLabel&dev=0"
            }
            "baidu" -> if (lat != null && lng != null) {
                "baidumap://map/direction?destination=name:$encLabel|latlng:$lat,$lng&coord_type=wgs84&mode=driving&src=Memora"
            } else {
                "baidumap://map/geocoder?address=$encLabel&src=Memora"
            }
            "tencent" -> if (lat != null && lng != null) {
                "qqmap://map/routeplan?type=drive&to=$encLabel&tocoord=$lat,$lng&referer=Memora"
            } else {
                "qqmap://map/search?keyword=$encLabel&referer=Memora"
            }
            else -> if (lat != null && lng != null) {
                "geo:$lat,$lng?q=$lat,$lng($encLabel)"
            } else {
                "geo:0,0?q=$encLabel"
            }
        }
        return runCatching {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(uriStr)).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
            true
        }.getOrDefault(false)
    }
}
