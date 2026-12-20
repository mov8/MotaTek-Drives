package com.motatek.drives

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity: FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNotificationChannel()
    }

    /** What push notifications arrive on (AndroidManifest.xml names it to
     *  Firebase). High importance, so they pop up as well as sounding. Android
     *  keeps it once made, with whatever the user then changes. */
    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            "drives_messages", "Messages and invitations",
            NotificationManager.IMPORTANCE_HIGH)
        channel.description = "New messages and group drive invitations"
        getSystemService(NotificationManager::class.java)
            .createNotificationChannel(channel)
    }
}
