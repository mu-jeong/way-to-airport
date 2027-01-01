package com.waytoairport

import android.content.Context
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.math.max
import kotlin.math.min

data class SurfaceStagePresentation(
    val stageIndex: Int,
    val nextTargetMs: Long,
    val liveNotificationTitle: String,
    val liveNotificationBody: String,
    val shortChipText: String,
    val widgetHeadline: String,
    val widgetSubline: String,
)

data class SurfaceSnapshot(
    val ongoingBannerEnabled: Boolean,
    val flightId: String,
    val airline: String,
    val destination: String,
    val terminalCode: String,
    val checkinCounter: String,
    val transportMode: String,
    val busNo: String,
    val transportShortLabel: String,
    val transportActionLabel: String,
    val startPrepMs: Long,
    val leaveHomeMs: Long,
    val recBusMs: Long,
    val activeBoardingMs: Long,
    val targetArrivalMs: Long,
    val flightDepartureMs: Long,
    val startPrepHm: String,
    val leaveHomeHm: String,
    val recBusHm: String,
    val activeBoardingHm: String,
    val targetArrivalHm: String,
    val flightDepartureHm: String,
    val widgetScheduleSummary: String,
    val undoneChecklistCount: Int,
    val totalChecklistCount: Int,
    val hasBoardingPass: Boolean,
    val vaultDocCount: Int,
    val bestGateText: String,
) {
    val isBus: Boolean
        get() = transportMode.equals("bus", ignoreCase = true)

    fun isExpired(nowMs: Long): Boolean = nowMs >= flightDepartureMs

    /** 출국 당일(이륙 6시간 전 ~ 이륙 시각, 또는 외출 준비 시각 이후) 여부 */
    fun isWithinDdaySixHourWindow(nowMs: Long): Boolean {
        if (isExpired(nowMs)) return false
        val sixHoursBeforeFlight = flightDepartureMs - SIX_HOURS_MS
        val windowStart = min(sixHoursBeforeFlight, startPrepMs)
        return nowMs >= windowStart
    }

    /** 여행 전날(이륙 24시간 전 ~ 6시간 전) 여부 */
    fun isWithinDayBeforeWindow(nowMs: Long): Boolean {
        if (isExpired(nowMs)) return false
        val untilFlight = flightDepartureMs - nowMs
        return untilFlight in 1..TWENTY_FOUR_HOURS_MS && !isWithinDdaySixHourWindow(nowMs)
    }

    fun present(nowMs: Long): SurfaceStagePresentation {
        val boardingMs = activeBoardingMs
        val boardingHm = activeBoardingHm
        val arrivalMs = max(boardingMs + 60_000L, targetArrivalMs)
        val transportTarget = if (isBus) "공항버스 탑승" else "공항철도 탑승"
        val widgetTransportShort = if (isBus) "버스 탑승" else "전철 탑승"

        return when {
            !isWithinDdaySixHourWindow(nowMs) && nowMs < startPrepMs -> {
                val untilLeave = leaveHomeMs - nowMs
                val dDays = (untilLeave / TWENTY_FOUR_HOURS_MS).toInt()
                val headline = if (untilLeave >= TWENTY_FOUR_HOURS_MS) {
                    "D-${max(1, dDays)} · $leaveHomeHm 집 출발"
                } else {
                    "집 출발 · ${formatRemainingKorean(untilLeave)} 남음"
                }
                SurfaceStagePresentation(
                    stageIndex = 0,
                    nextTargetMs = leaveHomeMs,
                    liveNotificationTitle = "$leaveHomeHm 집 출발 (${formatRemainingKorean(untilLeave)} 전)",
                    liveNotificationBody = "$widgetScheduleSummary · $bestGateText",
                    shortChipText = "출발 ${formatChipRemaining(untilLeave)}",
                    widgetHeadline = headline,
                    widgetSubline = widgetScheduleSummary,
                )
            }

            nowMs < startPrepMs -> {
                val diff = startPrepMs - nowMs
                val rem = formatRemainingKorean(diff)
                SurfaceStagePresentation(
                    stageIndex = 0,
                    nextTargetMs = startPrepMs,
                    liveNotificationTitle = "외출 준비까지 $rem 남음",
                    liveNotificationBody = "$startPrepHm 준비 시작 → $leaveHomeHm 집 출발 · $transportShortLabel $boardingHm",
                    shortChipText = "준비 ${formatChipRemaining(diff)}",
                    widgetHeadline = "외출 준비 · $rem 남음",
                    widgetSubline = widgetScheduleSummary,
                )
            }

            nowMs < leaveHomeMs -> {
                val diff = leaveHomeMs - nowMs
                val rem = formatRemainingKorean(diff)
                SurfaceStagePresentation(
                    stageIndex = 1,
                    nextTargetMs = leaveHomeMs,
                    liveNotificationTitle = "집 출발까지 $rem 남음",
                    liveNotificationBody = "$leaveHomeHm 집 출발 → $boardingHm $transportShortLabel 탑승 · 여권·보조배터리 확인",
                    shortChipText = "출발 ${formatChipRemaining(diff)}",
                    widgetHeadline = "집 출발 · $rem 남음",
                    widgetSubline = widgetScheduleSummary,
                )
            }

            nowMs < boardingMs -> {
                val diff = boardingMs - nowMs
                val rem = formatRemainingKorean(diff)
                val chipPrefix = if (isBus) "버스" else "전철"
                SurfaceStagePresentation(
                    stageIndex = 2,
                    nextTargetMs = boardingMs,
                    liveNotificationTitle = "${transportTarget}까지 $rem 남음",
                    liveNotificationBody = "$boardingHm $transportShortLabel 탑승 → $targetArrivalHm 인천공항 $terminalCode 도착 예정",
                    shortChipText = "$chipPrefix ${formatChipRemaining(diff)}",
                    widgetHeadline = "$widgetTransportShort · $rem 남음",
                    widgetSubline = widgetScheduleSummary,
                )
            }

            nowMs < arrivalMs -> {
                val diff = arrivalMs - nowMs
                val rem = formatRemainingKorean(diff)
                SurfaceStagePresentation(
                    stageIndex = 3,
                    nextTargetMs = arrivalMs,
                    liveNotificationTitle = "인천공항 도착까지 $rem 남음",
                    liveNotificationBody = "$targetArrivalHm 인천공항 $terminalCode 도착 예정 · $flightId ($flightDepartureHm 이륙) · $bestGateText",
                    shortChipText = "도착 ${formatChipRemaining(diff)}",
                    widgetHeadline = "공항 도착 · $rem 남음",
                    widgetSubline = "$targetArrivalHm $terminalCode 도착 · $flightDepartureHm 이륙",
                )
            }

            else -> {
                val diff = (flightDepartureMs - nowMs).coerceAtLeast(0L)
                val rem = formatRemainingKorean(diff)
                SurfaceStagePresentation(
                    stageIndex = 4,
                    nextTargetMs = flightDepartureMs,
                    liveNotificationTitle = "항공기 이륙까지 $rem 남음",
                    liveNotificationBody = "인천공항 $terminalCode 카운터 $checkinCounter · $bestGateText",
                    shortChipText = "이륙 ${formatChipRemaining(diff)}",
                    widgetHeadline = "이륙 · $rem 남음",
                    widgetSubline = "인천공항 $terminalCode · 카운터 $checkinCounter",
                )
            }
        }
    }

    companion object {
        private const val FLUTTER_PREFS_NAME = "FlutterSharedPreferences"
        private const val KEY_SNAPSHOT = "flutter.way_to_airport_surface_snapshot_v1"
        private const val KEY_RAW_PLAN = "flutter.way_to_airport_trip_plan_v1"

        const val SIX_HOURS_MS = 6L * 3600_000L
        const val TWENTY_FOUR_HOURS_MS = 24L * 3600_000L

        /** Flutter의 shared_preferences가 기록한 FlutterSharedPreferences.xml을 읽기 전용으로 파싱합니다. */
        fun readFromFlutterPrefs(context: Context): SurfaceSnapshot? {
            val prefs = context.getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
            val snapshotRaw = prefs.getString(KEY_SNAPSHOT, null)
            if (!snapshotRaw.isNullOrBlank()) {
                parseSnapshotJson(snapshotRaw)?.let { return it }
            }

            val planRaw = prefs.getString(KEY_RAW_PLAN, null)
            if (!planRaw.isNullOrBlank()) {
                return parseFallbackTripPlanJson(planRaw)
            }
            return null
        }

        fun parseSnapshotJson(rawJson: String): SurfaceSnapshot? {
            return try {
                val obj = JSONObject(rawJson)
                if (!obj.optBoolean("hasActivePlan", false)) return null
                val flightDepMs = obj.optLong("flightDepartureMs", 0L)
                if (flightDepMs <= 0L) return null

                val recBusMs = obj.optLong("recBusMs", 0L)
                val activeBoardingMs = obj.optLong("activeBoardingMs", recBusMs)
                val targetArrivalMs = obj.optLong("targetArrivalMs", flightDepMs - 3 * 3600_000L)
                val leaveHomeMs = obj.optLong("leaveHomeMs", activeBoardingMs - 12 * 60_000L)
                val startPrepMs = obj.optLong("startPrepMs", leaveHomeMs - 3600_000L)

                SurfaceSnapshot(
                    ongoingBannerEnabled = obj.optBoolean("ongoingBannerEnabled", true),
                    flightId = obj.optString("flightId", "출국편"),
                    airline = obj.optString("airline", "항공사"),
                    destination = obj.optString("destination", "해외출국"),
                    terminalCode = obj.optString("terminalCode", "T1"),
                    checkinCounter = obj.optString("checkinCounter", "미정"),
                    transportMode = obj.optString("transportMode", "bus"),
                    busNo = obj.optString("busNo", ""),
                    transportShortLabel = obj.optString("transportShortLabel", "공항버스"),
                    transportActionLabel = obj.optString("transportActionLabel", "공항버스 탑승"),
                    startPrepMs = startPrepMs,
                    leaveHomeMs = leaveHomeMs,
                    recBusMs = if (recBusMs > 0L) recBusMs else activeBoardingMs,
                    activeBoardingMs = activeBoardingMs,
                    targetArrivalMs = targetArrivalMs,
                    flightDepartureMs = flightDepMs,
                    startPrepHm = obj.optString("startPrepHm", formatHm(startPrepMs)),
                    leaveHomeHm = obj.optString("leaveHomeHm", formatHm(leaveHomeMs)),
                    recBusHm = obj.optString("recBusHm", formatHm(recBusMs)),
                    activeBoardingHm = obj.optString("activeBoardingHm", formatHm(activeBoardingMs)),
                    targetArrivalHm = obj.optString("targetArrivalHm", formatHm(targetArrivalMs)),
                    flightDepartureHm = obj.optString("flightDepartureHm", formatHm(flightDepMs)),
                    widgetScheduleSummary = obj.optString(
                        "widgetScheduleSummary",
                        "${formatHm(leaveHomeMs)} 집 출발 · 공항버스 ${formatHm(activeBoardingMs)}",
                    ),
                    undoneChecklistCount = obj.optInt("undoneChecklistCount", 0),
                    totalChecklistCount = obj.optInt("totalChecklistCount", 0),
                    hasBoardingPass = obj.optBoolean("hasBoardingPass", false),
                    vaultDocCount = obj.optInt("vaultDocCount", 0),
                    bestGateText = obj.optString("bestGateText", "인천공항"),
                )
            } catch (_: Throwable) {
                null
            }
        }

        /** 스냅샷 생성 이전 저장본(way_to_airport_trip_plan_v1)만 있을 때의 호환 파서 */
        private fun parseFallbackTripPlanJson(rawPlanJson: String): SurfaceSnapshot? {
            return try {
                val root = JSONObject(rawPlanJson)
                val flight = root.getJSONObject("flight")
                val origin = root.getJSONObject("origin")
                val stop = origin.getJSONObject("matchedStop")

                val depIso = flight.getString("departureDateTime")
                val flightDepMs = parseIsoToEpochMs(depIso) ?: return null
                val terminalCode = if (flight.optString("terminal", "T1").contains("2")) "T2" else "T1"
                val bufferMin = root.optInt("arrivalBufferMinutes", 180)
                val walkMin = origin.optInt("walkMinutes", 7)
                val mode = root.optString("transportMode", "bus")
                val isBus = mode.equals("bus", ignoreCase = true)

                val rideMin = if (isBus) {
                    if (root.has("customBusRideMinutes") && !root.isNull("customBusRideMinutes")) {
                        root.optInt("customBusRideMinutes", 65)
                    } else if (terminalCode == "T2") {
                        stop.optInt("rideMinT2", 75)
                    } else {
                        stop.optInt("rideMinT1", 60)
                    }
                } else {
                    if (terminalCode == "T2") stop.optInt("subwayRideMinT2", 65) else stop.optInt("subwayRideMinT1", 58)
                }

                val targetArrivalMs = flightDepMs - bufferMin * 60_000L
                val boardingMs = targetArrivalMs - rideMin * 60_000L
                val leaveHomeMs = boardingMs - (walkMin + 5) * 60_000L
                val fiveHoursBefore = flightDepMs - 5L * 3600_000L
                val oneHourBeforeLeave = leaveHomeMs - 3600_000L
                val startPrepMs = min(fiveHoursBefore, oneHourBeforeLeave)

                val busNo = stop.optString("busNo", "")
                val subwayStation = stop.optString("subwayStation", "공항철도")
                val shortTransport = if (isBus) "${busNo}번 버스" else "$subwayStation 전철"
                val leaveHm = formatHm(leaveHomeMs)
                val boardHm = formatHm(boardingMs)

                val checklistArr = root.optJSONArray("checklist")
                var undone = 0
                val total = checklistArr?.length() ?: 0
                if (checklistArr != null) {
                    for (i in 0 until total) {
                        val item = checklistArr.optJSONObject(i)
                        if (item != null && !item.optBoolean("isDone", false)) {
                            undone++
                        }
                    }
                }

                val bpPath = root.optString("boardingPassImagePath", "")
                val hasBp = bpPath.isNotBlank() && File(bpPath).exists()
                val entryDocsCount = root.optJSONArray("entryDocuments")?.length() ?: 0

                SurfaceSnapshot(
                    ongoingBannerEnabled = root.optBoolean("ongoingBannerEnabled", true),
                    flightId = flight.optString("flightId", "출국편"),
                    airline = flight.optString("airline", "항공사"),
                    destination = flight.optString("destination", "해외출국"),
                    terminalCode = terminalCode,
                    checkinCounter = flight.optString("checkinCounter", "미정"),
                    transportMode = mode,
                    busNo = busNo,
                    transportShortLabel = shortTransport,
                    transportActionLabel = if (isBus) "공항버스 탑승" else "공항철도 탑승",
                    startPrepMs = startPrepMs,
                    leaveHomeMs = leaveHomeMs,
                    recBusMs = boardingMs,
                    activeBoardingMs = boardingMs,
                    targetArrivalMs = targetArrivalMs,
                    flightDepartureMs = flightDepMs,
                    startPrepHm = formatHm(startPrepMs),
                    leaveHomeHm = leaveHm,
                    recBusHm = boardHm,
                    activeBoardingHm = boardHm,
                    targetArrivalHm = formatHm(targetArrivalMs),
                    flightDepartureHm = formatHm(flightDepMs),
                    widgetScheduleSummary = "$leaveHm 집 출발 · $shortTransport $boardHm",
                    undoneChecklistCount = undone,
                    totalChecklistCount = total,
                    hasBoardingPass = hasBp,
                    vaultDocCount = (if (hasBp) 1 else 0) + entryDocsCount,
                    bestGateText = "인천공항 $terminalCode",
                )
            } catch (_: Throwable) {
                null
            }
        }

        private fun parseIsoToEpochMs(iso: String): Long? {
            val patterns = listOf(
                "yyyy-MM-dd'T'HH:mm:ss.SSS",
                "yyyy-MM-dd'T'HH:mm:ss",
                "yyyy-MM-dd'T'HH:mm",
            )
            val trimmed = iso.removeSuffix("Z").let {
                if (it.contains('.') && it.substringAfter('.').length > 3) {
                    it.substringBefore('.') + "." + it.substringAfter('.').take(3)
                } else {
                    it
                }
            }
            for (pattern in patterns) {
                try {
                    val sdf = SimpleDateFormat(pattern, Locale.US)
                    val parsed = sdf.parse(trimmed)
                    if (parsed != null) return parsed.time
                } catch (_: Throwable) {
                }
            }
            return null
        }

        fun formatHm(epochMs: Long): String {
            return SimpleDateFormat("HH:mm", Locale.KOREA).format(Date(epochMs))
        }

        fun formatRemainingKorean(diffMs: Long): String {
            val totalMinutes = ((diffMs + 59_999L) / 60_000L).coerceAtLeast(0L)
            if (totalMinutes <= 1L) return "1분"
            val hours = totalMinutes / 60L
            val mins = totalMinutes % 60L
            return when {
                hours > 0L && mins > 0L -> "${hours}시간 ${mins}분"
                hours > 0L -> "${hours}시간"
                else -> "${mins}분"
            }
        }

        fun formatChipRemaining(diffMs: Long): String {
            val totalMinutes = ((diffMs + 59_999L) / 60_000L).coerceAtLeast(0L)
            if (totalMinutes <= 1L) return "1분"
            val hours = totalMinutes / 60L
            val mins = totalMinutes % 60L
            return if (hours > 0L) "${hours}시간" else "${mins}분"
        }
    }
}
