package com.example.domainguard

import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Build
import java.io.ByteArrayOutputStream

/**
 * Discovers launchable installed applications via Android [PackageManager]
 * using the manifest `<queries>` launcher intent filter (no QUERY_ALL_PACKAGES).
 */
object InstalledAppsProvider {
    fun listLaunchableApps(context: Context): List<Map<String, Any>> {
        val pm = context.packageManager
        val launcherIntent = Intent(Intent.ACTION_MAIN).apply {
            addCategory(Intent.CATEGORY_LAUNCHER)
        }

        val resolveInfos = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.queryIntentActivities(
                launcherIntent,
                PackageManager.ResolveInfoFlags.of(PackageManager.MATCH_ALL.toLong()),
            )
        } else {
            @Suppress("DEPRECATION")
            pm.queryIntentActivities(launcherIntent, 0)
        }

        val seenPackages = HashSet<String>()
        val results = mutableListOf<Map<String, Any>>()

        for (info in resolveInfos) {
            val activityInfo = info.activityInfo ?: continue
            val pkg = activityInfo.packageName ?: continue
            if (pkg == context.packageName || !seenPackages.add(pkg)) continue

            val appName = info.loadLabel(pm)?.toString()?.trim().orEmpty()
                .ifEmpty { pkg }
            val appInfo = activityInfo.applicationInfo
            val isSystem = appInfo != null &&
                ((appInfo.flags and ApplicationInfo.FLAG_SYSTEM) != 0)

            results.add(
                mapOf(
                    "packageName" to pkg,
                    "appName" to appName,
                    "isSystemApp" to isSystem,
                ) + iconBytes(pm, info)?.let { mapOf("iconPng" to it) }.orEmpty(),
            )
        }

        return results.sortedBy { (it["appName"] as String).lowercase() }
    }

    private fun iconBytes(
        packageManager: PackageManager,
        info: android.content.pm.ResolveInfo,
    ): ByteArray? {
        var bitmap: Bitmap? = null
        return try {
            val drawable = info.loadIcon(packageManager)
            bitmap = Bitmap.createBitmap(96, 96, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            drawable.setBounds(0, 0, canvas.width, canvas.height)
            drawable.draw(canvas)
            ByteArrayOutputStream().use { output ->
                if (!bitmap.compress(Bitmap.CompressFormat.PNG, 100, output)) return null
                output.toByteArray()
            }
        } catch (_: Exception) {
            null
        } finally {
            bitmap?.recycle()
        }
    }
}
