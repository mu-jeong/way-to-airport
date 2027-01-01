package com.waytoairport

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.glance.appwidget.updateAll
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

object SurfaceSyncCoordinator {
    suspend fun syncAll(context: Context) {
        val appCtx = context.applicationContext
        LiveUpdateNotificationManager.sync(appCtx)
        try {
            WayToAirportGlanceWidget().updateAll(appCtx)
        } catch (_: Throwable) {
        }
    }
}

class WayToAirportSurfaceReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val pendingResult = goAsync()
        CoroutineScope(SupervisorJob() + Dispatchers.Default).launch {
            try {
                SurfaceSyncCoordinator.syncAll(context)
            } finally {
                pendingResult.finish()
            }
        }
    }

    companion object {
        const val ACTION_REFRESH_SURFACES = "com.waytoairport.action.REFRESH_SURFACES"
    }
}
