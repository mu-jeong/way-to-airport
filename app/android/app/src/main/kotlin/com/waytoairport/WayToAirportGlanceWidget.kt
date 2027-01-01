package com.waytoairport

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider

/**
 * 공항가는길 4x2 홈 화면 위젯 (Jetpack Glance)
 * - FlutterSharedPreferences.xml을 읽기 전용으로 파싱하여 별도 DB 없이 동기화
 * - 좌측: 다음 행동 + 남은 시간 및 역산 요약 (예: "10:15 집 출발 · 6009번 버스 10:32")
 * - 우측: 원탭 [체크리스트] / [탑승권 보관함] 딥링크 버튼
 */
class WayToAirportGlanceWidget : GlanceAppWidget() {

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val nowMs = System.currentTimeMillis()
        val snapshot = SurfaceSnapshot.readFromFlutterPrefs(context)
            ?.takeUnless { it.isExpired(nowMs) }

        provideContent {
            if (snapshot == null) {
                EmptyTripWidgetContent(context)
            } else {
                ActiveTripWidgetContent(context, snapshot, nowMs)
            }
        }
    }
}

class WayToAirportWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = WayToAirportGlanceWidget()
}

private val CardBg = ColorProvider(Color(0xFF161D27))
private val SubtlePillBg = ColorProvider(Color(0xFF232E3E))
private val PrimaryBlueBg = ColorProvider(Color(0xFF3182F6))
private val TextPrimary = ColorProvider(Color(0xFFF9FAFB))
private val TextSecondary = ColorProvider(Color(0xFFB6C2D2))
private val TextAccent = ColorProvider(Color(0xFF7CC0FF))
private val ButtonTextWhite = ColorProvider(Color(0xFFFFFFFF))

@Composable
private fun ActiveTripWidgetContent(
    context: Context,
    snapshot: SurfaceSnapshot,
    nowMs: Long,
) {
    val presentation = snapshot.present(nowMs)
    val openTimeline = actionStartActivity(
        DeepLinkIntents.activityIntent(context, DeepLinkIntents.ROUTE_TIMELINE),
    )
    val openChecklist = actionStartActivity(
        DeepLinkIntents.activityIntent(context, DeepLinkIntents.ROUTE_CHECKLIST),
    )
    val openVault = actionStartActivity(
        DeepLinkIntents.activityIntent(context, DeepLinkIntents.ROUTE_VAULT),
    )

    val checklistLabel = if (snapshot.undoneChecklistCount > 0) {
        "체크리스트 ${snapshot.undoneChecklistCount}"
    } else {
        "체크리스트 ✓"
    }
    val vaultLabel = if (snapshot.vaultDocCount > 0) {
        "탑승권 보관함 (${snapshot.vaultDocCount})"
    } else {
        "탑승권 보관함"
    }

    Row(
        modifier = GlanceModifier
            .fillMaxSize()
            .cornerRadius(22.dp)
            .background(CardBg)
            .padding(horizontal = 14.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        // 좌측 영역: 항공편 배지 + 다음 행동 & 남은 시간 + 역산 시간표 요약
        Column(
            modifier = GlanceModifier
                .defaultWeight()
                .fillMaxHeight()
                .clickable(openTimeline),
            verticalAlignment = Alignment.CenterVertically,
            horizontalAlignment = Alignment.Start,
        ) {
            Text(
                text = "✈ ${snapshot.flightId} · ${snapshot.terminalCode} (${snapshot.flightDepartureHm} 이륙)",
                maxLines = 1,
                style = TextStyle(
                    color = TextAccent,
                    fontSize = 11.5.sp,
                    fontWeight = FontWeight.Bold,
                ),
            )
            Spacer(modifier = GlanceModifier.height(4.dp))
            Text(
                text = presentation.widgetHeadline,
                maxLines = 1,
                style = TextStyle(
                    color = TextPrimary,
                    fontSize = 15.5.sp,
                    fontWeight = FontWeight.Bold,
                ),
            )
            Spacer(modifier = GlanceModifier.height(4.dp))
            Text(
                text = presentation.widgetSubline,
                maxLines = 2,
                style = TextStyle(
                    color = TextSecondary,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Medium,
                ),
            )
        }

        Spacer(modifier = GlanceModifier.width(10.dp))

        // 우측 영역: 원탭 [체크리스트] & [탑승권 보관함] 딥링크 버튼
        Column(
            modifier = GlanceModifier
                .width(114.dp)
                .fillMaxHeight(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalAlignment = Alignment.End,
        ) {
            Box(
                modifier = GlanceModifier
                    .fillMaxWidth()
                    .defaultWeight()
                    .cornerRadius(12.dp)
                    .background(SubtlePillBg)
                    .clickable(openChecklist)
                    .padding(horizontal = 8.dp, vertical = 6.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = checklistLabel,
                    maxLines = 1,
                    style = TextStyle(
                        color = TextPrimary,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Bold,
                    ),
                )
            }

            Spacer(modifier = GlanceModifier.height(6.dp))

            Box(
                modifier = GlanceModifier
                    .fillMaxWidth()
                    .defaultWeight()
                    .cornerRadius(12.dp)
                    .background(PrimaryBlueBg)
                    .clickable(openVault)
                    .padding(horizontal = 8.dp, vertical = 6.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = vaultLabel,
                    maxLines = 1,
                    style = TextStyle(
                        color = ButtonTextWhite,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Bold,
                    ),
                )
            }
        }
    }
}

@Composable
private fun EmptyTripWidgetContent(context: Context) {
    val openApp = actionStartActivity(
        DeepLinkIntents.activityIntent(context, DeepLinkIntents.ROUTE_TIMELINE),
    )

    Row(
        modifier = GlanceModifier
            .fillMaxSize()
            .cornerRadius(22.dp)
            .background(CardBg)
            .clickable(openApp)
            .padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(
            modifier = GlanceModifier.defaultWeight(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalAlignment = Alignment.Start,
        ) {
            Text(
                text = "공항가는길",
                maxLines = 1,
                style = TextStyle(
                    color = TextAccent,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold,
                ),
            )
            Spacer(modifier = GlanceModifier.height(3.dp))
            Text(
                text = "출국 일정을 등록해 보세요",
                maxLines = 1,
                style = TextStyle(
                    color = TextPrimary,
                    fontSize = 15.sp,
                    fontWeight = FontWeight.Bold,
                ),
            )
            Spacer(modifier = GlanceModifier.height(2.dp))
            Text(
                text = "집 출발 시각 · 공항버스 시간표 · 탑승권 보관",
                maxLines = 1,
                style = TextStyle(
                    color = TextSecondary,
                    fontSize = 11.5.sp,
                    fontWeight = FontWeight.Normal,
                ),
            )
        }

        Spacer(modifier = GlanceModifier.width(10.dp))

        Box(
            modifier = GlanceModifier
                .width(96.dp)
                .cornerRadius(12.dp)
                .background(PrimaryBlueBg)
                .clickable(openApp)
                .padding(horizontal = 10.dp, vertical = 10.dp),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                text = "일정 만들기",
                maxLines = 1,
                style = TextStyle(
                    color = ButtonTextWhite,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold,
                ),
            )
        }
    }
}
