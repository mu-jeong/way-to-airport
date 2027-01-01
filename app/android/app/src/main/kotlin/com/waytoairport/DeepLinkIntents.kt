package com.waytoairport

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri

object DeepLinkIntents {
    const val EXTRA_ROUTE = "way_to_airport_route"
    const val ROUTE_TIMELINE = "timeline"
    const val ROUTE_CHECKLIST = "checklist"
    const val ROUTE_VAULT = "vault"

    fun activityIntent(context: Context, route: String): Intent {
        return Intent(context, MainActivity::class.java).apply {
            action = Intent.ACTION_VIEW
            data = Uri.parse("waytoairport://open/$route")
            putExtra(EXTRA_ROUTE, route)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
    }

    fun pendingIntent(context: Context, route: String, requestCode: Int): PendingIntent {
        return PendingIntent.getActivity(
            context,
            requestCode,
            activityIntent(context, route),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    fun extractRoute(intent: Intent?): String? {
        if (intent == null) return null
        val fromExtra = intent.getStringExtra(EXTRA_ROUTE)?.trim()?.lowercase()
        if (!fromExtra.isNullOrEmpty()) return fromExtra

        val uri = intent.data
        if (uri != null && uri.scheme == "waytoairport" && uri.host == "open") {
            return uri.lastPathSegment?.trim()?.lowercase()
        }
        return null
    }
}
