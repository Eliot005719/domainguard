package com.example.domainguard

import java.util.UUID

enum class ApplicationRestrictionStatus {
    ACTIVE,
    EXPIRED,
    RECOVERED,
}

data class RestrictedApplication(
    val id: String,
    val packageName: String,
    val appName: String,
    val startedAtEpochMillis: Long,
    val expiresAtEpochMillis: Long,
    val status: ApplicationRestrictionStatus,
    val recoveredAtEpochMillis: Long? = null,
) {
    init {
        require(id.isNotBlank())
        require(packageName.isNotBlank())
        require(appName.isNotBlank())
        require(expiresAtEpochMillis > startedAtEpochMillis)
    }

    fun isActiveAt(nowEpochMillis: Long): Boolean =
        status == ApplicationRestrictionStatus.ACTIVE &&
            startedAtEpochMillis <= nowEpochMillis &&
            nowEpochMillis < expiresAtEpochMillis

    fun remainingMillis(nowEpochMillis: Long): Long =
        if (isActiveAt(nowEpochMillis)) expiresAtEpochMillis - nowEpochMillis else 0L

    fun expireIfDue(nowEpochMillis: Long): RestrictedApplication =
        if (status == ApplicationRestrictionStatus.ACTIVE &&
            nowEpochMillis >= expiresAtEpochMillis
        ) {
            copy(status = ApplicationRestrictionStatus.EXPIRED)
        } else {
            this
        }
}

data class ApplicationSelection(
    val packageName: String,
    val appName: String,
)

interface ApplicationRestrictionStorage {
    fun loadRestrictions(): List<RestrictedApplication>
    fun saveRestrictions(restrictions: List<RestrictedApplication>)
    fun loadSelectedPackages(): Set<String>
    fun saveSelectedPackages(packageNames: Set<String>)
    fun migrateLegacySelectionOnce(packageNames: Set<String>): Boolean
}

fun interface RestrictionExpiryScheduler {
    fun scheduleNextExpiry(epochMillis: Long?)
}

class ApplicationRestrictionManager(
    private val storage: ApplicationRestrictionStorage,
    private val expiryScheduler: RestrictionExpiryScheduler,
    private val now: () -> Long = System::currentTimeMillis,
    private val ownPackageName: String? = null,
) {
    @Synchronized
    fun restrictions(): List<RestrictedApplication> = refreshAndSchedule()

    @Synchronized
    fun selectedPackages(): Set<String> = storage.loadSelectedPackages()

    @Synchronized
    fun setSelectedPackages(packageNames: Set<String>) {
        require(packageNames.none(String::isBlank)) { "Package names must not be empty" }
        require(ownPackageName == null || ownPackageName !in packageNames) {
            "DomainGuard cannot be selected for restriction"
        }
        storage.saveSelectedPackages(packageNames)
    }

    @Synchronized
    fun migrateLegacySelectionOnce(packageNames: Set<String>): Boolean =
        storage.migrateLegacySelectionOnce(packageNames)

    @Synchronized
    fun createSelectedRestrictions(
        applications: List<ApplicationSelection>,
        durationMillis: Long,
    ): List<RestrictedApplication> {
        require(durationMillis > 0) { "Restriction duration must be positive" }
        require(applications.isNotEmpty()) { "Select at least one application" }

        val selected = storage.loadSelectedPackages()
        val uniqueApplications = applications.distinctBy { it.packageName }
        require(uniqueApplications.size == applications.size) {
            "Application selections must be unique"
        }
        require(uniqueApplications.all { it.packageName in selected }) {
            "Every restricted application must be selected"
        }
        require(ownPackageName == null ||
            uniqueApplications.none { it.packageName == ownPackageName }
        ) { "DomainGuard cannot be restricted" }

        val current = refreshAndSchedule().toMutableList()
        val activePackages = current
            .filter { it.isActiveAt(now()) }
            .map { it.packageName }
            .toSet()
        require(uniqueApplications.none { it.packageName in activePackages }) {
            "An application already has an active restriction"
        }

        val startedAt = now()
        val expiresAt = Math.addExact(startedAt, durationMillis)
        val created = uniqueApplications.map { application ->
            RestrictedApplication(
                id = UUID.randomUUID().toString(),
                packageName = application.packageName,
                appName = application.appName,
                startedAtEpochMillis = startedAt,
                expiresAtEpochMillis = expiresAt,
                status = ApplicationRestrictionStatus.ACTIVE,
            )
        }
        current += created
        storage.saveRestrictions(current)
        scheduleNext(current, startedAt)
        return created
    }

    @Synchronized
    fun activeRestrictionFor(packageName: String): RestrictedApplication? {
        if (packageName.isBlank() || packageName == ownPackageName) return null
        val currentTime = now()
        return refreshAndSchedule()
            .firstOrNull { it.packageName == packageName && it.isActiveAt(currentTime) }
    }

    @Synchronized
    fun emergencyRecover(restrictionId: String): RestrictedApplication? {
        val currentTime = now()
        val current = refreshAndSchedule().toMutableList()
        val index = current.indexOfFirst { it.id == restrictionId }
        if (index < 0 || !current[index].isActiveAt(currentTime)) return null

        val recovered = current[index].copy(
            status = ApplicationRestrictionStatus.RECOVERED,
            recoveredAtEpochMillis = currentTime,
        )
        current[index] = recovered
        storage.saveRestrictions(current)
        scheduleNext(current, currentTime)
        return recovered
    }

    @Synchronized
    fun restoreAfterRestartOrBoot(): List<RestrictedApplication> =
        refreshAndSchedule()

    private fun refreshAndSchedule(): List<RestrictedApplication> {
        val currentTime = now()
        val previous = storage.loadRestrictions()
        val updated = previous.map { it.expireIfDue(currentTime) }
        if (updated != previous) storage.saveRestrictions(updated)
        scheduleNext(updated, currentTime)
        return updated
    }

    private fun scheduleNext(
        restrictions: List<RestrictedApplication>,
        currentTime: Long,
    ) {
        val next = restrictions
            .asSequence()
            .filter { it.isActiveAt(currentTime) }
            .minOfOrNull { it.expiresAtEpochMillis }
        expiryScheduler.scheduleNextExpiry(next)
    }
}
