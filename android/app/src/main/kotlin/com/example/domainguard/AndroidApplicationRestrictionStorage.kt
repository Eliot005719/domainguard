package com.example.domainguard

import android.content.Context
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject

class AndroidApplicationRestrictionStorage(context: Context) : ApplicationRestrictionStorage {
    private val preferences = context.applicationContext.getSharedPreferences(
        PREFERENCES_NAME,
        Context.MODE_PRIVATE,
    )

    @Synchronized
    override fun loadRestrictions(): List<RestrictedApplication> {
        val json = preferences.getString(KEY_RESTRICTIONS, "[]") ?: "[]"
        return try {
            val array = JSONArray(json)
            List(array.length()) { index ->
                val item = array.getJSONObject(index)
                RestrictedApplication(
                    id = item.getString("id"),
                    packageName = item.getString("packageName"),
                    appName = item.getString("appName"),
                    startedAtEpochMillis = item.getLong("startedAtEpochMillis"),
                    expiresAtEpochMillis = item.getLong("expiresAtEpochMillis"),
                    status = ApplicationRestrictionStatus.valueOf(item.getString("status")),
                    recoveredAtEpochMillis = if (item.has("recoveredAtEpochMillis")) {
                        item.getLong("recoveredAtEpochMillis")
                    } else {
                        null
                    },
                )
            }
        } catch (error: Exception) {
            Log.e(TAG, "Unable to read application restrictions", error)
            throw IllegalStateException("Saved application restriction data is invalid", error)
        }
    }

    @Synchronized
    override fun saveRestrictions(restrictions: List<RestrictedApplication>) {
        val array = JSONArray()
        restrictions.forEach { restriction ->
            array.put(
                JSONObject()
                    .put("id", restriction.id)
                    .put("packageName", restriction.packageName)
                    .put("appName", restriction.appName)
                    .put("startedAtEpochMillis", restriction.startedAtEpochMillis)
                    .put("expiresAtEpochMillis", restriction.expiresAtEpochMillis)
                    .put("status", restriction.status.name)
                    .put("recoveredAtEpochMillis", restriction.recoveredAtEpochMillis),
            )
        }
        if (!preferences.edit().putString(KEY_RESTRICTIONS, array.toString()).commit()) {
            throw IllegalStateException("Unable to persist application restrictions")
        }
    }

    @Synchronized
    override fun loadSelectedPackages(): Set<String> {
        val json = preferences.getString(KEY_SELECTED_PACKAGES, "[]") ?: "[]"
        return try {
            val array = JSONArray(json)
            buildSet {
                for (index in 0 until array.length()) {
                    val packageName = array.getString(index)
                    if (packageName.isNotBlank()) add(packageName)
                }
            }
        } catch (error: Exception) {
            Log.e(TAG, "Unable to read selected application packages", error)
            throw IllegalStateException("Saved application selection data is invalid", error)
        }
    }

    @Synchronized
    override fun saveSelectedPackages(packageNames: Set<String>) {
        val array = JSONArray()
        packageNames.sorted().forEach(array::put)
        if (!preferences.edit().putString(KEY_SELECTED_PACKAGES, array.toString()).commit()) {
            throw IllegalStateException("Unable to persist selected applications")
        }
    }

    @Synchronized
    override fun migrateLegacySelectionOnce(packageNames: Set<String>): Boolean {
        if (preferences.getBoolean(KEY_LEGACY_SELECTION_MIGRATED, false)) return false
        val selected = loadSelectedPackages() + packageNames.filter(String::isNotBlank)
        val array = JSONArray()
        selected.sorted().forEach(array::put)
        if (!preferences.edit()
                .putString(KEY_SELECTED_PACKAGES, array.toString())
                .putBoolean(KEY_LEGACY_SELECTION_MIGRATED, true)
                .commit()
        ) {
            throw IllegalStateException("Unable to migrate saved application selections")
        }
        return true
    }

    private companion object {
        const val PREFERENCES_NAME = "domainguard_application_blocking"
        const val KEY_RESTRICTIONS = "restrictions_v1"
        const val KEY_SELECTED_PACKAGES = "selected_packages_v1"
        const val KEY_LEGACY_SELECTION_MIGRATED = "legacy_selection_migrated_v1"
        const val TAG = "DomainGuardAppBlocking"
    }
}
