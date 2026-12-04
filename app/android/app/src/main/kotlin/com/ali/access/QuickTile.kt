package com.ali.access

import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.net.VpnService
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import android.util.Log

/** The Quick Settings tile: turns the VPN on or off without the app. */
class QuickTile : TileService() {
    override fun onStartListening() {
        super.onStartListening()
        show()
    }

    override fun onClick() {
        super.onClick()
        if (CoreService.on) {
            CoreService.turnOff(this)
        } else if (CoreService.usesVpn(this) && VpnService.prepare(this) != null) {
            // The VPN permission is asked in the app.
            openApp()
        } else {
            try {
                CoreService.turnOn(this)
            } catch (e: Exception) {
                // Android refused to start the service from here: the app
                // opens, and its button turns it on.
                Log.w("QuickTile", "starting the service failed; opening the app", e)
                openApp()
            }
        }
        show()
    }

    private fun show() {
        val tile = qsTile ?: return
        tile.state = if (CoreService.on) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
        tile.icon = Icon.createWithResource(this, R.drawable.ic_tile_shield)
        tile.label = getString(R.string.app_name)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            tile.subtitle = when {
                !CoreService.on -> getString(R.string.tile_off)
                CoreService.connected && CoreService.isCustom(this) ->
                    CoreService.customName(this).ifEmpty { getString(R.string.tile_connected) }
                CoreService.connected -> getString(R.string.tile_connected)
                else -> getString(R.string.tile_connecting)
            }
        }
        tile.updateTile()
    }

    private fun openApp() {
        val intent = Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startActivityAndCollapse(PendingIntent.getActivity(this, 0, intent, PendingIntent.FLAG_IMMUTABLE))
        } else {
            @Suppress("DEPRECATION", "StartActivityAndCollapseDeprecated")
            startActivityAndCollapse(intent)
        }
    }

    companion object {
        /** Asks the system to show the tile's state again. */
        fun refresh(context: Context) {
            TileService.requestListeningState(context, ComponentName(context, QuickTile::class.java))
        }
    }
}
