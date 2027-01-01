package com.waytoairport

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Bundle
import kotlin.math.max
import kotlin.math.min

/**
 * 출국 당일(출발 6시간 전 ~ 이륙 시각)에 ReverseTimelineEngine이 산출한 4개 핵심 마일스톤
 * (외출 준비 -> 집 출발 -> 추천 공항버스 recBus 탑승 -> 인천공항 targetArrival 도착)을
 * Android 16 (API 36) Notification.ProgressStyle의 Segment와 Point로 구성하고,
 * 잠금화면·상태바 칩 카운트다운 및 [탑승권·QR 열기] 오프라인 보관함 직행 액션을 제공합니다.
 */
object LiveUpdateNotificationManager {
    const val NOTIFICATION_ID = 900
    private const val CHANNEL_ID = "way_to_airport_live_progress_v2"
    private const val LEGACY_CHANNEL_ID = "way_to_airport_live_ongoing"
    private const val REFRESH_ALARM_REQUEST_CODE = 9400

    private const val COLOR_COMPLETED = 0xFF3182F6.toInt()
    private const val COLOR_ACTIVE = 0xFF1B64DA.toInt()
    private const val COLOR_UPCOMING = 0xFFB8C4D4.toInt()

    fun sync(context: Context, nowMs: Long = System.currentTimeMillis()) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        ensureChannel(nm)

        val snapshot = SurfaceSnapshot.readFromFlutterPrefs(context)
        if (snapshot == null || snapshot.isExpired(nowMs)) {
            nm.cancel(NOTIFICATION_ID)
            cancelRefreshAlarm(context)
            return
        }

        // 다음 마일스톤 전환 및 위젯/알림 상태 갱신 알람 예약 (배너 OFF여도 홈 위젯 갱신을 위해 예약 유지)
        scheduleNextRefresh(context, snapshot, nowMs)

        if (!snapshot.ongoingBannerEnabled) {
            nm.cancel(NOTIFICATION_ID)
            return
        }

        val inDdayWindow = snapshot.isWithinDdaySixHourWindow(nowMs)
        val inDayBeforeWindow = snapshot.isWithinDayBeforeWindow(nowMs)

        if (!inDdayWindow && !inDayBeforeWindow) {
            nm.cancel(NOTIFICATION_ID)
            return
        }

        val presentation = snapshot.present(nowMs)
        val timelinePendingIntent = DeepLinkIntents.pendingIntent(
            context,
            DeepLinkIntents.ROUTE_TIMELINE,
            9101,
        )
        val vaultPendingIntent = DeepLinkIntents.pendingIntent(
            context,
            DeepLinkIntents.ROUTE_VAULT,
            9103,
        )
        val openVaultAction = Notification.Action.Builder(
            null,
            "탑승권·QR 열기",
            vaultPendingIntent,
        ).build()

        val builder = Notification.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_airport)
            .setContentTitle(presentation.liveNotificationTitle)
            .setContentText(presentation.liveNotificationBody)
            .setSubText("${snapshot.flightId} · ${snapshot.terminalCode}")
            .setContentIntent(timelinePendingIntent)
            .setOngoing(true)
            .setAutoCancel(false)
            .setOnlyAlertOnce(true)
            .setCategory(Notification.CATEGORY_PROGRESS)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setColor(COLOR_COMPLETED)
            .addAction(openVaultAction)

        if (inDdayWindow) {
            // 목표 시점까지 실시간 카운트다운 크로노미터 및 Promoted Live Update 요청
            builder.setWhen(presentation.nextTargetMs)
            builder.setShowWhen(true)
            builder.setUsesChronometer(true)
            builder.setChronometerCountDown(true)

            val extras = Bundle().apply {
                putBoolean("android.requestPromotedOngoing", true)
            }
            builder.addExtras(extras)

            if (Build.VERSION.SDK_INT >= 36) {
                applyAndroid16ProgressStyle(context, builder, snapshot, presentation, nowMs)
            } else {
                val (progress, maxProgress) = computeLinearProgress(snapshot, nowMs)
                builder.setProgress(maxProgress, progress, false)
            }
        } else {
            // 여행 전날(D-1: 출발 24시간 전 ~ 6시간 전) 요약 브리핑
            builder.setShowWhen(false)
            builder.setProgress(4, 1, false)
        }

        try {
            nm.notify(NOTIFICATION_ID, builder.build())
        } catch (_: SecurityException) {
            // POST_NOTIFICATIONS 미허용 기기에서는 조용히 무시
        }
    }

    private fun applyAndroid16ProgressStyle(
        context: Context,
        builder: Notification.Builder,
        snapshot: SurfaceSnapshot,
        presentation: SurfaceStagePresentation,
        nowMs: Long,
    ) {
        if (Build.VERSION.SDK_INT < 36) return

        // 상태바 알약(Status bar chip)용 짧은 핵심 텍스트 (예: "버스 18분", "출발 24분")
        builder.setShortCriticalText(presentation.shortChipText)

        // 출국 당일 타임라인 경계:
        // [t0: 출발 6시간 전] -> (Seg1) -> [t1: 외출 준비] -> (Seg2) -> [t2: 집 출발]
        // -> (Seg3) -> [t3: 추천 공항버스 recBus 탑승] -> (Seg4) -> [t4: 인천공항 targetArrival 도착]
        // -> (Seg5) -> [t5: 항공기 이륙]
        val boardingMilestoneMs = snapshot.activeBoardingMs
        val t0 = min(snapshot.flightDepartureMs - SurfaceSnapshot.SIX_HOURS_MS, snapshot.startPrepMs - 15L * 60_000L)
        val t1 = max(t0 + 60_000L, snapshot.startPrepMs)
        val t2 = max(t1 + 60_000L, snapshot.leaveHomeMs)
        val t3 = max(t2 + 60_000L, boardingMilestoneMs)
        val t4 = max(t3 + 60_000L, snapshot.targetArrivalMs)
        val t5 = max(t4 + 60_000L, snapshot.flightDepartureMs)

        val len1 = ((t1 - t0) / 60_000L).toInt().coerceAtLeast(1)
        val len2 = ((t2 - t1) / 60_000L).toInt().coerceAtLeast(1)
        val len3 = ((t3 - t2) / 60_000L).toInt().coerceAtLeast(1)
        val len4 = ((t4 - t3) / 60_000L).toInt().coerceAtLeast(1)
        val len5 = ((t5 - t4) / 60_000L).toInt().coerceAtLeast(1)

        val p1 = len1
        val p2 = p1 + len2
        val p3 = p2 + len3
        val p4 = p3 + len4
        val totalMax = p4 + len5

        val currentProgress = interpolateProgress(
            nowMs = nowMs,
            times = longArrayOf(t0, t1, t2, t3, t4, t5),
            positions = intArrayOf(0, p1, p2, p3, p4, totalMax),
        )

        val segLengths = intArrayOf(len1, len2, len3, len4, len5)
        val style = Notification.ProgressStyle()
            .setStyledByProgress(false)
            .setProgressIndeterminate(false)
            .setProgressTrackerIcon(Icon.createWithResource(context, R.drawable.ic_stat_airport))

        var cursor = 0
        for (idx in segLengths.indices) {
            val segEnd = cursor + segLengths[idx]
            val segColor = when {
                currentProgress >= segEnd -> COLOR_COMPLETED
                currentProgress > cursor || idx == presentation.stageIndex -> COLOR_ACTIVE
                else -> COLOR_UPCOMING
            }
            style.addProgressSegment(
                Notification.ProgressStyle.Segment(segLengths[idx])
                    .setId(idx + 1)
                    .setColor(segColor),
            )
            cursor = segEnd
        }

        // 4개 핵심 마일스톤 Point: 1.외출 준비, 2.집 출발, 3.추천 공항버스 탑승, 4.인천공항 도착
        val milestonePositions = intArrayOf(p1, p2, p3, p4)
        for (idx in milestonePositions.indices) {
            val pos = milestonePositions[idx]
            val pointColor = if (currentProgress >= pos) COLOR_COMPLETED else COLOR_UPCOMING
            style.addProgressPoint(
                Notification.ProgressStyle.Point(pos)
                    .setId(idx + 101)
                    .setColor(pointColor),
            )
        }

        style.setProgress(currentProgress.coerceIn(0, totalMax))
        builder.setStyle(style)
    }

    private fun computeLinearProgress(snapshot: SurfaceSnapshot, nowMs: Long): Pair<Int, Int> {
        val start = min(snapshot.flightDepartureMs - SurfaceSnapshot.SIX_HOURS_MS, snapshot.startPrepMs)
        val end = max(start + 60_000L, snapshot.flightDepartureMs)
        val ratio = ((nowMs - start).toDouble() / (end - start).toDouble()).coerceIn(0.0, 1.0)
        return Pair((ratio * 1000).toInt(), 1000)
    }

    private fun interpolateProgress(nowMs: Long, times: LongArray, positions: IntArray): Int {
        if (nowMs <= times.first()) return 0
        if (nowMs >= times.last()) return positions.last()
        for (i in 0 until times.size - 1) {
            val startT = times[i]
            val endT = times[i + 1]
            if (nowMs in startT..endT) {
                val span = (endT - startT).coerceAtLeast(1L)
                val frac = (nowMs - startT).toDouble() / span.toDouble()
                val posSpan = positions[i + 1] - positions[i]
                return positions[i] + (frac * posSpan).toInt()
            }
        }
        return positions.last()
    }

    private fun ensureChannel(nm: NotificationManager) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        // 이전 버전 채널이 남아 있다면 정리
        try {
            nm.deleteNotificationChannel(LEGACY_CHANNEL_ID)
        } catch (_: Throwable) {
        }

        val existing = nm.getNotificationChannel(CHANNEL_ID)
        if (existing != null) return

        val channel = NotificationChannel(
            CHANNEL_ID,
            "출국 당일 실시간 진행 브리핑",
            NotificationManager.IMPORTANCE_DEFAULT,
        ).apply {
            description = "출국 당일 4단계 진행 바, 남은 시간, 탑승권 보관함 바로가기를 잠금화면에 무음으로 표시합니다."
            setSound(null, null)
            enableVibration(false)
            setShowBadge(false)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        nm.createNotificationChannel(channel)
    }

    private fun scheduleNextRefresh(context: Context, snapshot: SurfaceSnapshot, nowMs: Long) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val ddayStart = min(snapshot.flightDepartureMs - SurfaceSnapshot.SIX_HOURS_MS, snapshot.startPrepMs)
        val dayBeforeStart = snapshot.flightDepartureMs - SurfaceSnapshot.TWENTY_FOUR_HOURS_MS

        val boundaries = longArrayOf(
            dayBeforeStart,
            ddayStart,
            snapshot.startPrepMs,
            snapshot.leaveHomeMs,
            snapshot.recBusMs,
            snapshot.activeBoardingMs,
            snapshot.targetArrivalMs,
            snapshot.flightDepartureMs + 2_000L,
        ).filter { it > nowMs + 5_000L }

        val periodicTick = when {
            snapshot.isWithinDdaySixHourWindow(nowMs) -> nowMs + 3L * 60_000L
            snapshot.isWithinDayBeforeWindow(nowMs) -> nowMs + 15L * 60_000L
            else -> Long.MAX_VALUE
        }

        val nextBoundary = boundaries.minOrNull() ?: Long.MAX_VALUE
        val triggerAt = min(periodicTick, nextBoundary)
        if (triggerAt == Long.MAX_VALUE) {
            cancelRefreshAlarm(context)
            return
        }

        val pi = refreshPendingIntent(context)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && am.canScheduleExactAlarms()) {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pi)
            } else {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pi)
            }
        } catch (_: SecurityException) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pi)
        }
    }

    private fun cancelRefreshAlarm(context: Context) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        am.cancel(refreshPendingIntent(context))
    }

    private fun refreshPendingIntent(context: Context): PendingIntent {
        val intent = Intent(context, WayToAirportSurfaceReceiver::class.java).apply {
            action = WayToAirportSurfaceReceiver.ACTION_REFRESH_SURFACES
        }
        return PendingIntent.getBroadcast(
            context,
            REFRESH_ALARM_REQUEST_CODE,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
